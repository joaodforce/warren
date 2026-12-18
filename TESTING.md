# Testing on real devices

VPN tunnels don't run in the Simulator, so test on a real Apple TV or iPhone with a debug build. A disposable WireGuard server in Docker saves you from needing a real VPN.

## The test server

You need Docker. Keep the server's folder outside this repo: **it holds private keys, so never commit it.**

1. Create `~/Projects/Warren-testserver/docker-compose.yml`:

   ```yaml
   name: warren-testserver
   services:
     wireguard:
       image: lscr.io/linuxserver/wireguard:latest
       container_name: warren-testserver
       cap_add: [NET_ADMIN]
       sysctls:
         - net.ipv4.conf.all.src_valid_mark=1
       environment:
         - SERVERURL=${WARREN_TEST_HOST:?set it to the LAN IP of this Mac}
         - SERVERPORT=51820
         - PEERS=appletv,iphone
         - INTERNAL_SUBNET=10.13.13.0
         - ALLOWEDIPS=10.13.13.0/24
         - LOG_CONFS=false
       volumes:
         - ./config:/config
       ports:
         - "51820:51820/udp"
       restart: "no"
   ```

2. Put the Mac's LAN IP in a `.env` file next to it, for example `WARREN_TEST_HOST=192.168.1.10`. The devices must be on the same network. If the IP changes later, update the file and start the server again.

3. On Docker Desktop, add this to the end of the `PostUp` line in `config/templates/server.conf` and `config/wg_confs/wg0.conf` after the first start, then run `docker restart warren-testserver`:

   ```
   ; tc qdisc replace dev %i clsact; tc filter replace dev %i egress protocol ip prio 1 handle 1 matchall action csum ip4h and tcp and udp and icmp
   ```

   Docker Desktop forwards internet replies with unfinished checksums. Linux clients accept them inside a tunnel, but Apple devices drop them, so full-traffic tunnels connect and then nothing loads.

Then, from that folder:

| To | Run |
| --- | --- |
| Start it | `docker compose up -d` |
| See handshakes and traffic | `docker exec warren-testserver wg show` |
| Stop it | `docker compose down` |
| Get new keys | stop it, delete `config/`, start it again |

The device configs are `config/peer_appletv/peer_appletv.conf` and `config/peer_iphone/peer_iphone.conf`, each with a QR code as a PNG beside it. They only route `10.13.13.0/24` through the tunnel, but they do send DNS to the server, so disconnect the device before you stop the server.

### A full-traffic tunnel

To send all of a device's traffic through the server, copy a peer's config and change its last line to `AllowedIPs = 0.0.0.0/0, ::/0`. Use a separate peer for it (add a name to `PEERS`). The server only forwards IPv4.

Don't connect two devices with the same config at once: they share a key, so replies go to whichever one spoke last.

## Driving a device from the Mac

Debug builds read a few environment variables at launch, so you don't have to type a config with the TV remote. `Shared/App/DebugTestHook.swift` lists them. Release builds don't include this.

Start a small web server inside the tunnel:

```sh
docker exec -d warren-testserver sh -c 'while true; do printf "HTTP/1.0 200 OK\r\n\r\nhello" | nc -l -p 8080 -s 10.13.13.1 -w 3; done'
```

Then add the config, connect and fetch from it. `xcrun devicectl list devices` shows the device IDs:

```sh
export DEVICECTL_CHILD_WARREN_TEST_CONFIG=$(base64 < ~/Projects/Warren-testserver/config/peer_appletv/peer_appletv.conf | tr -d '\n')
export DEVICECTL_CHILD_WARREN_TEST_ACTION=connect
export DEVICECTL_CHILD_WARREN_TEST_HTTP=10.13.13.1:8080
xcrun devicectl device process launch --device <device-id> --terminate-existing --console dev.joaodforce.warren
```

The first time, the device asks to allow VPN configurations, and someone has to approve that on the device. The other actions are `status`, `disconnect`, `delete`, `sync`, `unsync`, `rename` (with `WARREN_TEST_NEW_NAME`) and `watch` (connects, then prints the status each second, for a server that doesn't answer). `WARREN_TEST_LOCAL=1` keeps an added tunnel off iCloud.

To open one of the TV's setup screens at launch, set `DEVICECTL_CHILD_WARREN_TEST_SCREEN` to `menu`, `web`, `iPhone` or `manual`. With `web`, the console also prints the page's address and code. On both devices `about`, `detail` and `privacy` work too, and on the iPhone `add` and `welcome`. `WARREN_TEST_STYLE=light` shows the iPhone or Mac app in light mode. `WARREN_TEST_SETUP=1` opens the iPhone's Apple TV setup sheet above the current screen for 10 seconds, without a TV. `WARREN_TEST_IMPORT` adds a .conf file or QR code image the way a drop does: a name in the app's Documents folder on the iPhone, or a path the app can read on the Mac. To check a translation, add `-- dev.joaodforce.warren -AppleLanguages "(pt-BR)"` in place of the bundle ID. Finding an iPhone from the TV doesn't work in the Simulator.

`WARREN_TEST_DEMO=1` shows made-up tunnels, for screenshots. Nothing is saved, and the device's own tunnels aren't touched. With it, `WARREN_TEST_SCREEN=list` shows the TV's tunnel list. Any `WARREN_TEST_` variable also skips the privacy screen that opens on the first launch.

`DEVICECTL_CHILD_WARREN_TEST_PEER=<host>:<port>` makes the TV connect to a program on the Mac over plain TCP, as if it were an iPhone picked in **Set Up with iPhone**. `Shared/App/Setup/SetupChannel.swift` describes the messages.

`--terminate-existing` also ends the tunnel's own process if Warren was running, so a connected tunnel drops. Closing the app normally doesn't do that.

## On the Mac

Build and open the `Warren-macOS` scheme. The same environment variables work without the `DEVICECTL_CHILD_` prefix when you start `Warren.app/Contents/MacOS/Warren` from a terminal. macOS asks to allow the VPN configuration the first time.
