// SPDX-License-Identifier: MIT

import Foundation
import Network
import NetworkExtension
import os
import WireGuardKit

/// One VPN profile that Warren manages.
struct Tunnel: Identifiable {
    let manager: NETunnelProviderManager

    /// The stable ID shared with the tunnel's iCloud record.
    var id: UUID { tunnelProtocol?.warrenID ?? UUID(uuidString: "00000000-0000-0000-0000-000000000000")! }
    var name: String { manager.localizedDescription ?? String(localized: "Unnamed") }
    var server: String { manager.protocolConfiguration?.serverAddress ?? "" }
    var status: NEVPNStatus {
        #if DEBUG
        if let demo { return demo.status }
        #endif
        return manager.connection.status
    }
    var wgQuickConfig: String? {
        #if DEBUG
        if let demo { return demo.config }
        #endif
        return tunnelProtocol?.wgQuickConfig
    }
    /// When the tunnel connected, if it's on.
    var connectedSince: Date? {
        #if DEBUG
        if let demo { return demo.since }
        #endif
        return manager.connection.connectedDate
    }
    /// False for a tunnel that stays on this device.
    var isSynced: Bool { tunnelProtocol?.isSynced ?? true }

    /// True when the tunnel is on, but nothing comes back from the server. Set by the store.
    var isUnanswered = false
    /// On, and as far as Warren can tell, working.
    var isConnected: Bool { status == .connected && !isUnanswered }
    var statusLabel: String {
        status == .connected && isUnanswered ? String(localized: "No answer from the server") : status.label
    }
    /// What to do about `statusLabel`, if anything.
    var statusHint: String? {
        status == .connected && isUnanswered ? String(localized: "Check the server address, port and keys, and your internet connection.") : nil
    }

    init(manager: NETunnelProviderManager) {
        self.manager = manager
    }

    #if DEBUG
    /// Set on the made-up tunnels in screenshots: see `DemoTunnels`.
    private var demo: DemoTunnels.State?

    init(manager: NETunnelProviderManager, demo: DemoTunnels.State) {
        self.manager = manager
        self.demo = demo
    }
    #endif

    /// WireGuard's counters since the tunnel connected, from its extension.
    @MainActor
    func stats() async -> TunnelStats? {
        #if DEBUG
        if let demo { return demo.status == .connected ? demo.stats : nil }
        #endif
        guard status == .connected, let session = manager.connection as? NETunnelProviderSession else { return nil }
        let data: Data? = await withCheckedContinuation { continuation in
            do {
                try session.sendProviderMessage(Data([0])) { continuation.resume(returning: $0) }
            } catch {
                continuation.resume(returning: nil)
            }
        }
        return data.map { TunnelStats(runtimeConfiguration: String(decoding: $0, as: UTF8.self)) }
    }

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

    private let log = Logger(subsystem: "dev.joaodforce.warren", category: "store")
    private var sync: TunnelSync?
    private var statusObserver: NSObjectProtocol?
    /// Tunnels whose config was saved since the app started. A reload can be working from
    /// a list that's older than the save, so its cleanup must never delete these.
    private var savedIDs: Set<UUID> = []
    private var reloadTask: Task<Void, Never>?
    /// Tunnels whose sync setting is changing right now. A deletion from iCloud must not remove them.
    private var changingSyncIDs: Set<UUID> = []
    /// Watches each connected tunnel for a server that doesn't answer.
    private var answerWatches: [UUID: (since: Date?, watch: AnswerWatch)] = [:]
    private var watchTask: Task<Void, Never>?
    #if os(macOS)
    /// The tunnel waiting for another one to turn off.
    private var requestedID: UUID?
    #endif

    init(enableSync: Bool = true) {
        #if DEBUG
        if DemoTunnels.isOn {
            tunnels = DemoTunnels.make()
            iCloudStatus = String(localized: "Syncing with iCloud")
            return
        }
        #endif
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
        if enableSync {
            sync = TunnelSync(store: self)
        }
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.checkAnswers()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        Task {
            await reload()
            sync?.uploadAllIfFirstRun(ids: tunnels.map(\.id))
        }
    }

    deinit {
        watchTask?.cancel()
        if let statusObserver { NotificationCenter.default.removeObserver(statusObserver) }
    }

