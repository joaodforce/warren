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

Then, from that folder:

| To | Run |
| --- | --- |
| Start it | `docker compose up -d` |
| See handshakes and traffic | `docker exec warren-testserver wg show` |
| Stop it | `docker compose down` |
| Get new keys | stop it, delete `config/`, start it again |

The device configs are `config/peer_appletv/peer_appletv.conf` and `config/peer_iphone/peer_iphone.conf`, each with a QR code as a PNG beside it. They only route `10.13.13.0/24` through the tunnel, but they do send DNS to the server, so disconnect the device before you stop the server.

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

The first time, the device asks to allow VPN configurations, and someone has to approve that on the device. The other actions are `status`, `disconnect` and `delete`.
