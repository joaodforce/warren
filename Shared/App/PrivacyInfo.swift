// SPDX-License-Identifier: MIT

import SwiftUI

/// What Warren says about privacy, on its privacy screens. Keep it in step with the
/// full policy in `website/warren/privacy`.
enum PrivacyInfo {
    static let policyURL = "https://joaodforce.com/warren/privacy"
    /// Remembers that the person has seen the privacy screen, which opens on the first launch.
    static let seenKey = "WarrenPrivacySeen"

    struct Point: Identifiable {
        let id: Int
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    static let points = [
        Point(id: 0, symbol: "hand.raised", title: "Nothing is collected", text: "Warren doesn't collect, sell or share any data. It has no analytics, ads or accounts."),
        Point(id: 1, symbol: "lock", title: "Your configs stay yours", text: "They're saved on this device and, if you choose, in your own private iCloud. We can't see them."),
        Point(id: 2, symbol: "server.rack", title: "Your VPN, your server", text: "Warren only connects to the VPN servers you add. Whoever runs a server decides what it records."),
        Point(id: 3, symbol: "house", title: "Setup stays at home", text: "Setting up an Apple TV from an iPhone or a web page happens on your local network."),
    ]

    /// The test launches described in TESTING.md skip the first-launch screen.
    static var opensOnFirstLaunch: Bool {
        #if DEBUG
        !ProcessInfo.processInfo.environment.keys.contains { $0.hasPrefix("WARREN_TEST_") }
        #else
        true
        #endif
    }
}
