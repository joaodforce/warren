// SPDX-License-Identifier: MIT

import Foundation

/// WireGuard counters since a tunnel connected, summed over its peers.
struct TunnelStats: Equatable {
    var received: Int64 = 0
    var sent: Int64 = 0
    /// Nil until a server has answered.
    var lastHandshake: Date?

    /// Reads the runtime configuration that WireGuardKit's adapter returns.
    init(runtimeConfiguration: String) {
        for line in runtimeConfiguration.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2, let value = Int64(parts[1]) else { continue }
            switch parts[0] {
            case "rx_bytes": received += value
            case "tx_bytes": sent += value
            case "last_handshake_time_sec" where value > 0:
                let date = Date(timeIntervalSince1970: TimeInterval(value))
                lastHandshake = max(lastHandshake ?? date, date)
            default: break
            }
        }
    }
}

/// Works out whether the server has stopped answering.
///
/// WireGuard has no connection of its own: the system says "connected" as soon as the tunnel
/// is set up, whether or not a server is there. An old handshake alone proves nothing either,
/// because a tunnel nobody is using stays quiet. So this looks for data that goes out,
/// without a current handshake, while nothing comes back.
struct AnswerWatch {
    /// How long to wait for an answer. WireGuard retries a handshake every 5 seconds.
    static let patience: TimeInterval = 12
    /// WireGuard stops using a handshake's keys after this long.
    static let handshakeLifetime: TimeInterval = 180

    private var last: TunnelStats?
    private var waitingSince: Date?

    /// Takes the latest counters, and returns true if the server isn't answering.
    mutating func update(_ stats: TunnelStats, connectedSince: Date?, now: Date = .now) -> Bool {
        let previous = last
        last = stats
        let hasHandshake = stats.lastHandshake.map { now.timeIntervalSince($0) <= Self.handshakeLifetime } ?? false
        if hasHandshake || (previous.map { stats.received != $0.received } ?? false) {
            waitingSince = nil
        } else if waitingSince == nil {
            if let previous {
                if stats.sent > previous.sent { waitingSince = now }
            } else if stats.lastHandshake == nil, stats.sent > 0 {
                // The app opened after the tunnel started, and it has never had an answer.
                waitingSince = connectedSince ?? now
            }
        }
        return waitingSince.map { now.timeIntervalSince($0) >= Self.patience } ?? false
    }
}
