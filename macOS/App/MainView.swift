// SPDX-License-Identifier: MIT

import SwiftUI

struct MainView: View {
    @EnvironmentObject private var store: TunnelStore
    @EnvironmentObject private var commands: AppCommands
    @State private var selection: UUID?

    var body: some View {
        NavigationSplitView {
            List(store.tunnels, selection: $selection) { tunnel in
                TunnelRow(tunnel: tunnel)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            .safeAreaInset(edge: .bottom) {
                if let iCloudStatus = store.iCloudStatus {
                    Label(iCloudStatus, systemImage: "icloud")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(10)
                }
            }
        } detail: {
            if let selection, store.tunnels.contains(where: { $0.id == selection }) {
                TunnelDetailView(tunnelID: selection).id(selection)
            } else {
                welcome
            }
        }
        .tint(Theme.accent)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { commands.addMode = .paste } label: { Label("Paste Config", systemImage: "doc.on.clipboard") }
                    Button { commands.isImportingFile = true } label: { Label("Import File or QR Code Image…", systemImage: "doc") }
                } label: {
                    Label("Add Tunnel", systemImage: "plus")
                }
            }
        }
        .tunnelDrop(perform: handleImport)
        .fileImporter(isPresented: $commands.isImportingFile, allowedContentTypes: TunnelImport.fileTypes) { result in
            handleImport(Result { try TunnelImport.read(result.get()) })
        }
        .sheet(item: $commands.addMode) { AddTunnelView(source: $0) }
        .sheet(isPresented: $commands.isShowingAbout) { AboutView() }
        .privacyOnFirstLaunch()
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { store.lastError != nil && commands.addMode == nil && !commands.isShowingAbout },
                set: { if !$0 { store.lastError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
        .onChange(of: store.tunnels.map(\.id), initial: true) { _, ids in
            if selection == nil || !ids.contains(selection!) { selection = ids.first }
        }
        #if DEBUG
        .task {
            // Opens a screen at launch: see TESTING.md.
            let environment = ProcessInfo.processInfo.environment
            switch environment["WARREN_TEST_SCREEN"] {
            case "about": commands.isShowingAbout = true
            case "add": commands.addMode = .prefilled(name: "", config: "")
            default: break
            }
            if let file = environment["WARREN_TEST_IMPORT"], let provider = NSItemProvider(contentsOf: URL(fileURLWithPath: file)) {
                do { handleImport(.success(try await TunnelImport.read(dropped: provider))) } catch { handleImport(.failure(error)) }
            }
        }
        #endif
    }

    private var welcome: some View {
        VStack(spacing: 12) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .accessibilityHidden(true)
                .modifier(Glow(size: 112))
            Text("Add your first tunnel").font(.title2.bold())
            Text("Drop a .conf file or an image of a WireGuard QR code here, or paste a config.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                Button("Choose a .conf File or QR Code Image…") { commands.isImportingFile = true }
                Button("Paste Config") { commands.addMode = .paste }
            }
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }

    private func handleImport(_ result: Result<ImportedTunnel, Error>) {
        switch result {
        case .success(let tunnel): commands.addMode = .prefilled(name: tunnel.name, config: tunnel.config)
        case .failure(let error): store.lastError = error.localizedDescription
        }
    }
}

/// A tunnel in the sidebar. It watches the store itself, because the list doesn't redraw
/// a row when only the tunnel's connection changed.
private struct TunnelRow: View {
    let tunnel: Tunnel
    @EnvironmentObject private var store: TunnelStore

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(tunnel: tunnel, offOpacity: 0.5)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: tunnel.name)
                Text(tunnel.statusLabel).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !tunnel.isSynced {
                Image(systemName: "icloud.slash")
                    .foregroundStyle(.secondary)
                    .help("This device only")
                    .accessibilityLabel("This device only")
            }
        }
        .padding(.vertical, 3)
    }
}

/// Amber when connected, orange while connecting, and a warning sign if the server doesn't answer.
struct StatusDot: View {
    let tunnel: Tunnel
    let offOpacity: Double

    var body: some View {
        Group {
            if tunnel.status == .connected && tunnel.isUnanswered {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            } else {
                Circle()
                    .fill(tunnel.isConnected ? Theme.glow : (tunnel.status.isActive ? Color.orange : Color.secondary.opacity(offOpacity)))
                    .frame(width: 8, height: 8)
            }
        }
        .frame(width: 12)
        .accessibilityHidden(true)
    }
}
