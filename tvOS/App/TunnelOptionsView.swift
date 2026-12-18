// SPDX-License-Identifier: MIT

import SwiftUI

/// One tunnel's options on the TV.
struct TunnelOptionsView: View {
    let tunnelID: UUID
    let close: () -> Void

    @EnvironmentObject private var store: TunnelStore
    @State private var isConfirmingUnsync = false
    @State private var isConfirmingDelete = false

    private var tunnel: Tunnel? { store.tunnels.first { $0.id == tunnelID } }

    var body: some View {
        NavigationStack {
            if let tunnel {
                Form {
                    Section {
                        Button(tunnel.status.isActive ? "Disconnect" : "Connect") { Task { await store.toggle(tunnel) } }
                    } footer: {
                        Text(verbatim: "\(tunnel.statusLabel) · \(tunnel.server)" + (tunnel.statusHint.map { "\n\($0)" } ?? ""))
                    }
                    Section {
                        Toggle("Sync with iCloud", isOn: Binding(
                            get: { tunnel.isSynced },
                            set: { syncs in
                                if syncs { Task { await store.setSynced(tunnel, true) } } else { isConfirmingUnsync = true }
                            }
                        ))
                        .alert("Stop syncing \(tunnel.name)?", isPresented: $isConfirmingUnsync) {
                            Button("Stop Syncing", role: .destructive) { Task { await store.setSynced(tunnel, false) } }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("It stays on this device, and is removed from iCloud and your other devices.")
                        }
                    } footer: {
                        Text(tunnel.isSynced ? "This tunnel is on all your devices with Warren." : "This tunnel is only on this device.")
                    }
                    Section {
                        Button("Delete Tunnel", role: .destructive) { isConfirmingDelete = true }
                            .alert("Delete \(tunnel.name)?", isPresented: $isConfirmingDelete) {
                                Button("Delete", role: .destructive) {
                                    Task {
                                        await store.delete(tunnel)
                                        close()
                                    }
                                }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text(tunnel.isSynced ? "It's also removed from iCloud and your other devices." : "It's only on this device.")
                            }
                        Button("Done", action: close)
                    }
                }
                .navigationTitle(tunnel.name)
            } else {
                // Deleted on another device.
                Color.clear.onAppear(perform: close)
            }
        }
        .background { Theme.background }
        .preferredColorScheme(.dark)
    }
}
