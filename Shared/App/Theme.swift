// SPDX-License-Identifier: MIT

import SwiftUI
#if os(macOS)
import AppKit
private typealias PlatformColor = NSColor
#else
import UIKit
private typealias PlatformColor = UIColor
#endif

/// Warren's colors, from the logo, with lighter versions for light mode.
enum Theme {
    static let skyTop = adaptive(light: 0xCFE3F0, dark: 0x16324A)
    static let skyBottom = adaptive(light: 0xF4F8FB, dark: 0x0B1826)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x1C3A53)
    static let hill = color(0x2F8A78)
    static let glow = color(0xFFB547)
    /// Text on top of `glow`.
    static let onGlow = color(0x2A1600)
    /// Buttons and links: amber is too light to read on a light background.
    static let accent = adaptive(light: 0x9A5200, dark: 0xFFB547)

    static var background: some View {
        LinearGradient(colors: [skyTop, skyBottom], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    private static func color(_ hex: UInt32) -> Color { adaptive(light: hex, dark: hex) }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? NSColor(hex: light) : NSColor(hex: dark) })
        #else
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(hex: light) : UIColor(hex: dark) })
        #endif
    }
}

private extension PlatformColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// What both apps' About screens say.
enum AboutInfo {
    static let name = LocalizedStringKey("A warren is the network of tunnels that rabbits dig under a field: cozy, hidden and all connected. This Warren does the same for your devices.")
    static let purpose = LocalizedStringKey("It connects your Apple TV, iPhone, iPad and Mac to your own WireGuard VPN, such as one at home or at work. The official WireGuard app doesn't run on Apple TV, so we made one that does.")
    static let promise = LocalizedStringKey("Warren is free and open source. It has no ads, no accounts and no tracking. Your configs stay on your devices and in your own iCloud.")
    static let trademark = LocalizedStringKey("“WireGuard” is a registered trademark of Jason A. Donenfeld. Warren is not sponsored or endorsed by the WireGuard project.")
    static let credits = LocalizedStringKey("Built on WireGuard for Apple platforms and wireguard-go, by the WireGuard project.")
    static let licenseURL = "https://github.com/joaodforce/warren/blob/main/LICENSE"
    static let supportEmail = "support@joaodforce.com"
    static let sourceURL = "https://github.com/joaodforce/warren"

    static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
