// SPDX-License-Identifier: MIT

import SwiftUI
import UniformTypeIdentifiers

struct TunnelListView: View {
    @EnvironmentObject private var store: TunnelStore

    @State private var addMode: AddTunnelView.Source?
    @State private var isImportingFile = false
    @State private var tunnelToDelete: Tunnel?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.tunnels) { tunnel in
                        TunnelRow(tunnel: tunnel) {
                            Task { await store.toggle(tunnel) }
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
            .fileImporter(isPresented: $isImportingFile, allowedContentTypes: Self.confTypes) { result in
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
                Text("It's also removed from iCloud and your other devices.")
            }
            .alert(
                "Something went wrong",
                isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })
            ) {
                Button("OK", role: .cancel) { store.lastError = nil }
            } message: {
                Text(store.lastError ?? "")
            }
        }
    }

    static let confTypes: [UTType] = [UTType(filenameExtension: "conf") ?? .plainText, .plainText]

    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                addMode = .prefilled(name: url.deletingPathExtension().lastPathComponent, config: text)
            } catch {
                store.lastError = "Couldn't read \(url.lastPathComponent): \(error.localizedDescription)"
            }
        case .failure(let error):
            store.lastError = error.localizedDescription
        }
    }
}

private struct TunnelRow: View {
    let tunnel: Tunnel
    let toggle: () -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { tunnel.status.isActive }, set: { _ in toggle() })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tunnel.name).font(.headline)
                Text(tunnel.status == .disconnected ? tunnel.server : tunnel.status.label)
                    .font(.caption)
                    .foregroundStyle(tunnel.status == .connected ? .green : .secondary)
            }
        }
    }
}
