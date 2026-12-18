<p align="center">
  <img src="assets/warren-icon.svg" width="160" alt="Warren logo">
</p>

<h1 align="center">Warren</h1>

<p align="center">A free, open source WireGuard® client for Apple TV, with an iPhone companion that syncs your tunnels through iCloud.</p>

> **Status:** early development. Nothing to install yet.

## Why

The official WireGuard app doesn't run on Apple TV, and the third-party clients that do are paid. tvOS 17 opened up VPN apps, so Warren aims to be a free, open alternative.

## Roadmap

1. ✅ **Project setup.** Name, logo, repo, bundle IDs, App Group and iCloud container.
2. **A tunnel on Apple TV.** Port WireGuardKit and the packet tunnel extension to tvOS, with a simple TV interface.
3. **iOS companion with iCloud sync.** Connect on the iPhone itself, and save profiles to your CloudKit private database so they show up on the Apple TV automatically.
4. **Import fallbacks, then release.** A page served by the TV on your local network, and a QR code sent from your phone. Then TestFlight and the App Store.

## Building

You need Xcode 16 or later, [Go](https://go.dev) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install go xcodegen
xcodegen generate
open Warren.xcodeproj
```

The Xcode project is generated from `project.yml`, so make project changes there. Your Apple Developer team is set once, as `DEVELOPMENT_TEAM` near the top of that file.

Warren uses WireGuardKit from [a fork of wireguard-apple](https://github.com/joaodforce/wireguard-apple/tree/tvos-support) that adds tvOS support. The `WireGuardGoBridgetvOS` target builds wireguard-go with Go as part of the build.

VPN tunnels don't run in the tvOS Simulator. The app builds and opens there, but to add and connect tunnels you need a real Apple TV on tvOS 17 or later, signed with a paid developer account.

## Credits

Warren is based on the [WireGuard Apple](https://github.com/WireGuard/wireguard-apple) project and [wireguard-go](https://git.zx2c4.com/wireguard-go).

"WireGuard" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. Warren is not sponsored or endorsed by the WireGuard project.

## License

[MIT](LICENSE)
