// SPDX-License-Identifier: MIT

import Network
import os
import SwiftUI

/// Listens for Warren on an Apple TV that picked this iPhone, and sends it a tunnel.
@MainActor
final class TVSetupReceiver: ObservableObject {
    @Published var session: TVSetupSession? {
        didSet {
            if oldValue !== session { oldValue?.close() }
            // A locked iPhone suspends the app, which drops the connection.
            UIApplication.shared.isIdleTimerDisabled = session != nil
        }
    }

    private let log = Logger(subsystem: "dev.joaodforce.warren", category: "tv-setup")
    private var listener: NWListener?

    /// The system opens the app for an incoming connection, so this has to run as soon as it launches.
    func start() {
        guard listener == nil else { return }
        do {
            let listener = try NWListener(using: .applicationService)
            listener.service = NWListener.Service(applicationService: SetupChannel.serviceName)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                Task { @MainActor in
                    guard let self, let listener, self.listener === listener else { return }
                    if case .failed(let error) = state {
                        self.log.error("The Apple TV listener failed: \(error.localizedDescription, privacy: .public)")
                        listener.cancel()
                        self.listener = nil
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in await self?.accept(connection) }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            log.error("Couldn't listen for an Apple TV: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func accept(_ connection: NWConnection) async {
        let channel = SetupChannel(connection)
        do {
            try await channel.open()
            guard case .hello(let deviceName) = try await channel.receive() else {
                throw SetupChannel.ChannelError.invalidMessage
            }
            if let session {
                session.attach(channel, deviceName: deviceName)
            } else {
                session = TVSetupSession(deviceName: deviceName, channel: channel)
            }
        } catch {
            log.error("An Apple TV couldn't connect: \(error.localizedDescription, privacy: .public)")
            channel.close()
        }
    }

    func end() {
        session = nil
    }

    #if DEBUG
    /// Opens the setup sheet without an Apple TV, to check that it shows above other screens.
    func simulateRequest() {
        let connection = NWConnection(host: "127.0.0.1", port: 9, using: .tcp)
        session = TVSetupSession(deviceName: "Test TV", channel: SetupChannel(connection))
    }
    #endif
}

/// Shows the setup sheet above whatever is on screen. A sheet can't open while another
/// one is, and closing that one would lose what the person was typing, so this has its own window.
@MainActor
final class TVSetupWindow {
    private var window: UIWindow?

    func update(session: TVSetupSession?, store: TunnelStore, end: @escaping () -> Void) {
        guard let session else {
            guard let closing = window else { return }
            window = nil
            closing.rootViewController?.dismiss(animated: true) { closing.isHidden = true }
            return
        }
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .min(by: { $0.activationState.priority < $1.activationState.priority }) else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.backgroundColor = .clear
        let root = UIViewController()
        root.view.backgroundColor = .clear
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window

        let sheet = UIHostingController(rootView: TVSetupView(session: session, close: end).environmentObject(store))
        // Swiping it away would leave the session open, so it closes with its own buttons.
        sheet.isModalInPresentation = true
        root.present(sheet, animated: true)
    }
}

private extension UIScene.ActivationState {
    var priority: Int {
        switch self {
        case .foregroundActive: return 0
        case .foregroundInactive: return 1
        case .background: return 2
        default: return 3
        }
    }
}

/// The sheet that appears when an Apple TV connects.
struct TVSetupView: View {
    @ObservedObject var session: TVSetupSession
    let close: () -> Void

    @EnvironmentObject private var store: TunnelStore
    @State private var addMode: AddTunnelView.Source?
    @State private var isSending = false
    @State private var error: String?
    @State private var confirmation: String?

    var body: some View {
        NavigationStack {
            Group {
                if let confirmation {
                    ContentUnavailableView {
                        Label("Sent to \(session.deviceName)", systemImage: "checkmark.circle.fill")
                    } description: {
                        Text("\(confirmation) Finish on the TV.")
                    } actions: {
                        Button("Done", action: close).buttonStyle(.borderedProminent)
                    }
                } else {
                    choices
                }
            }
            .navigationTitle("Set Up \(session.deviceName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if confirmation == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                }
            }
        }
        .tint(Theme.accent)
        .interactiveDismissDisabled(isSending)
        .sheet(item: $addMode) { source in
            AddTunnelView(source: source, destination: session.deviceName, notice: session.isConnected || confirmation != nil ? nil : TVSetupSession.lostConnection) { name, config, syncs in
                confirmation = try await session.send(id: nil, name: name, config: config, syncs: syncs)
            }
        }
    }

    private var choices: some View {
        List {
            Group {
                if !session.isConnected {
                    Label(TVSetupSession.lostConnection, systemImage: "wifi.exclamationmark").foregroundStyle(.orange)
                }
                Section("Add a New Tunnel") {
                    Button { addMode = .scan } label: { Label("Scan QR Code", systemImage: "qrcode.viewfinder") }
                    Button { addMode = .photo } label: { Label("Choose Photo with QR Code", systemImage: "photo") }
                    Button { addMode = .file } label: { Label("Import File", systemImage: "doc") }
                    Button { addMode = .paste } label: { Label("Paste Config", systemImage: "doc.on.clipboard") }
                }
                if !store.tunnels.isEmpty {
                    Section {
                        ForEach(store.tunnels) { tunnel in
                            Button { Task { await send(tunnel) } } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tunnel.name)
                                    Text(tunnel.server).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Send a Tunnel from This iPhone")
                    } footer: {
                        Text("Most VPN servers expect one device per config, so only connect one of them at a time.")
                    }
                }
                if isSending {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Sending… If the TV asks to allow VPN configurations, choose Allow.")
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .disabled(isSending)
    }

    private func send(_ tunnel: Tunnel) async {
        guard let config = tunnel.wgQuickConfig else {
            error = String(localized: "Couldn't read \(tunnel.name) from the keychain.")
            return
        }
        isSending = true
        defer { isSending = false }
        do {
            // The ID links copies in iCloud, so a tunnel that doesn't sync goes without it.
            confirmation = try await session.send(id: tunnel.isSynced ? tunnel.id : nil, name: tunnel.name, config: config, syncs: tunnel.isSynced)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
