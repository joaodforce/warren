// SPDX-License-Identifier: MIT

import SwiftUI

/// Typing or pasting a config on the TV itself.
struct AddTunnelView: View {
    let close: () -> Void

    @EnvironmentObject private var store: TunnelStore

    @State private var name = ""
    @State private var config = ""
    @State private var syncs = true
    @State private var error: String?
    @State private var isSaving = false
    @State private var addedID: UUID?

    var body: some View {
        if let addedID {
            TunnelAddedView(tunnelID: addedID, close: close)
        } else {
            Form {
                Section {
                    TextField("Name", text: $name)
                } footer: {
                    Text("For example Home or Office.")
                }
                Section {
                    TextField("WireGuard Config", text: $config, prompt: Text(verbatim: "[Interface]  PrivateKey = …  [Peer]  …"), axis: .vertical)
                        .lineLimit(3...8)
                        .font(.system(.caption, design: .monospaced))
                } footer: {
                    Text("Paste the [Interface] and [Peer] sections of a .conf file. Your iPhone's keyboard works here: open Control Center and use the Apple TV Remote, or answer the keyboard notification.")
                }
                Section {
                    Toggle("Sync with iCloud", isOn: $syncs)
                } footer: {
                    Text(syncs ? "It also appears in Warren on your other devices." : "It stays on this Apple TV.")
                }
                if let error {
                    Section {
                        Text(error).foregroundStyle(.red)
                    }
                }
                Section {
                    Button(isSaving ? "Saving…" : "Save") {
                        Task { await save() }
                    }
                    .disabled(isSaving || name.isEmpty || config.isEmpty)
                    Button("Cancel", role: .cancel) { close() }
                }
            }
            .navigationTitle("Set Up Manually")
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            addedID = try await store.add(name: name, wgQuickConfig: config, syncs: syncs)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
