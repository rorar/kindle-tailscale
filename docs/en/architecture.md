# Architecture

**For whom:** Developers and contributors.
**What you can do after this:** You understand how the parts work together, and you know why the package has this design.

## Sequence when the app opens

```text
Tap on "Tailscale" (documents/kts-app.sh)
  → sh_integration_launcher (jailbreak) runs the scriptlet as root
  → /var/local/kmc/bin/kpm launch kindle-tailscale app 2>/dev/null
  → launch.sh loads lib.sh and calls do_app:
      register_waf    copies app/waf/* to /var/local/mesquite/kindle-tailscale/
                      and registers io.github.rorar.kindletailscale in /var/local/appreg.db
      stops an old app server, deletes the results of old jobs if no job runs
      writes session.js with port (40000-49999) and token (32 hex digits)
      starts tcpsvd -c 4 -E 127.0.0.1 <port> sh app/server.sh
      lipc-set-prop com.lab126.appmgrd stop, then start app://io.github.rorar.kindletailscale
      starts the watcher: launch.sh app-watch
      waits up to 15 s until the app is in front, then the scriptlet ends
  → mesquite shows index.html. app.js reads session.js and requests /api/status
    every 10 s, every 2.5 s during an action or a login.
  → do_app_watch reads com.lab126.appmgrd activeApp every 2 s.
    App no longer in front or 30 minutes over: stop the server, delete session.js.
```

No part runs continuously, except tailscaled itself. The app server runs only while the app is open.

## Sequence of a quick action

```text
Tap on "Tailscale Start" (documents/kts-start.sh)
  → sh_integration_launcher (jailbreak) runs the scriptlet as root
    stdout and stderr go to fbink, which shows them on the screen
  → /var/local/kmc/bin/kpm launch kindle-tailscale start 2>/dev/null
  → KPM runs launch.sh in the package folder
  → launch.sh loads lib.sh and calls do_start
  → tailscaled continues to run in the background, with output in /tmp/kindle-tailscale
```

A button in the app runs the same function. For this, the app server starts `launch.sh <action>` as a background job.

## Rules of the app server

`tcpsvd` starts `app/server.sh` one time for each connection, with a maximum of 4 connections at the same time. The script reads the request from stdin and writes the answer to stdout. It checks in this sequence:

| Check | On failure |
| --- | --- |
| Method is `GET` | 405 |
| `Host` is exactly `127.0.0.1:<port>` | 403 |
| no header `Origin` | 403 |
| Parameter t is the token of the session | 403 |
| Path starts with `/api/` | 404 |
| Action is on the fixed list | 404 |

