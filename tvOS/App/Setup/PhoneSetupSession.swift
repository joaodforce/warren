// SPDX-License-Identifier: MIT

import Foundation
import Network
import os

/// The TV's side of setting up a tunnel with an iPhone.
///
/// This belongs to the app's main screen, not to the setup screen: the system's device
/// picker and alerts can make that screen disappear, and the connection has to outlive that.
@MainActor
final class PhoneSetupSession: ObservableObject {
    enum Step: Equatable {
        case choose
        case connecting
        case waiting
        case added(UUID)
        case failed(String)
    }

    @Published private(set) var step: Step = .choose

    /// Saves a tunnel from the iPhone and returns its ID. Throws an error to show on the iPhone.
    var save: ((_ id: UUID?, _ name: String, _ config: String, _ syncs: Bool) async throws -> UUID)?

    private let log = Logger(subsystem: "dev.joaodforce.warren", category: "phone-setup")
    private var channel: SetupChannel?
    private var pings: Task<Void, Never>?

    func connect(to endpoint: NWEndpoint, using parameters: NWParameters = .applicationService, deviceName: String) {
        reset()
        let channel = SetupChannel(NWConnection(to: endpoint, using: parameters))
        self.channel = channel
        step = .connecting
        note("connecting")
        Task { await run(channel, deviceName: deviceName) }
    }

    /// Ends the connection, if any, and goes back to choosing an iPhone.
    func reset() {
        if channel != nil { note("closed by the TV") }
        endConnection()
        step = .choose
    }

    private func endConnection() {
        pings?.cancel()
        pings = nil
        channel?.close()
        channel = nil
    }

    private func run(_ channel: SetupChannel, deviceName: String) async {
        do {
            try await channel.open()
            try await channel.send(.hello(deviceName: deviceName))
            guard self.channel === channel else { return }
            step = .waiting
            note("connected")
            pings = Task { [weak channel] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled, let channel, (try? await channel.send(.ping)) != nil else { return }
                }
            }
            while true {
                guard case .tunnel(let id, let name, let config, let syncs) = try await channel.receive() else {
                    throw SetupChannel.ChannelError.invalidMessage
                }
                note("received a tunnel")
                guard let save else { throw SetupChannel.ChannelError.closed }
                do {
                    let savedID = try await save(id, name, config, syncs ?? true)
                    note("saved the tunnel")
                    try? await channel.send(.result(ok: true, message: String(localized: "\(name) is on your Apple TV.")))
                    guard self.channel === channel else { return }
                    step = .added(savedID)
                    break
                } catch {
                    // For example a duplicate name: the iPhone shows why, and can try again.
                    note("couldn't save the tunnel: \(error.localizedDescription)")
                    try await channel.send(.result(ok: false, message: error.localizedDescription))
                }
            }
            // The iPhone closes the connection when it's done with the answer.
            try? await Task.sleep(for: .seconds(5))
            if self.channel === channel { endConnection() }
        } catch {
            guard self.channel === channel else { return } // Closed on purpose.
            note("lost: \(error)")
            endConnection()
            if case SetupChannel.ChannelError.invalidMessage = error {
                step = .failed(error.localizedDescription)
            } else {
                step = .failed(String(localized: "Lost the connection to your iPhone. Choose it again to continue. What you entered on it is kept."))
            }
        }
    }

    private func note(_ event: String) {
        log.notice("iPhone setup: \(event, privacy: .public)")
        #if DEBUG
        print("[WarrenTest] phone setup: \(event)")
        fflush(stdout)
        #endif
    }
}
