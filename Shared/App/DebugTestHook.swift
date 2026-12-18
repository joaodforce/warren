// SPDX-License-Identifier: MIT

#if DEBUG
import Foundation
import Network
import NetworkExtension

/// Lets a developer drive Warren on a device from the Mac, without typing a config
/// on the TV remote. Debug builds only. See TESTING.md.
///
/// Environment variables:
/// - `WARREN_TEST_CONFIG`: a wg-quick config, base64 encoded. Added if no tunnel has the name yet.
/// - `WARREN_TEST_LOCAL`: set it to keep the added tunnel off iCloud.
/// - `WARREN_TEST_NAME`: the tunnel's name. Defaults to "Warren Test".
/// - `WARREN_TEST_ACTION`: `connect`, `disconnect`, `delete`, `status`, `sync`, `unsync`, `resync` (off and on, twice), `rename` or `watch` (connects and reports the status each second).
/// - `WARREN_TEST_NEW_NAME`: the new name, with `rename`.
/// - `WARREN_TEST_HTTP`: `host:port` of a web server to fetch from, with `connect` (once connected) or `status`.
@MainActor
enum DebugTestHook {
    static func run(store: TunnelStore) async {
        let env = ProcessInfo.processInfo.environment
        guard let action = env["WARREN_TEST_ACTION"] else { return }
        let name = env["WARREN_TEST_NAME"] ?? "Warren Test"

        await store.reload()
        report("tunnels=\(store.tunnels.count) icloud=\(store.iCloudStatus ?? "unknown") error=\(store.lastError ?? "none")")

        if !store.tunnels.contains(where: { $0.name == name }),
           let data = env["WARREN_TEST_CONFIG"].flatMap({ Data(base64Encoded: $0) }) {
            do {
                report("adding \(name), the device may ask to allow VPN configurations")
                try await store.add(name: name, wgQuickConfig: String(decoding: data, as: UTF8.self), syncs: env["WARREN_TEST_LOCAL"] == nil)
                report("added")
            } catch {
                report("add failed: \(error.localizedDescription)")
                return
            }
        }
        guard let tunnel = store.tunnels.first(where: { $0.name == name }) else {
            report("no tunnel named \(name)")
            return
        }

        let proto = tunnel.manager.protocolConfiguration as? NETunnelProviderProtocol
        report("synced=\(tunnel.isSynced)")
        report("config in keychain: \(TunnelKeychain.config(for: tunnel.id) != nil), in VPN profile: \(proto?.legacyConfig != nil)")

        switch action {
        case "connect":
            if !tunnel.status.isActive { await store.toggle(tunnel) }
            for _ in 0..<40 where tunnel.status != .connected { try? await Task.sleep(for: .milliseconds(500)) }
            report("status=\(label(tunnel, store)) error=\(store.lastError ?? "none")")
            if let target = env["WARREN_TEST_HTTP"] { report("http: \(await fetch(target))") }
            await reportRuntime(tunnel)
        case "disconnect":
            if tunnel.status.isActive { await store.toggle(tunnel) }
            for _ in 0..<20 where tunnel.status != .disconnected { try? await Task.sleep(for: .milliseconds(500)) }
            report("status=\(label(tunnel, store))")
        case "sync", "unsync":
            await store.setSynced(tunnel, action == "sync")
            report("synced=\(store.tunnels.first { $0.name == name }?.isSynced == true) status=\(label(tunnel, store)) error=\(store.lastError ?? "none")")
            try? await Task.sleep(for: .seconds(8)) // Time to reach iCloud before the app is closed.
        case "resync":
            // Turns sync off and on again, then waits for iCloud's answers.
            for _ in 0..<2 {
                for syncs in [false, true] {
                    guard let current = store.tunnels.first(where: { $0.name == name }) else { break }
                    await store.setSynced(current, syncs)
                    try? await Task.sleep(for: .seconds(3))
                }
            }
            report("still here: \(store.tunnels.contains { $0.name == name }) status=\(label(tunnel, store))")
        case "rename":
            await store.rename(tunnel, to: env["WARREN_TEST_NEW_NAME"] ?? name)
            report("names=\(store.tunnels.map(\.name)) status=\(label(tunnel, store)) error=\(store.lastError ?? "none")")
            try? await Task.sleep(for: .seconds(8))
        case "watch":
            // Connects, then reports the status each second, to check for a server that doesn't answer.
            if !tunnel.status.isActive { await store.toggle(tunnel) }
            for second in 0..<(Int(env["WARREN_TEST_SECONDS"] ?? "") ?? 25) {
                try? await Task.sleep(for: .seconds(1))
                report("\(second + 1)s status=\(label(tunnel, store))")
            }
            await reportRuntime(tunnel)
        case "delete":
            await store.delete(tunnel)
            report("deleted, tunnels=\(store.tunnels.count)")
        default:
            report("status=\(label(tunnel, store))")
            if let target = env["WARREN_TEST_HTTP"] { report("http: \(await fetch(target))") }
            await reportRuntime(tunnel)
        }
        try? await Task.sleep(for: .seconds(2))
        report("done icloud=\(store.iCloudStatus ?? "unknown")")
    }

    /// The store's current label, because the tunnel passed around here is an older copy.
    private static func label(_ tunnel: Tunnel, _ store: TunnelStore) -> String {
        (store.tunnels.first { $0.id == tunnel.id } ?? tunnel).statusLabel
    }

    private static func report(_ message: String) {
        print("[WarrenTest] \(message)")
        fflush(stdout)
    }

    /// Asks the tunnel extension for its counters. Never prints keys.
    private static func reportRuntime(_ tunnel: Tunnel) async {
        guard let session = tunnel.manager.connection as? NETunnelProviderSession, tunnel.status == .connected else { return }
        let data: Data? = await withCheckedContinuation { continuation in
            do {
                try session.sendProviderMessage(Data([0])) { continuation.resume(returning: $0) }
            } catch {
                continuation.resume(returning: nil)
            }
        }
        let wanted = ["last_handshake_time_sec", "rx_bytes", "tx_bytes"]
        let lines = String(decoding: data ?? Data(), as: UTF8.self).split(separator: "\n")
            .filter { line in wanted.contains { line.hasPrefix($0 + "=") } }
        report("runtime: \(lines.joined(separator: " "))")
    }

    /// A plain HTTP GET over TCP, so App Transport Security doesn't get in the way.
    private static func fetch(_ target: String) async -> String {
        let parts = target.split(separator: ":")
        guard parts.count == 2, let port = NWEndpoint.Port(String(parts[1])) else { return "bad target" }
        let connection = NWConnection(host: NWEndpoint.Host(String(parts[0])), port: port, using: .tcp)
        defer { connection.cancel() }
        let timeout = Task {
            try await Task.sleep(for: .seconds(15))
            connection.cancel()
        }
        defer { timeout.cancel() }
        return await withCheckedContinuation { continuation in
            connection.start(queue: .global())
            let request = Data("GET / HTTP/1.0\r\nHost: \(target)\r\n\r\n".utf8)
            connection.send(content: request, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(returning: "send failed: \(error)")
                    return
                }
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, error in
                    if let data {
                        let reply = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: " | ")
                        continuation.resume(returning: "reply: \(reply)")
                    } else {
                        continuation.resume(returning: "no reply: \(error.map { "\($0)" } ?? "closed")")
                    }
                }
            })
        }
    }
}
#endif
