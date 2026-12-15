# Headscale test server and README media

[Deutsch](#deutsch)

Tools for an emulated Kindle (`tests/emulator`) that needs a real Tailscale
login without a Tailscale account:

- `headscale.sh`: a throwaway [Headscale](https://github.com/juanfont/headscale)
  (an open source Tailscale control server) in a rootless podman container on
  127.0.0.1, reachable in the guest. Nodes reach the state "Running", get an
  address from 100.64.0.0/10, and two nodes see each other in their netmap.
  Traffic between nodes goes through the DERP server built into Headscale,
  reachable through the tunnel, for every tailscaled started with
  `TS_DEBUG_USE_DERP_HTTP=1` (Headscale v0.29.8 sends the nodes no endpoints
  of each other, so there is no direct path).
- `media.sh`: keeps an emulated Kindle running between commands, taps and
  takes screenshots through QEMU, and makes the README animations and a
  contact sheet for the privacy review.

Uses: screenshots and animations of the connected app, emulator tests with a
real "Running" state (scenario `ts_headscale` in `tests/emulator/run.sh`),
login flow tests, traffic over `tailscale0` after a module download (scenario
`ts_kmod`), and later the support of other control servers.

## Privacy rule

The repository is public. Record only the emulator against this test server:
never a real Kindle, never a real tailnet, never a real account. The names are
invented (user `demo`, device `kindle`, domain `demo.example`). Before a commit,
look at every frame (`media.sh sheet`) and check that no real name, address,
e-mail, serial number or book title is visible.

## Requirements

- The emulator of `tests/emulator` (`tests/emulator/setup.sh`) and its cache
  (`KINDLE_EMU_CACHE`, default `~/.cache/kindle-emu`).
- podman (rootless is enough), curl, ssh, python3, ImageMagick 7 (`magick`).
- Network once, to pull the Headscale image from Docker Hub.

Headscale v0.29.8 is pinned with the digest of its image (in `headscale.sh`).
It accepts Tailscale v1.80 and newer, so the pinned Tailscale of
`package/tailscale.version` works. Update both together and run
`tests/emulator/run.sh ts_headscale`.

## How it works

- **Container:** `headscale.sh up` writes the configuration to
  `$KINDLE_EMU_CACHE/headscale/<name>/` (never into the repository), starts the
  container with port 127.0.0.1:18080 (`HS_PORT`) and creates the user `demo`.
  `headscale.sh down` removes the container and that folder, `down --image`
  the image too.
- **DERP:** the DERP map has one region: the DERP server built into Headscale
  (`/derp` on the same port), as `127.0.0.1:$HS_PORT`, which is Headscale on the
  host and, through the tunnel, in the guest. It has no TLS. Tailscale speaks
  DERP over TLS only, except with `TS_DEBUG_USE_DERP_HTTP=1` in the environment
  of tailscaled: then nodes relay traffic through it (ping, HTTP). Without the
  variable the region is unreachable: nodes reach "Running" and see each other,
  but send no traffic to each other.
- **Into the guest:** the guest network of `tests/emulator/vm.sh` is QEMU user
  mode with `restrict=on`, so the guest reaches nothing on the host. A QEMU
  `guestfwd` would give the guest an address in 10.0.2.0/24 for a host port,
  but the firmware's wifid takes the address off `wlan0` after boot (it finds
  no Wi-Fi network), and then that address is not routable. The guest's SSH
  port, which `vm.sh` forwards, always works: `headscale.sh tunnel SSH_PORT`
  opens a reverse SSH forward, so the guest reaches Headscale at
  `http://127.0.0.1:18080`. That is the login server:
  `extra_up_args=--login-server=http://127.0.0.1:18080` in the guest's
  `settings.txt`.
- **Login links (`HS_URL_STYLE`):** the app shows login links to
  `login.tailscale.com` and to the `--login-server` of `extra_up_args`
  (`valid_login_url` in `lib.sh`). With `lookalike` (default), Headscale hands
  out links of the form `https://login.tailscale.com/register/<id>`. Headscale
  builds its links from `server_url`, and the clients do not use `server_url`
  for anything else, so the app shows the link and QR code as with Tailscale
  (for the README pictures). The link opens nothing: approve the login with
  `headscale.sh approve URL`. With `real`, the links read
  `http://127.0.0.1:18080/register/<id>`: the app shows them too, and a browser
  on the host opens Headscale's register page with them. The scenario
  `ts_shortlink` uses `real`: a browser on the host opens the app's short link
  through the guest's Wi-Fi (a QEMU port forward to `10.0.2.15:8765`) and
  follows it to that page.
- **Wi-Fi in the guest:** the firmware's wifid finds no Internet behind the
  access point `Kindle-QEMU`, drops the connection and takes the address off
  `wlan0` after a minute. For the short link, `ts_shortlink` stops wifid and
  associates `wlan0` by hand (`wpa_cli`, `10.0.2.15/24`).
- **Taps:** `media.sh tap` sends the tap through QEMU (`input-send-event`).
  Never write touch events into `/dev/input` of the guest: out-of-range
  tracking IDs damage the memory of the Kindle's X server.

## Step by step: an animation of connecting

```sh
export KINDLE_EMU_CACHE=~/.cache/kindle-emu      # your emulator cache
H=tools/headscale
$H/media.sh vm-up pw4-5.18.1-jb260               # boot, 2-4 min (-snapshot)
$H/media.sh install                              # the package of this checkout
$H/media.sh set lang en
$H/media.sh set onboarding done                  # "new" to record the assistant
$H/headscale.sh up
$H/headscale.sh tunnel "$($H/media.sh env | sed -n 's/^VM_SSH_PORT=//p')"
$H/media.sh set extra_up_args "--login-server=$($H/headscale.sh login-server)"
$H/media.sh ssh 'cd /tmp; sh /mnt/us/kmc/kpm/packages/kindle-tailscale/launch.sh app'
$H/media.sh frames /tmp/rec 90 &                 # screenshots in the background
$H/media.sh tap 536 460                          # Connect (Paperwhite 4 pixels)
$H/media.sh ssh 'cat /mnt/us/kindle-tailscale/login-url.txt'
$H/headscale.sh approve 'https://login.tailscale.com/register/...'   # that link
# when the app shows Connected:
$H/media.sh tap 536 580                          # Disconnect
touch /tmp/rec/end; wait
$H/media.sh uniq /tmp/rec                        # distinct frames, how long each
$H/media.sh mark /tmp/rec/000.png 536 460 /tmp/rec/tap1.png   # tap mark
cat >/tmp/rec/list.txt <<'EOF'
150 000.png
60 tap1.png
110 021.png
260 086.png
230 120.png
200 196.png
EOF
$H/media.sh gif docs/images/connect/connect.gif /tmp/rec/list.txt
$H/media.sh sheet /tmp/rec/sheet.png docs/images/connect/connect.gif   # look at every frame
$H/media.sh png /tmp/rec/120.png docs/images/connect/connected.png     # a still
$H/media.sh vm-down
$H/headscale.sh down --image
```

Frame times are in hundredths of a second. Hold the important screens for 1.5
to 2.5 s and the steps between them for 0.5 to 1.1 s. The GIF is 600 px wide,
grey, 16 colours and has no metadata (`MEDIA_WIDTH`, `MEDIA_COLORS`). For a run
through the whole page, open the app with `AK_AUTOTEST=scroll-0,scroll-100,...`
(the app kit scrolls by these pixels, one step every 3 s) and record with
`frames`.

For German screens, set `lang de`, sign out (`launch.sh logout`), remove the
node (`headscale.sh nodes`, `headscale.sh delete-node ID`) and record again.

## Deutsch

Werkzeuge für einen emulierten Kindle (`tests/emulator`), der eine echte
Tailscale-Anmeldung ohne Tailscale-Konto braucht:

- `headscale.sh`: ein Wegwerf-[Headscale](https://github.com/juanfont/headscale)
  (ein quelloffener Tailscale-Steuerserver) in einem rootless-podman-Container
  auf 127.0.0.1, im Gast erreichbar. Knoten erreichen den Zustand „Running“,
  bekommen eine Adresse aus 100.64.0.0/10, und zwei Knoten sehen einander in
  ihrer Netzkarte. Verkehr zwischen Knoten läuft über den DERP-Server, der in
  Headscale eingebaut und durch den Tunnel erreichbar ist, für jedes tailscaled,
  das mit `TS_DEBUG_USE_DERP_HTTP=1` startet (Headscale v0.29.8 schickt den
  Knoten keine Endpunkte voneinander, einen direkten Weg gibt es also nicht).
- `media.sh`: hält einen emulierten Kindle zwischen den Befehlen am Laufen,
  tippt und macht Bildschirmfotos über QEMU und baut die Animationen für die
  README und einen Kontaktbogen für die Datenschutzprüfung.

Einsatz: Bildschirmfotos und Animationen der verbundenen App, Emulator-Tests
mit echtem „Running“ (Szenario `ts_headscale` in `tests/emulator/run.sh`),
Tests des Anmeldeablaufs, Verkehr über `tailscale0` nach einem Modul-Download
(Szenario `ts_kmod`) und später die Unterstützung anderer Steuerserver.

**Datenschutzregel:** Das Repository ist öffentlich. Aufgenommen wird nur der
Emulator mit diesem Testserver: nie ein echter Kindle, nie ein echtes Tailnet,
nie ein echtes Konto. Die Namen sind erfunden (Benutzer `demo`, Gerät `kindle`,
Domain `demo.example`). Vor jedem Commit jedes Einzelbild ansehen
(`media.sh sheet`) und prüfen, dass kein echter Name, keine echte Adresse,
E-Mail, Seriennummer oder kein Buchtitel zu sehen ist.

**Voraussetzungen:** der Emulator aus `tests/emulator` mit seinem Cache
(`KINDLE_EMU_CACHE`), podman (rootless genügt), curl, ssh, python3,
ImageMagick 7 (`magick`), einmal Netz für das Headscale-Image. Headscale v0.29.8
ist mit dem Digest seines Images festgelegt und nimmt Tailscale ab v1.80 an.

**Wie es funktioniert:**

- `headscale.sh up` schreibt die Konfiguration nach
  `$KINDLE_EMU_CACHE/headscale/<name>/` (nie ins Repository), startet den
  Container auf 127.0.0.1:18080 (`HS_PORT`) und legt den Benutzer `demo` an.
  `headscale.sh down` entfernt Container und Ordner, `down --image` auch das
  Image.
- Die DERP-Karte hat eine Region: den DERP-Server in Headscale (`/derp` auf
  demselben Port) als `127.0.0.1:$HS_PORT`, also Headscale auf dem Host und,
  durch den Tunnel, im Gast. Er hat kein TLS. Tailscale spricht DERP nur über
  TLS, außer mit `TS_DEBUG_USE_DERP_HTTP=1` in der Umgebung von tailscaled:
  Dann leiten Knoten ihren Verkehr darüber (Ping, HTTP). Ohne die Variable ist
  die Region unerreichbar: Knoten erreichen „Running“ und sehen einander,
  tauschen aber keinen Verkehr aus.
- Der Gast (QEMU user mode mit `restrict=on`) erreicht nichts auf dem Host.
  Ein QEMU-`guestfwd` hilft nicht: wifid nimmt `wlan0` nach dem Start die
  Adresse weg. Deshalb öffnet `headscale.sh tunnel SSH_PORT` über den
  SSH-Port des Gasts eine umgekehrte Weiterleitung. Im Gast ist Headscale dann
  `http://127.0.0.1:18080`, als
  `extra_up_args=--login-server=http://127.0.0.1:18080` in `settings.txt`.
- Die App zeigt Anmeldelinks zu `login.tailscale.com` und zum
  `--login-server` aus `extra_up_args` (`valid_login_url` in `lib.sh`). Mit
  `HS_URL_STYLE=lookalike` (Standard) verteilt Headscale Links der Form
  `https://login.tailscale.com/register/<id>` (für die README-Bilder). Der
  Link öffnet nichts; die Anmeldung bestätigt `headscale.sh approve URL`. Mit
  `real` lauten die Links `http://127.0.0.1:18080/register/<id>`: Die App
  zeigt sie auch, und ein Browser am Host öffnet damit die Registrierseite
  von Headscale. Das Szenario `ts_shortlink` nutzt `real`: Ein Browser am Host
  öffnet den Kurzlink der App über das WLAN des Gasts (QEMU-Weiterleitung auf
  `10.0.2.15:8765`) und landet auf dieser Seite.
- WLAN im Gast: wifid der Firmware findet hinter dem Zugangspunkt
  `Kindle-QEMU` kein Internet, trennt und nimmt `wlan0` nach einer Minute die
  Adresse. Für den Kurzlink stoppt `ts_shortlink` wifid und verbindet `wlan0`
  von Hand (`wpa_cli`, `10.0.2.15/24`).
- Tippen nur mit `media.sh tap` (QEMU `input-send-event`), nie mit
  Touch-Ereignissen in `/dev/input` des Gasts.

**Schritt für Schritt** wie im englischen Teil oben: `media.sh vm-up`,
`media.sh install`, `media.sh set lang de`, `headscale.sh up`, `headscale.sh tunnel`, `extra_up_args`
setzen, App öffnen, `media.sh frames` im Hintergrund, `media.sh tap` auf
Verbinden, `headscale.sh approve` mit dem Link aus `login-url.txt`, Trennen,
`media.sh uniq`, `mark`, `gif`, `sheet` (jedes Bild ansehen), danach
`media.sh vm-down` und `headscale.sh down --image`. Für deutsche Bildschirme
`lang de` setzen, abmelden (`launch.sh logout`), den Knoten löschen
(`headscale.sh delete-node ID`) und erneut aufnehmen.
