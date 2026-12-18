// SPDX-License-Identifier: MIT

import Foundation
import os

/// The iPhone's side of setting up a tunnel on an Apple TV.
///
/// If the connection drops, the session stays, so nothing the person entered is lost.
/// Choosing this iPhone on the TV again gives the session a new connection.
@MainActor
final class TVSetupSession: ObservableObject, Identifiable {
    struct TVError: LocalizedError { let errorDescription: String? }

    static let lostConnection = String(localized: "Lost the connection to your Apple TV. Choose this iPhone again on the TV. What you entered here is kept.")

    let id = UUID()
    @Published private(set) var deviceName: String
    @Published private(set) var isConnected = false

    private let log = Logger(subsystem: "dev.joaodforce.warren", category: "tv-setup")
    private var channel: SetupChannel?
    private var answer: CheckedContinuation<String, Error>?

    init(deviceName: String, channel: SetupChannel) {
        self.deviceName = deviceName
        attach(channel, deviceName: deviceName)
    }

    /// Uses a new connection, after the TV connects again.
    func attach(_ channel: SetupChannel, deviceName: String) {
        let old = self.channel
        self.channel = channel
        self.deviceName = deviceName
        old?.close()
        finish(.failure(TVError(errorDescription: Self.lostConnection)))
        isConnected = true
        note("connected")
        Task { await listen(to: channel) }
    }

    func close() {
        channel?.close()
        channel = nil
        isConnected = false
        finish(.failure(TVError(errorDescription: Self.lostConnection)))
    }

    /// Sends a tunnel and waits until the TV has saved it. Returns the TV's confirmation.
    func send(id: UUID?, name: String, config: String, syncs: Bool) async throws -> String {
        guard isConnected, let channel, answer == nil else {
            throw TVError(errorDescription: Self.lostConnection)
        }
        note("sending a tunnel")
        return try await withCheckedThrowingContinuation { continuation in
            answer = continuation
            Task {
                do {
                    try await channel.send(.tunnel(id: id, name: name, config: config, syncs: syncs))
                } catch {
                    connectionEnded(channel, error)
                }
            }
        }
    }

    private func listen(to channel: SetupChannel) async {
        do {
            while true {
                switch try await channel.receive() {
                case .result(true, let message): finish(.success(message))
                case .result(false, let message): finish(.failure(TVError(errorDescription: message)))
                case .ping, .hello: break
                case .tunnel: throw SetupChannel.ChannelError.invalidMessage
                }
            }
        } catch {
            connectionEnded(channel, error)
        }
    }

    private func connectionEnded(_ channel: SetupChannel, _ error: Error) {
        guard self.channel === channel else { return } // Already replaced or closed.
        note("lost: \(error)")
        channel.close()
        self.channel = nil
        isConnected = false
        finish(.failure(TVError(errorDescription: Self.lostConnection)))
    }

    private func finish(_ result: Result<String, Error>) {
        answer?.resume(with: result)
        answer = nil
    }

    private func note(_ event: String) {
        log.notice("Apple TV setup: \(event, privacy: .public)")
        #if DEBUG
        print("[WarrenTest] tv setup: \(event)")
        fflush(stdout)
        #endif
    }
}
