// SPDX-License-Identifier: MIT

import Foundation
import Network

/// What the Apple TV and iPhone apps say to each other while setting up a tunnel.
enum SetupMessage: Codable {
    /// TV to iPhone: the connection is up.
    case hello(deviceName: String)
    /// iPhone to TV: save this tunnel. `id` is set when the iPhone already has it, so
    /// the copies stay one tunnel in iCloud. `syncs` is false if it should stay on the TV.
    case tunnel(id: UUID?, name: String, config: String, syncs: Bool?)
    /// TV to iPhone: how saving went.
    case result(ok: Bool, message: String)
    /// TV to iPhone, every few seconds: keeps the connection from going idle, and shows early if it's gone.
    case ping
}

/// Sends and receives `SetupMessage`s over the encrypted connection the system makes
/// between the two apps. Each message is JSON with its length in front, because a
/// connection can split or join what's sent.
@MainActor
final class SetupChannel {
    /// The name in both apps' `NSApplicationServices` Info.plist entries.
    nonisolated static let serviceName = "Warren-Setup"

    enum ChannelError: LocalizedError {
        case closed
        case invalidMessage

        var errorDescription: String? {
            switch self {
            case .closed: return String(localized: "The connection to the other device was lost.")
            case .invalidMessage: return String(localized: "The other device sent something Warren doesn't understand. Update Warren on both devices.")
            }
        }
    }

    private static let maximumMessageSize = 128 * 1024
    private let connection: NWConnection

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    /// Waits until the connection is ready.
    func open() async throws {
        let connection = connection
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                // All callbacks arrive on the main queue, so this flag is safe.
                var finished = false
                connection.stateUpdateHandler = { state in
                    guard !finished else { return }
                    switch state {
                    case .ready:
                        finished = true
                        continuation.resume()
                    case .failed(let error):
                        finished = true
                        continuation.resume(throwing: error)
                    case .cancelled:
                        finished = true
                        continuation.resume(throwing: ChannelError.closed)
                    default:
                        break
                    }
                }
                connection.start(queue: .main)
            }
        } onCancel: {
            connection.cancel()
        }
    }

    func send(_ message: SetupMessage) async throws {
        let body = try JSONEncoder().encode(message)
        var length = UInt32(body.count).bigEndian
        let data = Data(bytes: &length, count: 4) + body
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }

    func receive() async throws -> SetupMessage {
        let header = try await read(4)
        let length = header.reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length <= Self.maximumMessageSize else { throw ChannelError.invalidMessage }
        let body = try await read(length)
        do {
            return try JSONDecoder().decode(SetupMessage.self, from: body)
        } catch {
            throw ChannelError.invalidMessage
        }
    }

    func close() {
        connection.cancel()
    }

    private func read(_ count: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                if let data, data.count == count {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? ChannelError.closed)
                }
            }
        }
    }
}
