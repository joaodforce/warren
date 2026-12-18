// SPDX-License-Identifier: MIT

import SwiftUI

struct AddTunnelView: View {
    enum Source: Identifiable {
        case paste
        case scan
        case prefilled(name: String, config: String)

        var id: String {
            switch self {
            case .paste: return "paste"
            case .scan: return "scan"
            case .prefilled(let name, _): return "file-\(name)"
            }
        }
    }

    let source: Source

    @EnvironmentObject private var store: TunnelStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var config = ""
    @State private var isScanning = false
    @State private var error: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Group {
                if isScanning {
                    QRScannerView { scanned in
                        config = scanned
                        isScanning = false
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    form
                }
            }
            .navigationTitle(isScanning ? "Scan QR Code" : "Add Tunnel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if !isScanning {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }
                            .disabled(isSaving || name.isEmpty || config.isEmpty)
                    }
                }
            }
        }
        .onAppear(perform: start)
    }

    private var form: some View {
        Form {
            Section("Name") {
                TextField("For example Home or Office", text: $name)
                    .textInputAutocapitalization(.words)
            }
            Section {
                TextEditor(text: $config)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(minHeight: 220)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button {
                    if let pasted = UIPasteboard.general.string { config = pasted }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
                Button {
                    isScanning = true
                } label: {
                    Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                }
            } header: {
                Text("WireGuard Config")
            } footer: {
                Text("The [Interface] and [Peer] sections of a .conf file. Saved tunnels sync to your Apple TV through iCloud.")
            }
            if let error {
                Section {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
    }

    private func start() {
        switch source {
        case .paste:
            if let pasted = UIPasteboard.general.string, pasted.contains("[Interface]") { config = pasted }
        case .scan:
            isScanning = true
        case .prefilled(let name, let config):
            self.name = name
            self.config = config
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
