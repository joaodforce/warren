// SPDX-License-Identifier: MIT

import Network
import SwiftUI

struct TunnelListView: View {
    @EnvironmentObject private var store: TunnelStore
    @StateObject private var phoneSetup = PhoneSetupSession()
    @State private var isAdding = false
    @State private var isShowingAbout = false
    @State private var openTunnel: UUID?
    @AppStorage(PrivacyInfo.seenKey) private var hasSeenPrivacy = false
    private var isShowingPrivacy: Bool { !hasSeenPrivacy && PrivacyInfo.opensOnFirstLaunch }
    #if DEBUG
    @State private var isPreviewingPrivacy = ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] == "privacy"
    #endif

    var body: some View {
        NavigationStack {
            HStack(alignment: .top, spacing: 80) {
                VStack(spacing: 24) {
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 260, height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
                    Text("Warren")
                        .font(.title2.bold())
                    Text("Select a tunnel to connect or disconnect. The button beside it has more options.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if let iCloudStatus = store.iCloudStatus {
                        Label(iCloudStatus, systemImage: "icloud")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 420)

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        ForEach(store.tunnels) { tunnel in
                            HStack(spacing: 24) {
                                TunnelRow(tunnel: tunnel) {
                                    Task { await store.toggle(tunnel) }
                                }
                                .contextMenu {
                                    Button("Options") { openTunnel = tunnel.id }
                                }
                                Button { openTunnel = tunnel.id } label: {
                                    Image(systemName: "ellipsis")
                                        .frame(width: 88, height: 104)
                                }
                                .buttonStyle(.card)
                                .accessibilityLabel("Options for \(tunnel.name)")
                            }
                        }
                        if store.tunnels.isEmpty {
                            Text("No tunnels yet. Add one here, or add it in Warren on your iPhone and it appears here through iCloud.")
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 24) {
                            Button { isAdding = true } label: { Label("Add Tunnel", systemImage: "plus") }
                            Button { isShowingAbout = true } label: { Label("About Warren", systemImage: "info.circle") }
                        }
                        .padding(.top, 16)
                    }
                    .padding(.vertical, 24)
                }
                // The focused card grows past the list's edges. Let it, but still hide
                // cards that scroll above or below the list.
                .scrollClipDisabled()
                .mask(Rectangle().padding(.horizontal, -80).padding(.vertical, -16))
            }
            .padding(.horizontal, 80)
            .background { Theme.background }
            .navigationTitle("Tunnels")
            #if DEBUG
            .onAppear { 
                switch ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] {
                case nil: break
                case "about": isShowingAbout = true
                case "privacy": break
                case "detail": Task { await store.reload(); openTunnel = store.tunnels.first?.id }
                default: isAdding = true
                }
            }
            #endif
            .onAppear {
                phoneSetup.save = { id, name, config, syncs in
                    try await store.add(id: id ?? UUID(), name: name, wgQuickConfig: config, syncs: syncs)
                }
                #if DEBUG
                // Lets the Mac stand in for an iPhone, over plain TCP: see TESTING.md.
                if let peer = ProcessInfo.processInfo.environment["WARREN_TEST_PEER"]?.split(separator: ":"), peer.count == 2, let port = NWEndpoint.Port(String(peer[1])) {
                    phoneSetup.connect(to: .hostPort(host: NWEndpoint.Host(String(peer[0])), port: port), using: .tcp, deviceName: UIDevice.current.name)
                }
                #endif
            }
            .fullScreenCover(isPresented: Binding(get: { openTunnel != nil }, set: { if !$0 { openTunnel = nil } })) {
                if let openTunnel {
                    TunnelOptionsView(tunnelID: openTunnel, close: { self.openTunnel = nil })
                }
            }
            .fullScreenCover(isPresented: $isShowingAbout) {
                AboutView(close: { isShowingAbout = false })
            }
            // On the first launch, before anything else.
            .fullScreenCover(isPresented: Binding(get: { isShowingPrivacy }, set: { if !$0 { hasSeenPrivacy = true } })) {
                PrivacyView(buttonTitle: "Continue", close: { hasSeenPrivacy = true })
            }
            #if DEBUG
            .fullScreenCover(isPresented: $isPreviewingPrivacy) {
                PrivacyView(buttonTitle: "Continue", close: { isPreviewingPrivacy = false })
            }
            #endif
            .fullScreenCover(isPresented: $isAdding) {
                SetupMenuView()
                    .environmentObject(phoneSetup)
            }
            .alert(
                "Something went wrong",
                // An alert can't show over another screen, and trying to would close that screen.
                isPresented: Binding(get: { store.lastError != nil && !isAdding && !isShowingAbout && !isShowingPrivacy && openTunnel == nil }, set: { if !$0 { store.lastError = nil } })
            ) {
                Button("OK", role: .cancel) { store.lastError = nil }
            } message: {
                Text(store.lastError ?? "")
            }
        }
    }
}

private struct TunnelRow: View {
    let tunnel: Tunnel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 24) {
                    Circle()
                        .fill(tunnel.isConnected ? Color.green : (tunnel.status.isActive ? Color.orange : Color.gray))
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 16) {
                            Text(tunnel.name).font(.headline)
                            if !tunnel.isSynced {
                                // The longer warning needs the room.
                                if tunnel.statusHint == nil {
                                    Label("This device only", systemImage: "icloud.slash")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Image(systemName: "icloud.slash")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("This device only")
                                }
                            }
                        }
                        if !tunnel.server.isEmpty {
                            Text(tunnel.server).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(tunnel.statusLabel)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Image(systemName: tunnel.status.isActive ? "stop.circle" : "play.circle")
                        .font(.title3)
                }
                if let hint = tunnel.statusHint {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 44) // Lines up with the name.
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, tunnel.statusHint == nil ? 0 : 16)
            .frame(maxWidth: .infinity, minHeight: 104)
        }
        .buttonStyle(.card)
    }
}
