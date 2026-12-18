// SPDX-License-Identifier: MIT

import NetworkExtension
import WireGuardKit

/// How Warren stores a tunnel inside its VPN profile.
///
/// The profile only holds the tunnel's Warren ID. The wg-quick config, with the
/// private key, is in the keychain under that ID: see `TunnelKeychain`.
extension NETunnelProviderProtocol {
    /// Where early builds kept the config. Only read to move it to the keychain.
    static let legacyConfigKey = "WgQuickConfig"
    /// A stable ID that links the VPN profile to its iCloud record.
    static let warrenIDKey = "WarrenID"
    /// Set on tunnels that the person chose not to sync with iCloud.
    static let localOnlyKey = "WarrenLocalOnly"

    convenience init(tunnelConfiguration: TunnelConfiguration, warrenID: UUID, isSynced: Bool) {
        self.init()
        providerBundleIdentifier = Bundle.main.warrenTunnelBundleIdentifier
        var configuration: [String: Any] = [Self.warrenIDKey: warrenID.uuidString]
        if !isSynced { configuration[Self.localOnlyKey] = true }
        providerConfiguration = configuration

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
        warrenID.flatMap(TunnelKeychain.config(for:)) ?? legacyConfig
    }

    var isSynced: Bool {
        providerConfiguration?[Self.localOnlyKey] as? Bool != true
    }

    var legacyConfig: String? {
        providerConfiguration?[Self.legacyConfigKey] as? String
    }

    var warrenID: UUID? {
        (providerConfiguration?[Self.warrenIDKey] as? String).flatMap(UUID.init(uuidString:))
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

    var warrenAppGroup: String {
        object(forInfoDictionaryKey: "WarrenAppGroup") as? String ?? "group.dev.joaodforce.warren"
    }

    var warrenKeychainGroup: String {
        object(forInfoDictionaryKey: "WarrenKeychainGroup") as? String ?? warrenAppGroup
    }

    var warrenICloudContainer: String {
        object(forInfoDictionaryKey: "WarrenICloudContainer") as? String ?? "iCloud.dev.joaodforce.warren"
    }
}
