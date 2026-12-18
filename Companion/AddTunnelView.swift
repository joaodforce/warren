// SPDX-License-Identifier: MIT

import PhotosUI
import SwiftUI

struct AddTunnelView: View {
    enum Source: Identifiable {
        case paste
        case scan
        case photo
        case file
        case prefilled(name: String, config: String)

        var id: String {
            switch self {
            case .paste: return "paste"
            case .scan: return "scan"
            case .photo: return "photo"
            case .file: return "file"
            case .prefilled(let name, _): return "prefilled-\(name)"
            }
        }
    }

    /// What a config looks like. These are WireGuard's own words, so they aren't translated.
    private static let example = """
    [Interface]
    PrivateKey = …
    Address = …

    [Peer]
    PublicKey = …
    Endpoint = …
    AllowedIPs = …
    """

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
    @State private var isChoosingPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var error: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Group {
                #if os(iOS)
                if isScanning {
                    QRScannerView { scanned in
                        config = scanned
                        isScanning = false
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    form
                }
                #else
                form
                #endif
            }
            .navigationTitle(isScanning ? "Scan QR Code" : "Add Tunnel")
            .inlineTitle()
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
        .sheetSize(width: 520, height: 600)
        .onAppear(perform: start)
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: TunnelImport.fileTypes) { result in
            use(Result { try TunnelImport.read(result.get()) })
        }
        .photosPicker(isPresented: $isChoosingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw TunnelImport.ImportError.unreadable }
                    use(.success(try TunnelImport.read(image: data)))
                } catch {
                    use(.failure(error))
                }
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
                // Up here, so it isn't hidden behind the keyboard.
                if let error {
                    Section {
                        Text(error).foregroundStyle(.red)
                    }
                }
                Section("Name") {
                    nameField
                }
                Section {
                    editor
                    Button { use(Result { try TunnelImport.readClipboard() }) } label: {
                        Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                    }
                    #if os(iOS)
                    Button { isScanning = true } label: {
                        Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                    }
                    Button { isChoosingPhoto = true } label: {
                        Label("Choose Photo with QR Code", systemImage: "photo")
                    }
                    Button { isImportingFile = true } label: {
                        Label("Import File", systemImage: "doc")
                    }
                    #else
                    Button { isImportingFile = true } label: {
                        Label("Choose a .conf File or QR Code Image…", systemImage: "doc")
                    }
                    #endif
                } header: {
                    Text("WireGuard Config")
                } footer: {
                    if let destination {
                        Text("Paste it, or use a .conf file or QR code. It goes straight to \(destination).")
                    } else {
                        Text("Paste it, or use a .conf file or QR code from your VPN server.")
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
            }
            .listRowBackground(Theme.card)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .tunnelDrop(perform: use)
    }

    private var nameField: some View {
        #if os(iOS)
        TextField("For example Home or Office", text: $name)
            .textInputAutocapitalization(.words)
        #else
        TextField("Name", text: $name, prompt: Text("For example Home or Office"))
            .labelsHidden()
        #endif
    }

    private var editor: some View {
        TextEditor(text: $config)
            .font(.system(.footnote, design: .monospaced))
            .scrollContentBackground(.hidden)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .frame(minHeight: 180)
            .accessibilityLabel("WireGuard Config")
            .overlay(alignment: .topLeading) {
                if config.isEmpty {
                    Text(verbatim: Self.example)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        // Lines up with where the editor starts its text.
                        #if os(iOS)
                        .padding(.top, 8)
                        #endif
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    private func start() {
        switch source {
        case .paste:
            if let pasted = try? TunnelImport.readClipboard() { use(.success(pasted)) }
        case .scan:
            isScanning = true
        case .photo:
            isChoosingPhoto = true
        case .file:
            isImportingFile = true
        case .prefilled(let name, let config):
            self.name = name
            self.config = config
        }
    }

    private func use(_ result: Result<ImportedTunnel, Error>) {
        switch result {
        case .success(let tunnel):
            config = tunnel.config
            if name.isEmpty { name = tunnel.name }
            error = nil
        case .failure(let failure):
            error = failure.localizedDescription
        }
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
