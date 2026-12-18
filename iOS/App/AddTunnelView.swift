// SPDX-License-Identifier: MIT

import SwiftUI
import UniformTypeIdentifiers

struct AddTunnelView: View {
    enum Source: Identifiable {
        case paste
        case scan
        case file
        case prefilled(name: String, config: String)

        var id: String {
            switch self {
            case .paste: return "paste"
            case .scan: return "scan"
            case .file: return "file"
            case .prefilled(let name, _): return "prefilled-\(name)"
            }
        }
    }

    let source: Source
    /// The Apple TV the tunnel goes to. Nil saves it on this device.
    var destination: String?
    /// A warning to show above the form.
    var notice: String?
    var send: ((_ name: String, _ config: String, _ syncs: Bool) async throws -> Void)?

    @EnvironmentObject private var store: TunnelStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var config = ""
    @State private var syncs = true
    @State private var isScanning = false
    @State private var isImportingFile = false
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
                        Button(send == nil ? "Save" : "Send") { Task { await save() } }
                            .disabled(isSaving || name.isEmpty || config.isEmpty)
                    }
                }
            }
        }
        .tint(Theme.accent)
        .onAppear(perform: start)
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: Self.confTypes) { result in
            do {
                let file = try Self.readConfig(at: result.get())
                config = file.config
                if name.isEmpty { name = file.name }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private var form: some View {
        Form {
            Group {
                if let notice {
                    Section {
                        Label(notice, systemImage: "wifi.exclamationmark").foregroundStyle(.orange)
                    }
                }
                Section("Name") {
                    TextField("For example Home or Office", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    TextEditor(text: $config)
                        .font(.system(.footnote, design: .monospaced))
                        .scrollContentBackground(.hidden)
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
                    Button {
                        isImportingFile = true
                    } label: {
                        Label("Import .conf File", systemImage: "doc")
                    }
                } header: {
                    Text("WireGuard Config")
                } footer: {
                    if let destination {
                        Text("The [Interface] and [Peer] sections of a .conf file. It goes straight to \(destination).")
                    } else {
                        Text("The [Interface] and [Peer] sections of a .conf file.")
                    }
                }
                Section {
                    Toggle("Sync with iCloud", isOn: $syncs).tint(Theme.hill)
                } footer: {
                    if syncs {
                        Text("It appears in Warren on all your devices, including your Apple TV.")
                    } else {
                        Text("It stays on \(destination ?? String(localized: "this device")).")
                    }
                }
                if let error {
                    Section {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
    }

    private func start() {
        switch source {
        case .paste:
            if let pasted = UIPasteboard.general.string, pasted.contains("[Interface]") { config = pasted }
        case .scan:
            isScanning = true
        case .file:
            isImportingFile = true
        case .prefilled(let name, let config):
            self.name = name
            self.config = config
        }
    }

    static let confTypes: [UTType] = [UTType(filenameExtension: "conf") ?? .plainText, .plainText]

    static func readConfig(at url: URL) throws -> (name: String, config: String) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return (url.deletingPathExtension().lastPathComponent, try String(contentsOf: url, encoding: .utf8))
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            if let send {
                try await send(name, config, syncs)
            } else {
                try await store.add(name: name, wgQuickConfig: config, syncs: syncs)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