| Action | Parameters | Answer | Effect |
| --- | --- | --- | --- |
| `status` | none | 200 with JSON | State, address, settings, login link, running job and its last 4 lines |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off` | none | 202, or 409 if a job runs | `launch.sh <action>` as a background job. PID, name, and output in `/tmp/kindle-tailscale/job.*` |
| `quick` | v: `on` or `off` | 200 with JSON, 400 for an invalid value | `set_setting quick_actions`, `install_scriptlets`, read the library again |
| `set` | k: `lang` or `ssh`, v: value | 200 with JSON, 400 for a different name or an invalid value | `set_setting` |

Answers have `Cache-Control: no-store` and no CORS header. For the reasons, see [security.md](security.md).

## Files of the package

| File | Task |
| --- | --- |
| `manifest.json` | KPM metadata: ID, version, platforms |
| `install.sh` | KPM hook after unpacking. Creates folders, copies the app entry and, depending on `quick_actions`, the quick actions, registers the app page, installs the Tailscale programs. After an upgrade, starts Tailscale again if it was running before. Always ends with 0. |
| `uninstall.sh` | KPM hook before deletion. Stops Tailscale and the app server. With `upgrade`, it records if Tailscale was running, and everything stays except the package folder. Without `upgrade`, it removes scriptlets, the app page and its registration, programs, and the autostart job. Always ends with 0. |
| `launch.sh` | All actions: `app`, `app-watch`, `quick-on`, `quick-off`, `start`, `stop`, `status`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `autostart-run` |
| `lib.sh` | Paths, settings with `set_setting`, checks, downloads, app registration with `register_waf` and `unregister_waf`, helper functions |
| `tailscale.version` | Pinned Tailscale version with SHA-256 |
| `settings.default` | Template for `settings.txt` |
| `scriptlets/kts-app.sh` | Library entry **Tailscale** with an icon. Opens the app. |
| `scriptlets/kts-*.sh` | the 7 quick actions, one for each action |
| `app/server.sh` | App server: answers one HTTP request of the app |
| `app/waf/` | App page: `index.html`, `app.js`, `app.css`, `config.xml`, and `qrcode.js` (Kazuhiko Arase, MIT) |

## Storage on the Kindle

| What | Where | Reason |
| --- | --- | --- |
| Package | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | specified by KPM |
| Programs | `/mnt/us/kindle-tailscale/bin/` | Approximately 70 MB, too large for `/var/local`. They stay during an upgrade. |
| Settings | `/mnt/us/kindle-tailscale/settings.txt` | can be edited over USB |
| State | `/var/local/tailscale/` | not readable over USB, stays after restarts |
| App page and `session.js` | `/var/local/mesquite/kindle-tailscale/` | mesquite loads the page from there. Not in the system area. |
| App registration | `/var/local/appreg.db` | Registry of the Kindle application manager. Not in the system area. |
| Logs, PID, mode, app server PID, job files | `/tmp/kindle-tailscale/` | tmpfs, so that `/var/local` does not become full |
| Autostart job | `/etc/upstart/kindle-tailscale.conf` | only after Autostart **On** |

## Mode selection

- `mode=userspace` (default): `tailscaled -tun userspace-networking` with SOCKS5 and HTTP proxy on the same address.
- `mode=tun`: `modprobe tun`, check or create the device node, set firewall rules for `tailscale0`, start tailscaled without `-tun`. If tailscaled does not run after 3 seconds, the start uses `userspace`.

The proxy runs in both modes. Thus the KOReader setting stays the same on all devices.

## Lifecycle with KPM

| Event | KPM calls | Effect |
| --- | --- | --- |
| Installation | `install.sh` | Folders, app entry, app page, programs |
| Upgrade (`kpm install` with a higher version) | `uninstall.sh upgrade`, delete the package folder, unpack, `install.sh upgrade` | Programs, settings, state, and autostart stay. If Tailscale was running before, `install.sh upgrade` starts it again. |
| `install.sh` ends with an error | `uninstall.sh` **without** `upgrade`, then delete the package | For this reason, `install.sh` always ends with 0. |
| Uninstallation | `uninstall.sh`, then delete the package folder | Scriptlets, the app page and its registration, programs, and autostart job are removed. Settings and state stay. |
| After the uninstallation and after the switch for quick actions | `lipc-set-prop com.lab126.scanner doFullScan 1` | The library reads its content again. This takes 1 to 2 minutes. |

## Why this web interface needs no root service

qingshan/tailscale also shows a web interface (WAF). A WAF cannot run shell commands. For this reason, qingshan uses a LIPC service that runs continuously and accepts commands as root, from each program on the Kindle. qingshan starts this service with its own job in the system area.

This package solves this differently:

- **Only while the app is open:** The scriptlet that you tap starts the app server. The scriptlet already runs as root. It needs no job in the system area and no continuous service. The watcher stops the server when you leave the app, after 30 minutes at the latest.
- **Fixed actions:** The server knows 9 actions. It checks values like the values from `settings.txt`. There is no general command channel.
- **Token and checks:** Random port, random token, only `127.0.0.1`, check of `Host` and `Origin`, no CORS header.

For the remaining limit, see [security.md](security.md): A program that runs on the Kindle can read `session.js` while the app is open.

## Why not tailscale_kual

tailscale_kual needs KUAL. KUAL does not run with modern jailbreaks from firmware 5.19.4. Also, tailscale_kual puts the device key into the USB storage. This package takes over the start logic of tailscale_kual (MIT license) and changes the storage locations.

## Output on the screen

The launcher sends stdout and stderr to fbink. For this reason, the scripts write only with `echo`. The scriptlets discard stderr of `kpm`, because KPM writes header lines there. Background processes get `</dev/null >file 2>&1`. If not, fbink does not get an end of file, and the scriptlet does not end.

In the app, the messages of a job go to `/tmp/kindle-tailscale/job.out`. The app shows the last 4 lines of it.
