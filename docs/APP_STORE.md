# App Store Connect

Everything to enter in App Store Connect, and why. Checked against Apple's pages on December 18, 2026.

Nothing here has been submitted. Still to do by hand is under [Before the first upload](#before-the-first-upload).

## App record

| Field | Value |
| --- | --- |
| Platforms | iOS, tvOS, macOS (one universal app) |
| Bundle ID | `dev.joaodforce.warren` |
| SKU | `warren` |
| Primary language | English (U.S.) |
| Other languages | Portuguese (Brazil), Spanish (Mexico) |
| Version and build | 0.1.0 (1) |
| Category | Utilities |
| Price | Free |
| Copyright | 2026 João Eduardo |
| Support URL | https://joaodforce.com/warren |
| Marketing URL | https://joaodforce.com/warren |
| Privacy Policy URL | https://joaodforce.com/warren/privacy |

The pages are in `website/warren`. They pick the visitor's language, and `?lang=en`, `?lang=pt` and `?lang=es` choose one.

They're on Cloudflare Pages, in the project `warren-site`. Publishing is by hand, with a Cloudflare token that can edit Pages in `CLOUDFLARE_API_TOKEN`:

```sh
npx wrangler pages deploy website --project-name warren-site --branch main
```

The rest of joaodforce.com redirects elsewhere. Its redirect rule skips `/warren`, `/warren/…` and `/.well-known/acme-challenge/…`, which Cloudflare uses to check the domain. The `email_off` comments in the pages stop Cloudflare from replacing the support address with a script.

**Name:** try `Warren` first. On December 18, a search of the US and Brazilian stores showed many apps with Warren in a longer name, mostly schools, counties and an investment app, but none called just "Warren". Only creating the record shows whether it's free. If it's taken, use the fallback below.

## Text

Names and subtitles can have 30 characters, promotional text 170, keywords 100. WireGuard is a trademark, so it's only used to describe what Warren connects to, never in the name or keywords (guideline 2.3.7).

### English

- **Name:** Warren
- **Fallback name:** Warren: VPN Tunnels
- **Subtitle:** Client for WireGuard VPNs
- **Keywords:** tunnel,remote,access,home,server,network,private,secure,sync,qr,config,homelab,router,nas,tv
- **Promotional text:** Your own VPN, on your Apple TV. Add a tunnel on your iPhone, iPad or Mac, and it shows up on the TV. Free, open source, with no ads and no tracking.

**Description:**

```text
Warren connects your Apple TV, iPhone, iPad and Mac to your own WireGuard VPN, such as one at home or at work.

A warren is the network of tunnels that rabbits dig under a field: cozy, hidden and all connected. This one does the same for your devices.

MADE FOR THE TV
• Connect with one click of the remote
• Set up with your iPhone, from a web page on your network, or by typing
• No long keys to type with the remote

ADD A TUNNEL YOUR WAY
• Scan a QR code, or pick a photo of one
• Open or drop a .conf file
• Paste a config

ON ALL YOUR DEVICES
• Tunnels sync through your own private iCloud
• Or keep a tunnel on one device only
• On the Mac, connect from the menu bar

CLEAR ABOUT WHAT'S HAPPENING
• Warren tells you when the server doesn't answer, instead of just saying "connected"

PRIVATE AND FREE
• No ads, no accounts, no tracking, no purchases
• Open source, so anyone can check how it works

Warren is not a VPN service and includes no servers. You need a WireGuard config from your own server or your VPN provider.

"WireGuard" is a registered trademark of Jason A. Donenfeld. Warren is not sponsored or endorsed by the WireGuard project.
```

### Português (Brasil)

- **Name:** Warren
- **Fallback name:** Warren: Túneis VPN
- **Subtitle:** Cliente para VPNs WireGuard
- **Keywords:** túnel,acesso,remoto,casa,servidor,rede,privada,segura,sincronizar,qr,homelab,roteador,nas,tv
- **Promotional text:** Sua própria VPN na Apple TV. Adicione um túnel no iPhone, iPad ou Mac e ele aparece na TV. Grátis, de código aberto, sem anúncios nem rastreamento.

**Description:**

```text
O Warren conecta sua Apple TV, iPhone, iPad e Mac à sua própria VPN WireGuard, como a de casa ou a do trabalho.

Em inglês, "warren" é a rede de túneis que os coelhos cavam debaixo da terra: aconchegante, escondida e toda conectada. O Warren faz o mesmo pelos seus aparelhos.

FEITO PARA A TV
• Conecte com um clique no controle
• Configure com o iPhone, por uma página web na sua rede ou digitando
• Nada de digitar chaves enormes com o controle

ADICIONE UM TÚNEL DO SEU JEITO
• Escaneie um QR code ou escolha uma foto dele
• Abra ou solte um arquivo .conf
• Cole uma configuração

EM TODOS OS SEUS APARELHOS
• Os túneis sincronizam pelo seu próprio iCloud privado
• Ou deixe um túnel em um aparelho só
• No Mac, conecte pela barra de menus

CLARO SOBRE O QUE ESTÁ ACONTECENDO
• O Warren avisa quando o servidor não responde, em vez de só dizer "conectado"

PRIVADO E GRATUITO
• Sem anúncios, contas, rastreamento ou compras
• Código aberto, para qualquer pessoa conferir como funciona

O Warren não é um serviço de VPN e não inclui servidores. Você precisa de uma configuração do WireGuard do seu próprio servidor ou do seu provedor de VPN.

"WireGuard" é uma marca registrada de Jason A. Donenfeld. O Warren não é patrocinado nem endossado pelo projeto WireGuard.
```

### Español

- **Name:** Warren
- **Fallback name:** Warren: Túneles VPN
- **Subtitle:** Cliente para VPN WireGuard
- **Keywords:** túnel,acceso,remoto,casa,servidor,red,privada,segura,sincronizar,qr,homelab,router,nas,tv
- **Promotional text:** Tu propia VPN en el Apple TV. Agrega un túnel en tu iPhone, iPad o Mac y aparece en la TV. Gratis, de código abierto, sin anuncios ni rastreo.

**Description:**

```text
Warren conecta tu Apple TV, iPhone, iPad y Mac a tu propia VPN de WireGuard, como la de tu casa o la del trabajo.

En inglés, "warren" es la red de túneles que los conejos cavan bajo tierra: acogedora, escondida y toda conectada. Warren hace lo mismo por tus dispositivos.

HECHO PARA LA TV
• Conéctate con un clic del control remoto
• Configura con tu iPhone, desde una página web en tu red o escribiendo
• Sin escribir claves larguísimas con el control

AGREGA UN TÚNEL A TU MANERA
• Escanea un código QR o elige una foto de uno
• Abre o suelta un archivo .conf
• Pega una configuración

EN TODOS TUS DISPOSITIVOS
• Los túneles se sincronizan por tu propio iCloud privado
• O deja un túnel en un solo dispositivo
• En la Mac, conéctate desde la barra de menús

CLARO SOBRE LO QUE PASA
• Warren te avisa cuando el servidor no responde, en vez de solo decir "conectado"

PRIVADO Y GRATIS
• Sin anuncios, cuentas, rastreo ni compras
• De código abierto, para que cualquiera pueda revisar cómo funciona

Warren no es un servicio de VPN y no incluye servidores. Necesitas una configuración de WireGuard de tu propio servidor o de tu proveedor de VPN.

"WireGuard" es una marca registrada de Jason A. Donenfeld. Warren no está patrocinado ni respaldado por el proyecto WireGuard.
```

## App Privacy

**Data Not Collected**, on every platform. Warren sends nothing to its developer. iCloud sync uses the person's own private database, which the developer can't read.

Each app and extension has a `PrivacyInfo.xcprivacy` with no tracking, no collected data, and these reasons:

| API | Reason | Why |
| --- | --- | --- |
| User defaults (apps) | `CA92.1`, `1C8F.1` | Warren's own settings, and the sync state in its App Group |
| File timestamps (apps and extensions) | `C617.1` | wireguard-go's runtime includes the `stat` calls, for files in Warren's own containers |

Guideline 5.4 also wants a declaration of what's collected on a screen before the VPN is used. That's the **Your Privacy** screen, which opens on the first launch and from About.

## Age rating

Answer **No** or **None** to everything: no objectionable content, no web browser, no user-generated content, chat, ads, gambling or purchases. That should give the lowest rating, 4+.

## Encryption

Warren includes its own encryption (wireguard-go), so **don't** say it only uses Apple's. The answers:

1. **Does the app use encryption?** Yes.
2. **What kind?** Standard algorithms, instead of or in addition to Apple's. WireGuard uses Curve25519, ChaCha20-Poly1305 and BLAKE2s, which are published as IETF RFCs 7748, 8439 and 7693. Nothing is proprietary.
3. **Available in France?** See below.

| Question | Answer |
| --- | --- |
| Documents for Apple | Only a French encryption declaration, and only if Warren is sold in France ([Apple][docs]). |
| France | Leave it out at first, or file the declaration with ANSSI and upload the approval. It can be added later. |
| US yearly self-classification report | Doesn't look needed. Compiled software isn't subject to the US export rules when its source code is public and uses standard cryptography ([15 CFR 734.3(b)(3) note][ear734], [742.15(b)][ear742]). **This depends on the source of the released version being public**, here and in the wireguard-apple fork. If it ever isn't, a report is due by February 1 for the year before ([740.17(e)(3)][ear740]). |
| `ITSAppUsesNonExemptEncryption` | Not set, so App Store Connect asks about each build. Apple says to set it to NO only if no documents are needed. That's true once France is excluded, so set it to NO then to skip the questions. The official WireGuard app sets NO. |

Apple leaves responsibility for these answers with the developer ([overview][export]). This is our reading of the rules, not legal advice.

## Countries

- **Leave out China mainland.** VPN apps need a government license there, and guideline 5.4 asks for license details in any country that requires one.
- **Leave out France** until its declaration is approved.

Other countries restrict VPN apps too. This list hasn't been checked country by country.

## Notes for App Review

```text
Warren is a free, open source client for WireGuard VPN servers that the user already has. It is not a VPN service: we run no servers, and there are no accounts or purchases. It uses NEPacketTunnelProvider and NETunnelProviderManager.

We collect no data. The app says so on its first screen, "Your Privacy", and in About.

HOW TO TEST
1. Use this test config, which connects to a server we set up for review:
   [PASTE A WORKING TEST CONFIG HERE]
2. iPhone, iPad or Mac: tap +, then Paste Config. Paste it, name it and save. Allow VPN configurations, then turn the tunnel on.
3. Apple TV: sign in to the same iCloud account, and the tunnel appears by itself. Or choose Add Tunnel > Set Up via Local Web Page, open the address shown on the TV in a browser on the same network, and paste the config there.

If the server can't be reached, the app shows "No answer from the server". That is expected behavior.

The full source code: https://github.com/joaodforce/warren
```

Reviewers need a server they can reach from the internet. The local test server in `TESTING.md` isn't one. Make a config only for review, and remove it afterwards. Never commit it.

## Screenshots

At least one, up to ten, per size and language ([Apple][shots]).

| Device | Accepted size | Required? |
| --- | --- | --- |
| iPhone, large | 1320 × 2868 (iPhone 16 Pro Max) | Apple's list asks for the medium size, 1206 × 2622 or 1179 × 2556, and scales large ones down |
| iPad 13" | 2064 × 2752 or 2048 × 2732 | Yes, because Warren runs on iPad |
| Apple TV | 3840 × 2160 or 1920 × 1080 | Yes |
| Mac | 2880 × 1800, 2560 × 1600, 1440 × 900 or 1280 × 800 | Yes |

The images to upload have a headline beside the app, and are made from plain screenshots:

```sh
python3 marketing/render.py ~/Projects/Warren-screens/store
```

Debug builds show made-up tunnels for the plain ones when started with `WARREN_TEST_DEMO=1`: see `TESTING.md`. Guideline 2.3.7 says screenshots shouldn't include prices, so the images say "Free and open source", which is the license, and never "$0" or "free app".

## iCloud

Sync works in CloudKit's development environment. TestFlight and App Store builds use production, which is empty until the schema is deployed. **Without this, sync fails for testers.**

The container is `iCloud.dev.joaodforce.warren`. What the schema needs:

| Record type | Field | Type |
| --- | --- | --- |
| `Tunnel` | `name` | String |
| `Tunnel` | `config` | Encrypted String |

- No indexes. Warren uses CKSyncEngine, which follows changes in the zone and never runs a query.
- The `Tunnels` zone isn't part of the schema. Each person's app creates it.
- Once in production, record types and fields can't be deleted or change type. Adding new ones later is fine.

To deploy: [CloudKit Console](https://icloud.developer.apple.com) > the container > Development > Schema. Check that the record type matches the table, with `config` as an encrypted field, then choose Deploy Schema Changes.

## Before the first upload

1. An Apple Developer account enrolled as an organization. Guideline 5.4 allows VPN apps only from those ([Apple][guidelines]).
2. The pages in `website/warren` online at joaodforce.com.
3. The support address receiving mail.
4. The code on the public `main` branch. The links in the app point there, and the encryption answer depends on it.
5. The CloudKit schema in production.
6. A test server for App Review (not needed for internal TestFlight).

[docs]: https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/
[export]: https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/
[ear734]: https://www.ecfr.gov/current/title-15/section-734.3
[ear742]: https://www.ecfr.gov/current/title-15/section-742.15
[ear740]: https://www.ecfr.gov/current/title-15/section-740.17
[shots]: https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
[guidelines]: https://developer.apple.com/app-store/review/guidelines/#vpn-apps
