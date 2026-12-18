// SPDX-License-Identifier: MIT

#if DEBUG
import Foundation
import NetworkExtension
import WireGuardKit

/// Made-up tunnels for App Store screenshots, with `WARREN_TEST_DEMO` set. Debug builds only.
/// They're never saved: the device's own tunnels, keychain and iCloud aren't read or changed.
enum DemoTunnels {
    static var isOn: Bool { ProcessInfo.processInfo.environment["WARREN_TEST_DEMO"] != nil }

    struct State {
        let status: NEVPNStatus
        let config: String
        let since = Date(timeIntervalSinceNow: -(2 * 3600 + 14 * 60))
        let stats = TunnelStats(runtimeConfiguration: "rx_bytes=1310720000\ntx_bytes=88080384\nlast_handshake_time_sec=\(Int(Date().timeIntervalSince1970) - 40)")
    }

    static func make() -> [Tunnel] {
        let language = Bundle.main.preferredLocalizations.first?.prefix(2) ?? "en"
        let names: [String]
        switch language {
        case "pt": names = ["Casa", "Trabalho", "Casa de praia"]
        case "es": names = ["Casa", "Oficina", "Casa de playa"]
        default: names = ["Home", "Office", "Beach House"]
        }
        let hosts = ["home.example.com", "office.example.com", "beach.example.com"]
        return names.indices.compactMap { index in
            let config = """
            [Interface]
            PrivateKey = \(PrivateKey().base64Key)
            Address = 10.8.\(index).2/32
            DNS = 10.8.\(index).1

            [Peer]
            PublicKey = \(PrivateKey().publicKey.base64Key)
            Endpoint = \(hosts[index]):51820
            AllowedIPs = \(index == 0 ? "0.0.0.0/0, ::/0" : "10.8.\(index).0/24")
            PersistentKeepalive = 25
            """
            guard let configuration = try? TunnelConfiguration(fromWgQuickConfig: config, called: names[index]) else { return nil }
            let manager = NETunnelProviderManager()
            manager.localizedDescription = names[index]
            manager.protocolConfiguration = NETunnelProviderProtocol(tunnelConfiguration: configuration, warrenID: UUID(), isSynced: index != 2)
            return Tunnel(manager: manager, demo: State(status: index == 0 ? .connected : .disconnected, config: config))
        }
    }
}
#endif
