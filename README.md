<p align="center">
  <img src="assets/warren-icon.svg" width="160" alt="Warren logo">
</p>

<h1 align="center">Warren</h1>

<p align="center">A free, open source WireGuard® client for Apple TV, with an iPhone companion that syncs your tunnels through iCloud.</p>

> **Status:** early development. Nothing to install yet.

## Why

The official WireGuard app doesn't run on Apple TV, and the third-party clients that do are paid. tvOS 17 opened up VPN apps, so Warren aims to be a free, open alternative.

## Roadmap

1. **Project setup.** Name, logo, repo, bundle IDs, App Group and iCloud container.
2. **A tunnel on Apple TV.** Port WireGuardKit and the packet tunnel extension to tvOS, with a simple TV interface.
3. **iOS companion with iCloud sync.** Connect on the iPhone itself, and save profiles to your CloudKit private database so they show up on the Apple TV automatically.
4. **Import fallbacks, then release.** A page served by the TV on your local network, and a QR code sent from your phone. Then TestFlight and the App Store.

## Credits

Warren is based on the [WireGuard Apple](https://github.com/WireGuard/wireguard-apple) project and [wireguard-go](https://git.zx2c4.com/wireguard-go).

"WireGuard" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. Warren is not sponsored or endorsed by the WireGuard project.

## License

[MIT](LICENSE)
