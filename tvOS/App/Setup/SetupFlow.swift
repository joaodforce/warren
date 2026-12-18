// SPDX-License-Identifier: MIT

import CoreImage.CIFilterBuiltins
import DeviceDiscoveryUI
import Network
import SwiftUI

/// What the + button opens: three ways to add a tunnel.
struct SetupMenuView: View {
    enum Method: String, Hashable, Identifiable {
        case iPhone, web, manual
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Method] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 60) {
                VStack(spacing: 12) {
                    Text("Add a Tunnel").font(.title2.bold())
                    Text("How do you want to set it up?").foregroundStyle(.secondary)
                }
                HStack(spacing: 48) {
                    SetupCard(
                        title: "Set Up with iPhone",
                        detail: PhoneSetupView.isSupported ? "Scan a QR code or pick a file in Warren on your iPhone." : "Needs an Apple TV 4K.",
                        symbol: "iphone"
                    ) { path.append(.iPhone) }
                        .disabled(!PhoneSetupView.isSupported)
                    SetupCard(
                        title: "Set Up via Local Web Page",
                        detail: "Use a browser on any computer or phone on your network.",
                        symbol: "globe"
                    ) { path.append(.web) }
                    SetupCard(
                        title: "Set Up Manually",
                        detail: "Type or paste the config here on the TV.",
                        symbol: "keyboard"
                    ) { path.append(.manual) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationDestination(for: Method.self) { method in
                switch method {
                case .iPhone: PhoneSetupView(close: { dismiss() })
                case .web: WebSetupView(close: { dismiss() })
                case .manual: AddTunnelView(close: { dismiss() })
                }
            }
        }
        .background {
            LinearGradient(colors: [Color(red: 0.09, green: 0.20, blue: 0.29), Color(red: 0.04, green: 0.09, blue: 0.15)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        #if DEBUG
        .onAppear {
            // Opens one of the screens from the Mac: see TESTING.md.
            if let method = ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"].flatMap(Method.init) { path = [method] }
        }
        #endif
    }
}

private struct SetupCard: View {
    let title: String
    let detail: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 24) {
                Image(systemName: symbol)
                    .font(.system(size: 96))
                    .frame(height: 120)
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(width: 440, height: 440)
        }
        .buttonStyle(.card)
    }
}

/// Shown when any of the setup methods has added a tunnel.
struct TunnelAddedView: View {
    let tunnelID: UUID
    let close: () -> Void

    @EnvironmentObject private var store: TunnelStore

    private var tunnel: Tunnel? { store.tunnels.first { $0.id == tunnelID } }

    var body: some View {
        VStack(spacing: 32) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 120))
                .foregroundStyle(.green)
            Text("\(tunnel?.name ?? "Your tunnel") is ready").font(.title2.bold())
            Text("It also syncs to your other devices through iCloud.").foregroundStyle(.secondary)
            HStack(spacing: 32) {
                Button("Connect Now") {
                    if let tunnel, !tunnel.status.isActive { Task { await store.toggle(tunnel) } }
                    close()
                }
                Button("Not Now", action: close)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A QR code that always shows what it contains, so people can see where it leads.
struct LabeledQRCode: View {
    let content: String
    var note: String?

    var body: some View {
        VStack(spacing: 16) {
            if let image = Self.image(for: content) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(24)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .frame(width: 440, height: 440)
                    .accessibilityLabel("QR code for \(content)")
            }
            Text(content)
                .font(.system(size: 22, design: .monospaced))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let note {
                Text(note)
                    .font(.system(size: 22))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private static func image(for content: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(content.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}

// MARK: - Web page

struct WebSetupView: View {
    let close: () -> Void

    @EnvironmentObject private var store: TunnelStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var server = WebSetupServer()
    @State private var addedID: UUID?

    var body: some View {
        Group {
            if let addedID {
                TunnelAddedView(tunnelID: addedID, close: close)
            } else {
                switch server.state {
                case .starting:
                    ProgressView("Starting the web page…")
                case .ready(let address):
                    instructions(address: address)
                case .timedOut:
                    retry("The web page closed after 10 minutes.")
                case .failed(let message):
                    retry(message)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            guard addedID == nil else { return }
            server.onTunnel = { name, config in
                let id = try await store.add(name: name, wgQuickConfig: config)
                // Let the page get its answer before the server closes.
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    addedID = id
                    server.stop()
                }
            }
            server.start()
        }
        .onDisappear { server.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { server.interrupt() }
            if phase == .active, addedID == nil, server.wasInterrupted { server.start() }
        }
    }

    private func instructions(address: String) -> some View {
        HStack(alignment: .center, spacing: 100) {
            VStack(alignment: .leading, spacing: 36) {
                Text("Set Up via Local Web Page").font(.title3.bold())
                step(1, "On a phone, scan the code. On a computer, open:", value: address)
                step(2, "If the page asks for a code, enter:", value: server.code.display)
                step(3, "Paste your config or choose a .conf file, then send it.", value: nil)
                Text("Use a device on the same network as this Apple TV, and keep this screen open.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 900, alignment: .leading)
            if let link = server.link {
                LabeledQRCode(content: link, note: "The part after # is the code. Your browser never sends it.").frame(width: 560)
            }
        }
        #if DEBUG
        .onAppear {
            guard ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] != nil else { return }
            print("[WarrenTest] page \(server.link ?? "none")")
            fflush(stdout)
        }
        #endif
        // Keeps the Back button working when nothing else on screen can take focus.
        .focusable()
    }

    private func step(_ number: Int, _ text: String, value: String?) -> some View {
        HStack(alignment: .top, spacing: 24) {
            Text("\(number)").font(.headline).frame(width: 56, height: 56).background(.quaternary, in: Circle())
            VStack(alignment: .leading, spacing: 8) {
                Text(text)
                if let value {
                    Text(value).font(.system(size: 44, weight: .semibold, design: .monospaced))
                }
            }
        }
    }

    private func retry(_ message: String) -> some View {
        VStack(spacing: 32) {
            Text(message).multilineTextAlignment(.center)
            Button("Try Again") { server.start() }
        }
    }
}

// MARK: - iPhone

struct PhoneSetupView: View {
    let close: () -> Void

    private enum Step: Equatable {
        case choose
        case connecting
        case waiting
        case added(UUID)
        case failed(String)
    }

    @EnvironmentObject private var store: TunnelStore
    @State private var step: Step = .choose
    @State private var session: Task<Void, Never>?

    @MainActor static var isSupported: Bool {
        DDDevicePickerViewController.isSupported(.applicationService(name: SetupChannel.serviceName), using: .applicationService)
    }

    var body: some View {
        VStack(spacing: 40) {
            switch step {
            case .choose:
                Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 120))
                Text("Set Up with iPhone").font(.title2.bold())
                Text("Choose your iPhone, then tap the notification on it. If Warren isn't on your iPhone yet, it offers to install it.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 900)
                DevicePicker(.applicationService(name: SetupChannel.serviceName)) { endpoint in
                    connect(to: endpoint)
                } label: {
                    Text("Choose iPhone")
                } fallback: {
                    Text("This Apple TV can't connect to an iPhone app. Use the local web page instead.")
                } parameters: {
                    .applicationService
                }
                Text("Your iPhone needs to be on the same network, and signed in to this Apple TV's iCloud account or one in its family.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 900)
            case .connecting:
                ProgressView("Connecting to your iPhone…")
            case .waiting:
                ProgressView()
                Text("Continue on your iPhone").font(.title2.bold())
                Text("Choose or add a tunnel in Warren there. It appears here when you send it.").foregroundStyle(.secondary)
                Button("Cancel") { reset() }
            case .added(let id):
                TunnelAddedView(tunnelID: id, close: close)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle").font(.system(size: 90))
                Text(message).multilineTextAlignment(.center).frame(maxWidth: 900)
                Button("Try Again") { reset() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear { if step != .choose { session?.cancel() } }
    }

    private func reset() {
        session?.cancel()
        step = .choose
    }

    private func connect(to endpoint: NWEndpoint) {
        session?.cancel()
        step = .connecting
        session = Task {
            let channel = SetupChannel(NWConnection(to: endpoint, using: .applicationService))
            do {
                try await withTaskCancellationHandler {
                    try await run(channel)
                } onCancel: {
                    Task { @MainActor in channel.close() }
                }
            } catch {
                channel.close()
                if !Task.isCancelled { step = .failed(error.localizedDescription) }
            }
        }
    }

    private func run(_ channel: SetupChannel) async throws {
        try await channel.open()
        try await channel.send(.hello(deviceName: UIDevice.current.name))
        step = .waiting
        while true {
            guard case .tunnel(let id, let name, let config) = try await channel.receive() else {
                throw SetupChannel.ChannelError.invalidMessage
            }
            do {
                let savedID = try await store.add(id: id ?? UUID(), name: name, wgQuickConfig: config)
                try? await channel.send(.result(ok: true, message: "\(name) is on your Apple TV."))
                step = .added(savedID)
                return // The iPhone closes the connection once it has the answer.
            } catch {
                // For example a duplicate name: the iPhone shows why, and can try again.
                try await channel.send(.result(ok: false, message: error.localizedDescription))
            }
        }
    }
}
