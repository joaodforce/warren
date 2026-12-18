// SPDX-License-Identifier: MIT

import SwiftUI

struct AddTunnelView: View {
    @EnvironmentObject private var store: TunnelStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var config = ""
    @State private var error: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                } footer: {
                    Text("For example Home or Office.")
                }
                Section {
                    TextField("Paste a WireGuard config", text: $config, axis: .vertical)
                        .lineLimit(3...8)
                        .font(.system(.caption, design: .monospaced))
                } footer: {
                    Text("Paste the [Interface] and [Peer] sections of a .conf file. Your iPhone's keyboard works here: open Control Center and use the Apple TV Remote, or answer the keyboard notification.")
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
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
            .navigationTitle("Add Tunnel")
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.add(name: name, wgQuickConfig: config)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
