// SPDX-License-Identifier: MIT

import Foundation
import NetworkExtension
import WireGuardKit

/// One VPN profile that Warren manages.
struct Tunnel: Identifiable {
    let manager: NETunnelProviderManager

    /// The stable ID shared with the tunnel's iCloud record.
    var id: UUID { tunnelProtocol?.warrenID ?? UUID(uuidString: "00000000-0000-0000-0000-000000000000")! }
    var name: String { manager.localizedDescription ?? "Unnamed" }
    var server: String { manager.protocolConfiguration?.serverAddress ?? "" }
    var status: NEVPNStatus { manager.connection.status }
    var wgQuickConfig: String? { tunnelProtocol?.wgQuickConfig }

    private var tunnelProtocol: NETunnelProviderProtocol? { manager.protocolConfiguration as? NETunnelProviderProtocol }
}

/// Loads, adds, connects and deletes Warren's tunnels through NETunnelProviderManager,
/// and keeps them in step with iCloud through `TunnelSync`.
///
/// The VPN profiles on each device are the local copy. iCloud holds the shared copy.
@MainActor
final class TunnelStore: ObservableObject {
    @Published private(set) var tunnels: [Tunnel] = []
    @Published var lastError: String?
    @Published private(set) var iCloudStatus: String?

    private var sync: TunnelSync?
    private var statusObserver: NSObjectProtocol?

    init(enableSync: Bool = true) {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        if enableSync {
            sync = TunnelSync(store: self)
        }
        Task {
            await reload()
            sync?.uploadAllIfFirstRun(ids: tunnels.map(\.id))
        }
    }

    deinit {
        if let statusObserver { NotificationCenter.default.removeObserver(statusObserver) }
    }

    func setICloudStatus(_ status: String?) {
        iCloudStatus = status
    }

    func reload() async {
        do {
            var managers = try await NETunnelProviderManager.loadAllFromPreferences()
                .filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Bundle.main.warrenTunnelBundleIdentifier }

            // Profiles made before iCloud sync have no Warren ID yet: give them one.
            for manager in managers where (manager.protocolConfiguration as? NETunnelProviderProtocol)?.warrenID == nil {
                guard let proto = manager.protocolConfiguration as? NETunnelProviderProtocol else { continue }
                var providerConfiguration = proto.providerConfiguration ?? [:]
                providerConfiguration[NETunnelProviderProtocol.warrenIDKey] = UUID().uuidString
                proto.providerConfiguration = providerConfiguration
                manager.protocolConfiguration = proto
                try? await manager.saveToPreferences()
            }
            managers = managers.filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.warrenID != nil }

            tunnels = managers
                .map(Tunnel.init)
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            #if targetEnvironment(simulator)
            lastError = "VPN tunnels don't run in the Simulator. Use a real device to add and connect tunnels."
            #else
            lastError = "Couldn't load tunnels: \(error.localizedDescription)"
            #endif
        }
    }

    // MARK: - Local changes

    /// Parses a wg-quick config and saves it as a new VPN profile, then queues it for iCloud.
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

        let id = UUID()
        try await saveProfile(manager: NETunnelProviderManager(), id: id, name: trimmedName, config: config, tunnelConfiguration: tunnelConfiguration, enable: true)
        await reload()
        sync?.tunnelSaved(id)
    }

    func toggle(_ tunnel: Tunnel) async {
        if tunnel.status.isActive {
            tunnel.manager.connection.stopVPNTunnel()
        } else {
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
            sync?.tunnelDeleted(tunnel.id)
        } catch {
            lastError = "Couldn't delete \(tunnel.name): \(error.localizedDescription)"
        }
        await reload()
    }

    // MARK: - Changes from iCloud

    /// What iCloud needs to save a tunnel's record.
    func snapshot(of id: UUID) -> (name: String, wgQuickConfig: String)? {
        guard let tunnel = tunnels.first(where: { $0.id == id }), let config = tunnel.wgQuickConfig else { return nil }
        return (tunnel.name, config)
    }

    /// Creates or updates the local VPN profile for a tunnel that changed in iCloud.
    func applyRemote(id: UUID, name: String, wgQuickConfig config: String) async {
        let existing = tunnels.first(where: { $0.id == id })
        if let existing, existing.name == name, existing.wgQuickConfig == config { return }

        guard let tunnelConfiguration = try? TunnelConfiguration(fromWgQuickConfig: config, called: name) else {
            lastError = "A tunnel from iCloud, \(name), has a config Warren can't read."
            return
        }
        var uniqueName = name
        var suffix = 2
        while tunnels.contains(where: { $0.name == uniqueName && $0.id != id }) {
            uniqueName = "\(name) (\(suffix))"
            suffix += 1
        }
        do {
            // A profile from iCloud is not switched on, so it doesn't replace the active VPN.
            try await saveProfile(manager: existing?.manager ?? NETunnelProviderManager(), id: id, name: uniqueName, config: config, tunnelConfiguration: tunnelConfiguration, enable: existing?.manager.isEnabled ?? false)
        } catch {
            lastError = "Couldn't save \(name) from iCloud: \(error.localizedDescription)"
        }
        await reload()
    }

    /// Removes the local VPN profile of a tunnel that was deleted in iCloud.
    func applyRemoteDeletion(id: UUID) async {
        guard let tunnel = tunnels.first(where: { $0.id == id }) else { return }
        tunnel.manager.connection.stopVPNTunnel()
        try? await tunnel.manager.removeFromPreferences()
        await reload()
    }

    private func saveProfile(manager: NETunnelProviderManager, id: UUID, name: String, config: String, tunnelConfiguration: TunnelConfiguration, enable: Bool) async throws {
        manager.localizedDescription = name
        manager.protocolConfiguration = NETunnelProviderProtocol(wgQuickConfig: config, tunnelConfiguration: tunnelConfiguration, warrenID: id)
        manager.isEnabled = enable
        try await manager.saveToPreferences()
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
