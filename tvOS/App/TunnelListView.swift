// SPDX-License-Identifier: MIT

import Network
import SwiftUI

struct TunnelListView: View {
    @EnvironmentObject private var store: TunnelStore
    @StateObject private var phoneSetup = PhoneSetupSession()
    @State private var isAdding = false
    @State private var tunnelToDelete: Tunnel?
    @State private var tunnelToUnsync: Tunnel?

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
                    Text("Select a tunnel to connect or disconnect. Press and hold for more options.")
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

                List {
                    Section {
                        ForEach(store.tunnels) { tunnel in
                            TunnelRow(tunnel: tunnel) {
                                Task { await store.toggle(tunnel) }
                            }
                            .contextMenu {
                                if tunnel.isSynced {
                                    Button("Stop Syncing with iCloud") { tunnelToUnsync = tunnel }
                                } else {
                                    Button("Sync with iCloud") { Task { await store.setSynced(tunnel, true) } }
                                }
                                Button("Delete", role: .destructive) { tunnelToDelete = tunnel }
                            }
                        }
                        if store.tunnels.isEmpty {
                            Text("No tunnels yet. Add one here, or add it in Warren on your iPhone and it appears here through iCloud.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        Button {
                            isAdding = true
                        } label: {
                            Label("Add Tunnel", systemImage: "plus")
                        }
                    }
                }
                // The focused row grows past the list's edges. Let it, but still hide
                // rows that scroll above or below the list.
                .scrollClipDisabled()
                .mask(Rectangle().padding(.horizontal, -80).padding(.vertical, -16))
            }
            .padding(.horizontal, 80)
            .navigationTitle("Tunnels")
            #if DEBUG
            .onAppear { if ProcessInfo.processInfo.environment["WARREN_TEST_SCREEN"] != nil { isAdding = true } }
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
            .fullScreenCover(isPresented: $isAdding) {
                SetupMenuView()
                    .environmentObject(phoneSetup)
            }
            .alert(
                "Delete \(tunnelToDelete?.name ?? "tunnel")?",
                isPresented: Binding(get: { tunnelToDelete != nil }, set: { if !$0 { tunnelToDelete = nil } })
            ) {
                Button("Delete", role: .destructive) {
                    if let tunnel = tunnelToDelete { Task { await store.delete(tunnel) } }
                    tunnelToDelete = nil
                }
                Button("Cancel", role: .cancel) { tunnelToDelete = nil }
            }
            .alert(
                "Stop syncing \(tunnelToUnsync?.name ?? "tunnel")?",
                isPresented: Binding(get: { tunnelToUnsync != nil }, set: { if !$0 { tunnelToUnsync = nil } })
            ) {
                Button("Stop Syncing", role: .destructive) {
                    if let tunnel = tunnelToUnsync { Task { await store.setSynced(tunnel, false) } }
                    tunnelToUnsync = nil
                }
                Button("Cancel", role: .cancel) { tunnelToUnsync = nil }
            } message: {
                Text("It stays on this device, and is removed from iCloud and your other devices.")
            }
            .alert(
                "Something went wrong",
                // An alert can't show over another screen, and trying to would close that screen.
                isPresented: Binding(get: { store.lastError != nil && !isAdding }, set: { if !$0 { store.lastError = nil } })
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
            HStack(spacing: 24) {
                Circle()
                    .fill(tunnel.status == .connected ? Color.green : (tunnel.status.isActive ? Color.orange : Color.gray))
                    .frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 16) {
                        Text(tunnel.name).font(.headline)
                        if !tunnel.isSynced {
                            Label("This device only", systemImage: "icloud.slash")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !tunnel.server.isEmpty {
                        Text(tunnel.server).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(tunnel.status.label)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Image(systemName: tunnel.status.isActive ? "stop.circle" : "play.circle")
                    .font(.title3)
            }
        }
    }
}
