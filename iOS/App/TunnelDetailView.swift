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
    @State private var traffic: (received: Int64, sent: Int64)?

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
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ tunnel: Tunnel) -> some View {
        List {
            Section {
                VStack(spacing: 16) {
                    StatusOrb(status: tunnel.status, size: 92)
                    VStack(spacing: 4) {
                        Text(tunnel.status.label).font(.title2.bold())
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
                            traffic = await tunnel.traffic()
                            try? await Task.sleep(for: .seconds(2))
                        }
                    }
                    Button {
                        Task { await store.toggle(tunnel) }
                    } label: {
                        Text(tunnel.status.isActive ? "Disconnect" : "Connect")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(tunnel.status.isActive ? Theme.hill : Theme.glow)
                    .foregroundStyle(tunnel.status.isActive ? Color.white : Theme.onGlow)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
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
                            UIPasteboard.general.setItems(
                                [[UTType.utf8PlainText.identifier: config]],
                                options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(120)]
                            )
                        } label: {
                            Label("Copy Config for 2 Minutes", systemImage: "doc.on.doc")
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// The tunnel from the logo, lit up while connected.
struct StatusOrb: View {
    let status: NEVPNStatus
    let size: CGFloat

    var body: some View {
        let isOn = status == .connected
        ZStack {
            Circle().fill(isOn ? Theme.glow : Theme.card)
            Image(systemName: isOn ? "lock.fill" : (status.isActive ? "ellipsis" : "lock.open.fill"))
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(isOn ? Theme.onGlow : Color.primary.opacity(0.75))
        }
        .frame(width: size, height: size)
        .shadow(color: isOn ? Theme.glow.opacity(0.6) : .clear, radius: size * 0.3)
        .animation(.easeInOut, value: status)
        .accessibilityHidden(true)
    }
}
