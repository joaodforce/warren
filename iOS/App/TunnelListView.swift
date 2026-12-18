// SPDX-License-Identifier: MIT

import NetworkExtension
import SwiftUI

struct TunnelListView: View {
    @EnvironmentObject private var store: TunnelStore
    @EnvironmentObject private var tvSetup: TVSetupReceiver

    @State private var path: [UUID] = []
    @State private var addMode: AddTunnelView.Source?
    @State private var isImportingFile = false
    @State private var isShowingAbout = false

    private var isPreviewingWelcome: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] == "welcome"
        #else
        false
        #endif
    }

    private var activeTunnel: Tunnel? { store.tunnels.first { $0.status.isActive } }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 20) {
                    if store.tunnels.isEmpty || isPreviewingWelcome {
                        welcome
                    } else {
                        header
                        VStack(spacing: 12) {
                            ForEach(store.tunnels) { tunnel in
                                TunnelCard(tunnel: tunnel) {
                                    Task { await store.toggle(tunnel) }
                                }
                            }
                        }
                        Text("Tap a tunnel to see its details, stop syncing it or delete it.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    Text("You can also drop a .conf file or a QR code image here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if let iCloudStatus = store.iCloudStatus {
                        Label(iCloudStatus, systemImage: "icloud")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background)
            .refreshable { await store.reload() }
            .tunnelDrop(perform: handleImport)
            .navigationTitle(Text(verbatim: "Warren"))
            .navigationDestination(for: UUID.self) { TunnelDetailView(tunnelID: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { isShowingAbout = true } label: { Label("About", systemImage: "info.circle") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        addButtons
                    } label: {
                        Label("Add Tunnel", systemImage: "plus")
                    }
                }
            }
        }
        .tint(Theme.accent)
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: TunnelImport.fileTypes) { result in
            handleImport(Result { try TunnelImport.read(result.get()) })
        }
        .sheet(item: $addMode) { source in
            AddTunnelView(source: source)
        }
        .sheet(isPresented: $isShowingAbout) { AboutView() }
        .privacyOnFirstLaunch()
        .alert(
            "Something went wrong",
            // An alert can't show over another screen, and trying to would close that screen.
            isPresented: Binding(
                get: { store.lastError != nil && addMode == nil && !isShowingAbout && tvSetup.session == nil },
                set: { if !$0 { store.lastError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
        #if DEBUG
        .task {
            // Opens a screen from the Mac: see TESTING.md.
            switch ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] {
            case "about": isShowingAbout = true
            case "add": addMode = .prefilled(name: "", config: "")
            case "detail":
                await store.reload()
                let name = ProcessInfo.processInfo.environment["WARREN_TEST_NAME"]
                if let tunnel = store.tunnels.first(where: { $0.name == name }) ?? store.tunnels.first { path = [tunnel.id] }
            default: break
            }
            if let file = ProcessInfo.processInfo.environment["WARREN_TEST_IMPORT"],
               let provider = NSItemProvider(contentsOf: URL.documentsDirectory.appending(path: file)) {
                do { handleImport(.success(try await TunnelImport.read(dropped: provider))) } catch { handleImport(.failure(error)) }
            }
            if ProcessInfo.processInfo.environment["WARREN_TEST_SETUP"] != nil {
                try? await Task.sleep(for: .seconds(2))
                tvSetup.simulateRequest()
                try? await Task.sleep(for: .seconds(10))
                tvSetup.end()
            }
        }
        #endif
    }

    @ViewBuilder private var addButtons: some View {
        Button { addMode = .scan } label: { Label("Scan QR Code", systemImage: "qrcode.viewfinder") }
        Button { addMode = .photo } label: { Label("Choose Photo with QR Code", systemImage: "photo") }
        Button { isImportingFile = true } label: { Label("Import File", systemImage: "doc") }
        Button { addMode = .paste } label: { Label("Paste Config", systemImage: "doc.on.clipboard") }
    }

    private var header: some View {
        HStack(spacing: 16) {
            StatusOrb(status: activeTunnel?.status ?? .disconnected, isUnanswered: activeTunnel?.isUnanswered ?? false, size: 56)
                .shadow(color: activeTunnel?.isConnected == true ? Theme.glow.opacity(0.6) : .clear, radius: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(activeTunnel?.statusLabel ?? NEVPNStatus.disconnected.label)
                    .font(.title3.bold())
                if let activeTunnel {
                    Text(verbatim: activeTunnel.name).foregroundStyle(.secondary)
                    if let hint = activeTunnel.statusHint {
                        Text(hint).font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Turn on a tunnel to connect.").foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var welcome: some View {
        VStack(spacing: 16) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 128, height: 128)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .accessibilityHidden(true)
                .modifier(Glow(size: 128))
            Text("Add your first tunnel").font(.title2.bold())
            Text("You need a WireGuard config from your VPN server. Scan it as a QR code, open it as a file, or paste it. It can sync to your Apple TV too.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 12) { addButtons }
                .buttonStyle(WideButtonStyle())
                .padding(.top, 8)
        }
    }

    private func handleImport(_ result: Result<ImportedTunnel, Error>) {
        switch result {
        case .success(let tunnel): addMode = .prefilled(name: tunnel.name, config: tunnel.config)
        case .failure(let error): store.lastError = error.localizedDescription
        }
    }
}

private struct WideButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A tunnel in the list. The switch connects it, the rest of the card opens its details.
private struct TunnelCard: View {
    let tunnel: Tunnel
    let toggle: () -> Void

    @EnvironmentObject private var store: TunnelStore

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: tunnel.id) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: tunnel.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(verbatim: tunnel.server)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if tunnel.isSynced {
                            badge("Synced", systemImage: "icloud")
                        } else {
                            badge("This device only", systemImage: "icloud.slash")
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Toggle(isOn: Binding(get: { tunnel.status.isActive }, set: { _ in toggle() })) {
                Text("Connect \(tunnel.name)")
            }
            .labelsHidden()
            .tint(Theme.hill)
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contextMenu {
            // Shortcuts. The same options are on the tunnel's own page.
            if !tunnel.isSynced {
                Button { Task { await store.setSynced(tunnel, true) } } label: { Label("Sync with iCloud", systemImage: "icloud") }
            }
            Button { toggle() } label: {
                Label(tunnel.status.isActive ? "Disconnect" : "Connect", systemImage: "power")
            }
        }
        .overlay {
            if tunnel.status.isActive {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.glow, lineWidth: 1.5)
            }
        }
    }

    private func badge(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.primary.opacity(0.08), in: Capsule())
            .padding(.top, 2)
    }
}
