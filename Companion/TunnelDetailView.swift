// SPDX-License-Identifier: MIT

import NetworkExtension
import SwiftUI
import UniformTypeIdentifiers
import WireGuardKit

/// One tunnel: connect it, see where it goes, choose whether it syncs, or delete it.
struct TunnelDetailView: View {
    let tunnelID: UUID

    @EnvironmentObject private var store: TunnelStore
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingUnsync = false
    @State private var isConfirmingDelete = false
    @State private var isRenaming = false
    @State private var newName = ""
    @State private var isSharing = false
    @State private var traffic: TunnelStats?

    private var tunnel: Tunnel? { store.tunnels.first { $0.id == tunnelID } }

    var body: some View {
        Group {
            if let tunnel {
                content(tunnel)
                    .navigationTitle(tunnel.name)
            } else {
                // Deleted, here or on another device.
                Color.clear.onAppear { dismiss() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .inlineTitle()
    }

    private func content(_ tunnel: Tunnel) -> some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    StatusOrb(status: tunnel.status, isUnanswered: tunnel.isUnanswered, size: 92)
                        .modifier(Glow(size: 92, isOn: tunnel.isConnected))
                    VStack(spacing: 4) {
                        Text(tunnel.statusLabel).font(.title2.bold()).multilineTextAlignment(.center)
                        if let hint = tunnel.statusHint {
                            Text(hint).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        if tunnel.status == .connected, let since = tunnel.manager.connection.connectedDate {
                            Text(since, style: .timer)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            if let traffic {
                                HStack(spacing: 16) {
                                    Label(traffic.received.formatted(.byteCount(style: .binary)), systemImage: "arrow.down")
                                        .accessibilityLabel("Received \(traffic.received.formatted(.byteCount(style: .binary)))")
                                    Label(traffic.sent.formatted(.byteCount(style: .binary)), systemImage: "arrow.up")
                                        .accessibilityLabel("Sent \(traffic.sent.formatted(.byteCount(style: .binary)))")
                                }
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .task(id: tunnel.status) {
                        traffic = nil
                        while !Task.isCancelled, tunnel.status == .connected {
                            traffic = await tunnel.stats()
                            try? await Task.sleep(for: .seconds(2))
                        }
                    }
                    Button {
                        Task { await store.toggle(tunnel) }
                    } label: {
                        Text(tunnel.status.isActive ? "Disconnect" : "Connect")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(ConnectButtonStyle(isActive: tunnel.status.isActive))
                }
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)

            Section {
                Toggle(isOn: Binding(
                    get: { tunnel.isSynced },
                    set: { syncs in
                        if syncs { Task { await store.setSynced(tunnel, true) } } else { isConfirmingUnsync = true }
                    }
                )) {
                    Label("Sync with iCloud", systemImage: tunnel.isSynced ? "icloud" : "icloud.slash")
                }
                .tint(Theme.hill)
                .alert("Stop syncing \(tunnel.name)?", isPresented: $isConfirmingUnsync) {
                    Button("Stop Syncing", role: .destructive) { Task { await store.setSynced(tunnel, false) } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("It stays on this device, and is removed from iCloud and your other devices.")
                }
            } footer: {
                Text(tunnel.isSynced ? "This tunnel is on all your devices with Warren, including your Apple TV." : "This tunnel is only on this device.")
            }
            .listRowBackground(Theme.card)

            if let configuration = tunnel.wgQuickConfig.flatMap({ try? TunnelConfiguration(fromWgQuickConfig: $0, called: tunnel.name) }) {
                Section("Details") {
                    row("Server", tunnel.server)
                    row("Address", configuration.interface.addresses.map(\.stringRepresentation).joined(separator: "\n"))
                    row("DNS", configuration.interface.dns.map(\.stringRepresentation).joined(separator: "\n"))
                    let routes = configuration.peers.flatMap(\.allowedIPs).map(\.stringRepresentation)
                    if routes.contains("0.0.0.0/0") {
                        LabeledContent("Traffic") { Text("Everything goes through the VPN") }
                    } else {
                        row("Routes", routes.joined(separator: "\n"))
                    }
                }
                .listRowBackground(Theme.card)
            }

            Section {
                Button {
                    newName = tunnel.name
                    isRenaming = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                .alert("Rename Tunnel", isPresented: $isRenaming) {
                    TextField("Name", text: $newName)
                    Button("Save") { Task { await store.rename(tunnel, to: newName) } }
                    Button("Cancel", role: .cancel) {}
                }
                Button {
                    isSharing = true
                } label: {
                    Label("Show QR Code", systemImage: "qrcode")
                }
                .sheet(isPresented: $isSharing) { ShareTunnelView(tunnel: tunnel) }
            }
            .listRowBackground(Theme.card)

            Section {
                Button(role: .destructive) {
                    isConfirmingDelete = true
                } label: {
                    Label("Delete Tunnel", systemImage: "trash").foregroundStyle(.red)
                }
                .alert("Delete \(tunnel.name)?", isPresented: $isConfirmingDelete) {
                    Button("Delete", role: .destructive) { Task { await store.delete(tunnel) } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(tunnel.isSynced ? "It's also removed from iCloud and your other devices." : "It's only on this device.")
                }
            }
            .listRowBackground(Theme.card)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func row(_ title: LocalizedStringKey, _ value: String) -> some View {
        if !value.isEmpty {
            LabeledContent(title) {
                Text(verbatim: value)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
        }
    }
}

/// The tunnel's config as a QR code, for setting up another device.
private struct ShareTunnelView: View {
    let tunnel: Tunnel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if let config = tunnel.wgQuickConfig, let image = QRCode.image(for: config) {
                        Image(decorative: image, scale: 1)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .padding(20)
                            .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .frame(maxWidth: 360)
                            .accessibilityElement()
                            .accessibilityLabel("QR code for \(tunnel.name)")
                        Text("This is the whole WireGuard config, including its private key. Anyone who scans it can use this tunnel, so only show it to people you trust.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            #if os(macOS)
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(config, forType: .string)
                            #else
                            UIPasteboard.general.setItems(
                                [[UTType.utf8PlainText.identifier: config]],
                                options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(120)]
                            )
                            #endif
                        } label: {
                            #if os(macOS)
                            Label("Copy Config", systemImage: "doc.on.doc")
                            #else
                            Label("Copy Config for 2 Minutes", systemImage: "doc.on.doc")
                            #endif
                        }
                    } else {
                        Text("Couldn't read \(tunnel.name) from the keychain.")
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background)
            .navigationTitle(tunnel.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .sheetSize(width: 460, height: 560)
    }
}

/// The tunnel from the logo, lit up while connected.
struct StatusOrb: View {
    let status: NEVPNStatus
    var isUnanswered = false
    let size: CGFloat

    var body: some View {
        let isWarning = status == .connected && isUnanswered
        let isOn = status == .connected && !isUnanswered
        ZStack {
            Circle().fill(isOn ? Theme.glow : Theme.card)
            Image(systemName: isWarning ? "exclamationmark.triangle.fill" : isOn ? "lock.fill" : (status.isActive ? "ellipsis" : "lock.open.fill"))
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(isWarning ? Color.orange : isOn ? Theme.onGlow : Color.primary.opacity(0.75))
        }
        .frame(width: size, height: size)
        .animation(.easeInOut, value: status)
        .accessibilityHidden(true)
    }
}

/// Keeps its color when the window isn't in front, unlike the Mac's prominent button.
private struct ConnectButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isActive ? Color.white : Theme.onGlow)
            .background(isActive ? Theme.hill : Theme.glow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
