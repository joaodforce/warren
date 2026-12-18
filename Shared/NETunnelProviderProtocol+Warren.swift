// SPDX-License-Identifier: MIT

import NetworkExtension
import WireGuardKit

/// How Warren stores a tunnel inside its VPN profile.
///
/// For now the wg-quick config lives in the provider configuration. A later step
/// moves the private key into the shared keychain, as the WireGuard app does.
extension NETunnelProviderProtocol {
    static let wgQuickConfigKey = "WgQuickConfig"

    convenience init(wgQuickConfig: String, tunnelConfiguration: TunnelConfiguration) {
        self.init()
        providerBundleIdentifier = Bundle.main.warrenTunnelBundleIdentifier
        providerConfiguration = [Self.wgQuickConfigKey: wgQuickConfig]

        let endpoints = tunnelConfiguration.peers.compactMap { $0.endpoint }
        if endpoints.count == 1 {
            serverAddress = endpoints[0].stringRepresentation
        } else if endpoints.isEmpty {
            serverAddress = "Unspecified"
        } else {
            serverAddress = "Multiple endpoints"
        }
    }

    var wgQuickConfig: String? {
        providerConfiguration?[Self.wgQuickConfigKey] as? String
    }

    func asTunnelConfiguration(called name: String? = nil) -> TunnelConfiguration? {
        guard let wgQuickConfig else { return nil }
        return try? TunnelConfiguration(fromWgQuickConfig: wgQuickConfig, called: name)
    }
}

extension Bundle {
    /// The bundle identifier of the packet tunnel extension, from the app's Info.plist.
    var warrenTunnelBundleIdentifier: String {
        object(forInfoDictionaryKey: "WarrenTunnelBundleIdentifier") as? String ?? "dev.joaodforce.warren.tunnel"
    }
}