    private func checkAnswers() async {
        // More than one can be connected on the Mac.
        let connected = tunnels.filter { $0.status == .connected }
        answerWatches = answerWatches.filter { id, _ in connected.contains { $0.id == id } }
        var unanswered: Set<UUID> = []
        for tunnel in connected {
            let since = tunnel.manager.connection.connectedDate
            guard let stats = await tunnel.stats() else {
                if tunnel.isUnanswered { unanswered.insert(tunnel.id) }
                continue
            }
            if stats.lastHandshake == nil, stats.sent == 0 { probe(tunnel) }
            var entry = answerWatches[tunnel.id] ?? (since, AnswerWatch())
            if entry.since != since { entry = (since, AnswerWatch()) }
            if entry.watch.update(stats, connectedSince: since) { unanswered.insert(tunnel.id) }
            answerWatches[tunnel.id] = entry
        }
        for index in tunnels.indices where tunnels[index].isUnanswered != unanswered.contains(tunnels[index].id) {
            tunnels[index].isUnanswered.toggle()
        }
    }

    /// WireGuard only contacts the server when there's something to send. If nothing has used the
    /// tunnel yet, this sends one tiny packet into it, so a wrong setup shows up right away.
    private func probe(_ tunnel: Tunnel) {
        guard let config = tunnel.wgQuickConfig,
              let configuration = try? TunnelConfiguration(fromWgQuickConfig: config),
              let range = configuration.peers.first?.allowedIPs.first(where: { $0.address is IPv4Address }) ?? configuration.peers.first?.allowedIPs.first,
              range.networkPrefixLength > 0 else { return } // A full tunnel always has traffic.
        var bytes = [UInt8](range.address.rawValue)
        // The network's own address isn't a host, so use the first one after it.
        if Int(range.networkPrefixLength) < bytes.count * 8 - 1, bytes[bytes.count - 1] < 255 { bytes[bytes.count - 1] += 1 }
        let host: Network.NWEndpoint.Host
        if let address = IPv4Address(Data(bytes)) { host = .ipv4(address) } else if let address = IPv6Address(Data(bytes)) { host = .ipv6(address) } else { return }
        let connection = NWConnection(host: host, port: 9, using: .udp) // The "discard" port.
        connection.start(queue: .global())
        connection.send(content: Data([0]), completion: .contentProcessed { _ in connection.cancel() })
    }

    func setICloudStatus(_ status: String?) {
        iCloudStatus = status
    }

    /// Loads the tunnels. Reloads run one after another, because overlapping ones can
    /// save the same VPN profile twice and fail with "configuration is stale".
    func reload() async {
        #if DEBUG
        if DemoTunnels.isOn { return }
        #endif
        let previous = reloadTask
        let task = Task {
            await previous?.value
            await loadTunnels()
        }
        reloadTask = task
        await task.value
    }

    private func loadTunnels() async {
        do {
            var managers = try await NETunnelProviderManager.loadAllFromPreferences()
                .filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Bundle.main.warrenTunnelBundleIdentifier }

            for manager in managers {
                await migrate(manager)
            }
            managers = managers.filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.warrenID != nil }

