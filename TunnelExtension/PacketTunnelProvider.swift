// SPDX-License-Identifier: MIT
// Based on the packet tunnel provider in wireguard-apple,
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import Foundation
import NetworkExtension
import os
import WireGuardKit

enum PacketTunnelProviderError: String, Error {
    case savedProtocolConfigurationIsInvalid
    case dnsResolutionFailure
    case couldNotStartBackend
    case couldNotDetermineFileDescriptor
    case couldNotSetNetworkSettings
}

class PacketTunnelProvider: NEPacketTunnelProvider {
    private let log = Logger(subsystem: "dev.joaodforce.warren.tunnel", category: "tunnel")

    private lazy var adapter: WireGuardAdapter = {
        WireGuardAdapter(with: self) { [log] level, message in
            switch level {
            case .verbose: log.debug("\(message, privacy: .public)")
            case .error: log.error("\(message, privacy: .public)")
            }
        }
    }()

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        log.info("Starting tunnel")

        guard let tunnelProviderProtocol = protocolConfiguration as? NETunnelProviderProtocol,
              let tunnelConfiguration = tunnelProviderProtocol.asTunnelConfiguration() else {
            log.error("The saved tunnel configuration is invalid")
            completionHandler(PacketTunnelProviderError.savedProtocolConfigurationIsInvalid)
            return
        }

        adapter.start(tunnelConfiguration: tunnelConfiguration) { [weak self] adapterError in
            guard let self else { return }
            guard let adapterError else {
                self.log.info("Tunnel interface is \(self.adapter.interfaceName ?? "unknown", privacy: .public)")
                completionHandler(nil)
                return
            }

            switch adapterError {
            case .cannotLocateTunnelFileDescriptor:
                self.log.error("Starting tunnel failed: could not determine file descriptor")
                completionHandler(PacketTunnelProviderError.couldNotDetermineFileDescriptor)

            case .dnsResolution(let dnsErrors):
                let hostnames = dnsErrors.map { $0.address }.joined(separator: ", ")
                self.log.error("DNS resolution failed for: \(hostnames, privacy: .public)")
                completionHandler(PacketTunnelProviderError.dnsResolutionFailure)

            case .setNetworkSettings(let error):
                self.log.error("setTunnelNetworkSettings failed: \(error.localizedDescription, privacy: .public)")
                completionHandler(PacketTunnelProviderError.couldNotSetNetworkSettings)

            case .startWireGuardBackend(let errorCode):
                self.log.error("wgTurnOn failed with \(errorCode)")
                completionHandler(PacketTunnelProviderError.couldNotStartBackend)

            case .invalidState:
                fatalError("WireGuardAdapter was started twice")
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        log.info("Stopping tunnel")
        adapter.stop { [log] error in
            if let error {
                log.error("Failed to stop WireGuard adapter: \(error.localizedDescription, privacy: .public)")
            }
            completionHandler()
        }
    }

    /// The app sends a single zero byte to ask for the runtime configuration
    /// (handshakes and transfer counters), as in the WireGuard app.
    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        guard let completionHandler else { return }
        if messageData == Data([0]) {
            adapter.getRuntimeConfiguration { settings in
                completionHandler(settings?.data(using: .utf8))
            }
        } else {
            completionHandler(nil)
        }
    }
}
