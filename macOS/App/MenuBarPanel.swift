// SPDX-License-Identifier: MIT

import NetworkExtension
import SwiftUI

/// What opens from the menu bar: the connection at a glance, and a switch for each tunnel.
struct MenuBarPanel: View {
    @EnvironmentObject private var store: TunnelStore
    @EnvironmentObject private var commands: AppCommands
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    private var activeTunnel: Tunnel? { store.tunnels.first { $0.status.isActive } }

    var body: some View {
        VStack(spacing: 10) {
            header
            if store.tunnels.isEmpty {
                Text("No Tunnels")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if store.tunnels.count > 8 {
                ScrollView { rows }.frame(height: 320)
            } else {
                rows
            }
            HStack(spacing: 6) {
                Button("Open Warren") { openMain() }
                Spacer()
                Button {
                    openMain()
                    commands.addMode = .paste
                } label: {
                    Image(systemName: "plus")
                }
                .help("Add Tunnel")
                .accessibilityLabel("Add Tunnel")
                Button { NSApp.terminate(nil) } label: {
                    Image(systemName: "power")
                }
                .help("Quit Warren")
                .accessibilityLabel("Quit Warren")
            }
            .buttonStyle(PanelButtonStyle())
        }
        .padding(12)
        .frame(width: 300)
        .background(Theme.background)
    }

    private var header: some View {
        HStack(spacing: 12) {
            StatusOrb(status: activeTunnel?.status ?? .disconnected, isUnanswered: activeTunnel?.isUnanswered ?? false, size: 44)
                .shadow(color: activeTunnel?.isConnected == true ? Theme.glow.opacity(0.6) : .clear, radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(activeTunnel?.statusLabel ?? NEVPNStatus.disconnected.label).font(.headline)
                if let activeTunnel {
                    Text(verbatim: activeTunnel.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let hint = activeTunnel.statusHint {
                        Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else if activeTunnel.status == .connected {
                        ConnectionStats(tunnel: activeTunnel)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
    }

    private var rows: some View {
        VStack(spacing: 4) {
            ForEach(store.tunnels) { PanelRow(tunnel: $0) }
        }
    }

    private func openMain() {
        dismiss()
        openWindow(id: "main")
        NSApp.activate()
    }
}

/// How long the tunnel has been connected, and how much it has moved. Only runs while the panel is open.
private struct ConnectionStats: View {
    let tunnel: Tunnel
    @State private var traffic: TunnelStats?

    var body: some View {
        HStack(spacing: 8) {
            if let since = tunnel.manager.connection.connectedDate {
                Text(since, style: .timer)
            }
            if let traffic {
                stat(traffic.received, symbol: "arrow.down")
                    .accessibilityLabel("Received \(traffic.received.formatted(.byteCount(style: .binary)))")
                stat(traffic.sent, symbol: "arrow.up")
                    .accessibilityLabel("Sent \(traffic.sent.formatted(.byteCount(style: .binary)))")
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .task(id: tunnel.id) {
            traffic = nil
            while !Task.isCancelled {
                traffic = await tunnel.stats()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func stat(_ bytes: Int64, symbol: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).imageScale(.small)
            Text(bytes.formatted(.byteCount(style: .binary)))
        }
    }
}

private struct PanelRow: View {
    let tunnel: Tunnel
    @EnvironmentObject private var store: TunnelStore
    @State private var isHovered = false

    var body: some View {
        Toggle(isOn: Binding(
            get: { tunnel.status.isActive },
            set: { _ in Task { await store.toggle(tunnel) } }
        )) {
            HStack(spacing: 10) {
                StatusDot(tunnel: tunnel, offOpacity: 0.4)
                    .shadow(color: tunnel.isConnected ? Theme.glow : .clear, radius: 4)
                    .modifier(Pulse(isOn: tunnel.status.isActive && tunnel.status != .connected))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: tunnel.name)
                        .fontWeight(tunnel.status.isActive ? .semibold : .regular)
                    Text(verbatim: tunnel.server)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: tunnel.isSynced ? "icloud" : "icloud.slash")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .help(tunnel.isSynced ? "Synced" : "This device only")
                    .accessibilityLabel(tunnel.isSynced ? "Synced" : "This device only")
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(Theme.hill)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.glow.opacity(tunnel.isConnected ? 0.5 : (isHovered ? 0.25 : 0)))
        }
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

/// Breathes while a tunnel is connecting.
private struct Pulse: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.phaseAnimator([1, 0.3]) { $0.opacity($1) } animation: { _ in .easeInOut(duration: 0.6) }
        } else {
            content
        }
    }
}

/// The logo's hill and doorway for the menu bar: an outline when off, solid when connected.
/// A template image, so it takes the menu bar's own color.
enum MenuBarIcon {
    static let off = draw(filled: false)
    static let on = draw(filled: true)

    private static func draw(filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            let hill = arch(center: 10, width: 17, height: 12.5, straight: 1.5)
            let door = arch(center: 10, width: 6, height: 7, straight: 4)
            NSColor.black.set()
            if filled {
                hill.append(door)
                hill.windingRule = .evenOdd
                hill.fill()
            } else {
                for path in [hill, door] {
                    path.lineWidth = 1.5
                    path.lineJoinStyle = .round
                    path.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A flat-bottomed arch standing on the same ground line as the others.
    private static func arch(center: CGFloat, width: CGFloat, height: CGFloat, straight: CGFloat) -> NSBezierPath {
        let ground: CGFloat = 2.5, left = center - width / 2, right = center + width / 2
        let shoulder = ground + straight, top = ground + height
        let bend = 0.552 * (top - shoulder), curve = 0.552 * width / 2
        let path = NSBezierPath()
        path.move(to: NSPoint(x: left, y: ground))
        path.line(to: NSPoint(x: left, y: shoulder))
        path.curve(to: NSPoint(x: center, y: top), controlPoint1: NSPoint(x: left, y: shoulder + bend), controlPoint2: NSPoint(x: center - curve, y: top))
        path.curve(to: NSPoint(x: right, y: shoulder), controlPoint1: NSPoint(x: center + curve, y: top), controlPoint2: NSPoint(x: right, y: shoulder + bend))
        path.line(to: NSPoint(x: right, y: ground))
        path.close()
        return path
    }
}

private struct PanelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 10)
            .frame(minWidth: 30, minHeight: 28)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