            let unanswered = Set(tunnels.filter(\.isUnanswered).map(\.id))
            tunnels = managers
                .map { manager in
                    var tunnel = Tunnel(manager: manager)
                    tunnel.isUnanswered = unanswered.contains(tunnel.id)
                    return tunnel
                }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            TunnelKeychain.deleteAll(except: Set(tunnels.map(\.id)).union(savedIDs))
        } catch {
            #if targetEnvironment(simulator)
            lastError = String(localized: "VPN tunnels don't run in the Simulator. Use a real device to add and connect tunnels.")
            #else
            lastError = String(localized: "Couldn't load tunnels: \(error.localizedDescription)")
            #endif
        }
    }

    /// Updates profiles made by early builds: gives them a Warren ID, and moves the
    /// config out of the VPN profile into the keychain.
    private func migrate(_ manager: NETunnelProviderManager) async {
        guard let proto = manager.protocolConfiguration as? NETunnelProviderProtocol else { return }
        // Saving a profile can interrupt its tunnel, so wait until it's off.
        guard proto.warrenID == nil || (proto.legacyConfig != nil && !manager.connection.status.isActive) else { return }

        var providerConfiguration = proto.providerConfiguration ?? [:]
        let id = proto.warrenID ?? UUID()
        providerConfiguration[NETunnelProviderProtocol.warrenIDKey] = id.uuidString
        savedIDs.insert(id)

        do {
            if let legacyConfig = proto.legacyConfig {
                if TunnelKeychain.config(for: id) == nil { try TunnelKeychain.save(legacyConfig, for: id) }
                // Only drop the old copy once the keychain can return the config.
                if TunnelKeychain.config(for: id) != nil {
                    providerConfiguration[NETunnelProviderProtocol.legacyConfigKey] = nil
                }
            }
            proto.providerConfiguration = providerConfiguration
            manager.protocolConfiguration = proto
            try await manager.saveToPreferences()
        } catch {
            // The old copy still works, and the next reload tries again.
            log.error("Couldn't migrate a tunnel: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Local changes

    /// Parses a wg-quick config and saves it as a new VPN profile, then queues it for iCloud
    /// unless `syncs` is false.
    ///
    /// Pass an `id` for a tunnel that already exists on another device, so both copies
    /// share one iCloud record. Returns the tunnel's ID.
    @discardableResult
    func add(id: UUID = UUID(), name: String, wgQuickConfig rawConfig: String, syncs: Bool = true) async throws -> UUID {
        if tunnels.contains(where: { $0.id == id }) { return id }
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

        try await saveProfile(manager: NETunnelProviderManager(), id: id, name: trimmedName, config: config, tunnelConfiguration: tunnelConfiguration, enable: true, syncs: syncs)
        await reload()
        if syncs { sync?.tunnelSaved(id) }
        return id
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
        #if os(macOS)
        requestedID = tunnel.id
        await disconnectOthers(than: tunnel)
        // Someone picked another tunnel while this one was waiting.
        guard requestedID == tunnel.id else { return }
        requestedID = nil
        #endif
        do {
            if !manager.isEnabled {
                manager.isEnabled = true
                try await manager.saveToPreferences()
                try await manager.loadFromPreferences()
            }
            try manager.connection.startVPNTunnel()
        } catch {
            lastError = String(localized: "Couldn't connect \(tunnel.name): \(error.localizedDescription)")
        }
    }

    #if os(macOS)
    /// The Mac allows several tunnels at once, unlike iOS and tvOS. When they cover the same
    /// addresses only one gets the traffic, so Warren runs one at a time, as the official
    /// WireGuard app does: it turns the others off, and waits for that before connecting.
    private func disconnectOthers(than tunnel: Tunnel) async {
        let others = tunnels.filter { $0.id != tunnel.id && $0.status != .disconnected && $0.status != .invalid }
        for other in others { other.manager.connection.stopVPNTunnel() }
        for _ in 0..<50 where others.contains(where: { $0.status != .disconnected && $0.status != .invalid }) {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
    #endif

    func delete(_ tunnel: Tunnel) async {
        let isSynced = tunnel.isSynced
        do {
            tunnel.manager.connection.stopVPNTunnel()
            try await tunnel.manager.removeFromPreferences()
            TunnelKeychain.delete(tunnel.id)
            if isSynced { sync?.tunnelDeleted(tunnel.id) }
        } catch {
            lastError = String(localized: "Couldn't delete \(tunnel.name): \(error.localizedDescription)")
        }
        await reload()
    }

    func rename(_ tunnel: Tunnel, to newName: String) async {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name != tunnel.name else { return }
        do {
            guard !name.isEmpty else { throw AddTunnelError.missingName }
            guard !tunnels.contains(where: { $0.name == name }) else { throw AddTunnelError.duplicateName }
            let previous = tunnel.manager.localizedDescription
            tunnel.manager.localizedDescription = name
            do {
                try await tunnel.manager.saveToPreferences()
            } catch {
                tunnel.manager.localizedDescription = previous
                throw error
            }
        } catch {
            lastError = String(localized: "Couldn't rename \(tunnel.name): \(error.localizedDescription)")
            return
        }
        await reload()
        if tunnel.isSynced { sync?.tunnelSaved(tunnel.id) }
    }

    /// Starts syncing a tunnel, or keeps it on this device only. Turning sync off deletes
    /// the iCloud copy, which removes the tunnel from the other devices.
    func setSynced(_ tunnel: Tunnel, _ syncs: Bool) async {
        guard tunnel.isSynced != syncs,
              let proto = tunnel.manager.protocolConfiguration as? NETunnelProviderProtocol else { return }
        changingSyncIDs.insert(tunnel.id)
        defer { changingSyncIDs.remove(tunnel.id) }
        let previous = proto.providerConfiguration
        do {
            proto.providerConfiguration?[NETunnelProviderProtocol.localOnlyKey] = syncs ? nil : true
            tunnel.manager.protocolConfiguration = proto
            try await tunnel.manager.saveToPreferences()
        } catch {
            proto.providerConfiguration = previous
            tunnel.manager.protocolConfiguration = proto
            lastError = String(localized: "Couldn't change iCloud sync for \(tunnel.name): \(error.localizedDescription)")
            await reload()
            return
        }
        await reload()
        if syncs { sync?.tunnelSaved(tunnel.id) } else { sync?.tunnelDeleted(tunnel.id) }
    }

    // MARK: - Changes from iCloud

    /// What iCloud needs to save a tunnel's record. Nil for tunnels that don't sync, so
    /// they can't be uploaded by any route.
    func snapshot(of id: UUID) -> (name: String, wgQuickConfig: String)? {
        guard let tunnel = tunnels.first(where: { $0.id == id }), tunnel.isSynced, let config = tunnel.wgQuickConfig else { return nil }
        return (tunnel.name, config)
    }

    /// Creates or updates the local VPN profile for a tunnel that changed in iCloud.
    func applyRemote(id: UUID, name: String, wgQuickConfig config: String) async {
        let existing = tunnels.first(where: { $0.id == id })
        if let existing, !existing.isSynced { return }
        if let existing, existing.name == name, existing.wgQuickConfig == config { return }

        guard let tunnelConfiguration = try? TunnelConfiguration(fromWgQuickConfig: config, called: name) else {
            lastError = String(localized: "A tunnel from iCloud, \(name), has a config Warren can't read.")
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
            try await saveProfile(manager: existing?.manager ?? NETunnelProviderManager(), id: id, name: uniqueName, config: config, tunnelConfiguration: tunnelConfiguration, enable: existing?.manager.isEnabled ?? false, syncs: true)
        } catch {
            lastError = String(localized: "Couldn't save \(name) from iCloud: \(error.localizedDescription)")
        }
        await reload()
    }

    /// Removes the local VPN profile of a tunnel that was deleted in iCloud.
    func applyRemoteDeletion(id: UUID) async {
        guard let tunnel = tunnels.first(where: { $0.id == id }), tunnel.isSynced, !changingSyncIDs.contains(id) else { return }
        tunnel.manager.connection.stopVPNTunnel()
        try? await tunnel.manager.removeFromPreferences()
        await reload()
    }

    private func saveProfile(manager: NETunnelProviderManager, id: UUID, name: String, config: String, tunnelConfiguration: TunnelConfiguration, enable: Bool, syncs: Bool) async throws {
        savedIDs.insert(id)
        let previousConfig = TunnelKeychain.config(for: id)
        try TunnelKeychain.save(config, for: id)

        manager.localizedDescription = name
        manager.protocolConfiguration = NETunnelProviderProtocol(tunnelConfiguration: tunnelConfiguration, warrenID: id, isSynced: syncs)
        manager.isEnabled = enable
        do {
            try await manager.saveToPreferences()
        } catch {
            // Keep the keychain in step with the profile that's still there, if any.
            if let previousConfig {
                try? TunnelKeychain.save(previousConfig, for: id)
            } else {
                TunnelKeychain.delete(id)
            }
            throw error
        }
    }
}

enum AddTunnelError: LocalizedError {
    case missingName
    case duplicateName
    case invalidConfig(String)

    var errorDescription: String? {
        switch self {
        case .missingName: return String(localized: "Give the tunnel a name.")
        case .duplicateName: return String(localized: "A tunnel with that name already exists.")
        case .invalidConfig(let detail): return String(localized: "That doesn't look like a valid WireGuard config (\(detail)).")
        }
    }
}

extension NEVPNStatus {
    var label: String {
        switch self {
        case .invalid: return String(localized: "Invalid")
        case .disconnected: return String(localized: "Disconnected")
        case .connecting: return String(localized: "Connecting…")
        case .connected: return String(localized: "Connected")
        case .reasserting: return String(localized: "Reconnecting…")
        case .disconnecting: return String(localized: "Disconnecting…")
        @unknown default: return String(localized: "Unknown")
        }
    }

    var isActive: Bool { self == .connected || self == .connecting || self == .reasserting }
}
