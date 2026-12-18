// SPDX-License-Identifier: MIT

import Foundation
import NetworkExtension
import WireGuardKit

/// One VPN profile that Warren manages.
struct Tunnel: Identifiable {
    let manager: NETunnelProviderManager

    var id: ObjectIdentifier { ObjectIdentifier(manager) }
    var name: String { manager.localizedDescription ?? "Unnamed" }
    var server: String { manager.protocolConfiguration?.serverAddress ?? "" }
    var status: NEVPNStatus { manager.connection.status }
}

/// Loads, adds, connects and deletes Warren's tunnels through NETunnelProviderManager.
@MainActor
final class TunnelStore: ObservableObject {
    @Published private(set) var tunnels: [Tunnel] = []
    @Published var lastError: String?

    private var statusObserver: NSObjectProtocol?

    init() {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        Task { await reload() }
    }

    deinit {
        if let statusObserver { NotificationCenter.default.removeObserver(statusObserver) }
    }

    func reload() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            tunnels = managers
                .filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Bundle.main.warrenTunnelBundleIdentifier }
                .map(Tunnel.init)
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            #if targetEnvironment(simulator)
            lastError = "VPN tunnels don't run in the Simulator. Use a real Apple TV to add and connect tunnels."
            #else
            lastError = "Couldn't load tunnels: \(error.localizedDescription)"
            #endif
        }
    }

    /// Parses a wg-quick config and saves it as a new VPN profile.
    func add(name: String, wgQuickConfig rawConfig: String) async throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw AddTunnelError.missingName }
        guard !tunnels.contains(where: { $0.name == trimmedName }) else { throw AddTunnelError.duplicateName }

        let config = WgQuickConfigNormalizer.normalize(rawConfig)
        let tunnelConfiguration: TunnelConfiguration
        do {
            tunnelConfiguration = try TunnelConfiguration(fromWgQuickConfig: config, called: trimmedName)
        } catch {
            throw AddTunnelError.invalidConfig(String(describing: error))
        }

        let manager = NETunnelProviderManager()
        manager.localizedDescription = trimmedName
        manager.protocolConfiguration = NETunnelProviderProtocol(wgQuickConfig: config, tunnelConfiguration: tunnelConfiguration)
        manager.isEnabled = true
        try await manager.saveToPreferences()
        await reload()
    }

    func toggle(_ tunnel: Tunnel) async {
        switch tunnel.status {
        case .connected, .connecting, .reasserting:
            tunnel.manager.connection.stopVPNTunnel()
        default:
            await connect(tunnel)
        }
    }

    private func connect(_ tunnel: Tunnel) async {
        let manager = tunnel.manager
        do {
            if !manager.isEnabled {
                manager.isEnabled = true
                try await manager.saveToPreferences()
                try await manager.loadFromPreferences()
            }
            try manager.connection.startVPNTunnel()
        } catch {
            lastError = "Couldn't connect \(tunnel.name): \(error.localizedDescription)"
        }
    }

    func delete(_ tunnel: Tunnel) async {
        do {
            tunnel.manager.connection.stopVPNTunnel()
            try await tunnel.manager.removeFromPreferences()
        } catch {
            lastError = "Couldn't delete \(tunnel.name): \(error.localizedDescription)"
        }
        await reload()
    }
}

enum AddTunnelError: LocalizedError {
    case missingName
    case duplicateName
    case invalidConfig(String)

    var errorDescription: String? {
        switch self {
        case .missingName: return "Give the tunnel a name."
        case .duplicateName: return "A tunnel with that name already exists."
        case .invalidConfig(let detail): return "That doesn't look like a valid WireGuard config (\(detail))."
        }
    }
}

extension NEVPNStatus {
    var label: String {
        switch self {
        case .invalid: return "Invalid"
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting…"
        case .connected: return "Connected"
        case .reasserting: return "Reconnecting…"
        case .disconnecting: return "Disconnecting…"
        @unknown default: return "Unknown"
        }
    }

    var isActive: Bool { self == .connected || self == .connecting || self == .reasserting }
}
