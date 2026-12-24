<p align="center">
  <img src="assets/warren-icon.svg" width="160" alt="Warren logo">
</p>

<h1 align="center">Warren</h1>

<p align="center">A free, open source WireGuard® client for Apple TV, with iPhone and Mac apps that sync your tunnels through iCloud.</p>

<p align="center"><a href="https://apps.apple.com/us/app/warren-wg/id6849371619"><b>Get Warren WG for Apple TV on the App Store</b></a></p>

> **Status:** the Apple TV app is out. The iPhone, iPad and Mac apps are still in Apple's review. Until they're out, you can [build them yourself](#building).

## Why

The official WireGuard app doesn't run on Apple TV, and the third-party clients that do are paid. tvOS 17 opened up VPN apps, so Warren is a free, open alternative.

Warren isn't a VPN service and includes no servers. You bring a WireGuard config from your own server or your VPN provider.

## What it does

- **Connects your Apple TV, iPhone, iPad and Mac** to your WireGuard server, one tunnel at a time. On the Mac, you can also connect from the menu bar.
- **Syncs tunnels through your own iCloud**, so one you add on your iPhone shows up on the TV. You can also keep a tunnel on one device only.
- **Sets up the TV without typing keys on the remote**, with your iPhone or a web page on your local network.
- **Reads configs** from a QR code, a picture of one, a `.conf` file or pasted text, on the iPhone, iPad and Mac.
- **Tells you when the server doesn't answer**, instead of only saying it's connected.
- **Collects nothing.** No ads, accounts or tracking: see the [privacy policy](https://joaodforce.com/warren/privacy).

It needs tvOS 17, iOS 17, iPadOS 17 or macOS 14, or later. It's in English, Brazilian Portuguese and Spanish. For help, see the [support page](https://joaodforce.com/warren) or write to support@joaodforce.com.

## Building

You need Xcode 16 or later, [Go](https://go.dev) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install go xcodegen
xcodegen generate
open Warren.xcodeproj
```

Pick the `Warren-tvOS`, `Warren-iOS` or `Warren-macOS` scheme. The Xcode project is generated from `project.yml`, so make project changes there. Your Apple Developer team is set once, as `DEVELOPMENT_TEAM` near the top of that file.

Warren is one universal app: the tvOS, iOS and macOS apps share the bundle ID `dev.joaodforce.warren`, their tunnel extensions share `dev.joaodforce.warren.tunnel`, and all of them use the App Group `group.dev.joaodforce.warren`.

### Layout

| Folder | What's in it |
| --- | --- |
| `Shared/Model` | Tunnel config parsing and the VPN profile format, used by the apps and the tunnel extensions |
| `Shared/App` | The tunnel store (NETunnelProviderManager) and iCloud sync, used by all the apps, and the messages they exchange during setup |
| `Companion` | Screens shared by the iPhone and Mac apps, and reading tunnels from files and QR code images |
| `TunnelExtension` | The packet tunnel provider, built for each platform |
| `tvOS`, `iOS`, `macOS` | Each platform's interface, Info.plist, entitlements and assets |
| `scripts` | Builds the Go library during the Xcode build |
| `website` | The support and privacy pages, at joaodforce.com/warren |
| `marketing` | Makes the App Store images from screenshots |
| `tools` | Fills in App Store Connect from `docs/APP_STORE.md` |
| `docs` | What to enter in App Store Connect, and why |

Warren uses WireGuardKit from [a fork of wireguard-apple](https://github.com/joaodforce/wireguard-apple/tree/tvos-support) that adds tvOS support. The `WireGuardGoBridge` targets build wireguard-go with Go as part of the build.

### Private keys

A tunnel's config, with its private key, is stored in the device's keychain, where Warren and its tunnel extension can read it. The VPN profile only holds the tunnel's name, server address and ID.

### Adding a tunnel on the TV

**Add Tunnel** offers three ways:

- **Set Up with iPhone** uses Apple's DeviceDiscoveryUI. The TV finds iPhones and iPads on the same network that are signed in to its iCloud account or family, and the two apps talk over a connection the system encrypts. It needs an Apple TV 4K.
- **Set Up via Local Web Page** serves one page from the TV. The server only runs while that screen is open. It stops after a tunnel is added, or after 10 minutes.
- **Set Up Manually** is for typing or pasting a config on the TV.

The web page is plain http, because browsers don't trust a certificate made by a TV. The page itself encrypts the config, private key included, before sending it. The key comes from a random one-time code shown on the TV (60 bits, ChaCha20-Poly1305), and the TV rejects anything that wasn't encrypted with it. The QR code holds the same code after the `#` in the address, a part browsers don't send. Someone who records the traffic would have to guess the code, and each guess takes 20,000 rounds of SHA-256. At about 22 billion SHA-256 hashes a second, roughly one fast graphics card, that's over 10,000 years on average. So this protects you from others listening on the network. It can't protect you from someone who can change the page on its way to your browser, so use a network you trust.

### iCloud sync

Tunnels sync through the CloudKit container `iCloud.dev.joaodforce.warren`, in the user's private database, using CKSyncEngine. Each tunnel is a `Tunnel` record in the `Tunnels` zone, and its config is stored in `encryptedValues`. A tunnel added on the iPhone shows up on the Apple TV, and deleting it removes it everywhere.

Every way of adding a tunnel has a **Sync with iCloud** switch, on by default. With it off, the tunnel stays on that device and is never uploaded. You can change it later in the tunnel's options. Turning it off removes the tunnel from iCloud and your other devices.

Sync has been tested on real devices, including with Apple's production servers through TestFlight. Changes made offline, and conflicting changes on two devices, haven't been tested yet.

### Simulators

VPN tunnels don't run in the Simulator. The Apple TV, iPhone and iPad apps build and open there, but to add and connect tunnels you need real devices, or a Mac, and a build signed with a paid developer account. [TESTING.md](TESTING.md) explains how to run a disposable WireGuard server for that.

### Languages

Warren is in English, Brazilian Portuguese and Latin American Spanish. The apps' text is in `Shared/Resources/Localizable.xcstrings`, permission prompts are in each app's `InfoPlist.xcstrings`, and the TV's web page has its own translations in `tvOS/App/Resources/setup.html`, chosen by the browser's language.

## Credits

Warren is based on the [WireGuard Apple](https://github.com/WireGuard/wireguard-apple) project and [wireguard-go](https://git.zx2c4.com/wireguard-go).

"WireGuard" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. Warren is not sponsored or endorsed by the WireGuard project.

## License

[MIT](LICENSE)
