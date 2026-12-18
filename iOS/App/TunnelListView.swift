// SPDX-License-Identifier: MIT

import SwiftUI

struct TunnelListView: View {
    @EnvironmentObject private var store: TunnelStore

    @EnvironmentObject private var tvSetup: TVSetupReceiver
    @State private var addMode: AddTunnelView.Source?
    @State private var isImportingFile = false
    @State private var tunnelToDelete: Tunnel?
    @State private var tunnelToUnsync: Tunnel?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.tunnels) { tunnel in
                        TunnelRow(tunnel: tunnel) {
                            Task { await store.toggle(tunnel) }
                        }
                        .contextMenu {
                            if tunnel.isSynced {
                                Button { tunnelToUnsync = tunnel } label: { Label("Stop Syncing with iCloud", systemImage: "icloud.slash") }
                            } else {
                                Button { Task { await store.setSynced(tunnel, true) } } label: { Label("Sync with iCloud", systemImage: "icloud") }
                            }
                            Button(role: .destructive) { tunnelToDelete = tunnel } label: { Label("Delete", systemImage: "trash") }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { tunnelToDelete = tunnel }
                        }
                    }
                } footer: {
                    if let iCloudStatus = store.iCloudStatus {
                        Label(iCloudStatus, systemImage: "icloud")
                    }
                }
            }
            .overlay {
                if store.tunnels.isEmpty {
                    ContentUnavailableView {
                        Label("No Tunnels", image: "Logo")
                    } description: {
                        Text("Add a WireGuard tunnel by pasting a config, opening a .conf file or scanning a QR code. It shows up on your Apple TV too.")
                    }
                }
            }
            .navigationTitle("Warren")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { addMode = .scan } label: { Label("Scan QR Code", systemImage: "qrcode.viewfinder") }
                        Button { isImportingFile = true } label: { Label("Import .conf File", systemImage: "doc") }
                        Button { addMode = .paste } label: { Label("Paste Config", systemImage: "doc.on.clipboard") }
                    } label: {
                        Label("Add Tunnel", systemImage: "plus")
                    }
                }
            }
            .fileImporter(isPresented: $isImportingFile, allowedContentTypes: AddTunnelView.confTypes) { result in
                importFile(result)
            }
            .sheet(item: $addMode) { source in
                AddTunnelView(source: source)
            }
            .refreshable { await store.reload() }
            .alert(
                "Delete \(tunnelToDelete?.name ?? "tunnel")?",
                isPresented: Binding(get: { tunnelToDelete != nil }, set: { if !$0 { tunnelToDelete = nil } })
            ) {
                Button("Delete", role: .destructive) {
                    if let tunnel = tunnelToDelete { Task { await store.delete(tunnel) } }
                    tunnelToDelete = nil
                }
                Button("Cancel", role: .cancel) { tunnelToDelete = nil }
            } message: {
                Text(tunnelToDelete?.isSynced == false ? "It's only on this device." : "It's also removed from iCloud and your other devices.")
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
                isPresented: Binding(get: { store.lastError != nil && addMode == nil && tvSetup.session == nil }, set: { if !$0 { store.lastError = nil } })
            ) {
                Button("OK", role: .cancel) { store.lastError = nil }
            } message: {
                Text(store.lastError ?? "")
            }
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let file = try AddTunnelView.readConfig(at: result.get())
            addMode = .prefilled(name: file.name, config: file.config)
        } catch {
            store.lastError = "Couldn't read that file: \(error.localizedDescription)"
        }
    }
}

private struct TunnelRow: View {
    let tunnel: Tunnel
    let toggle: () -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { tunnel.status.isActive }, set: { _ in toggle() })) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(tunnel.name).font(.headline)
                    if !tunnel.isSynced {
                        Label("This device only", systemImage: "icloud.slash")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(tunnel.status == .disconnected ? tunnel.server : tunnel.status.label)
                    .font(.caption)
                    .foregroundStyle(tunnel.status == .connected ? .green : .secondary)
            }
        }
    }
}
