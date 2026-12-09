# Architecture

**For whom:** Developers and contributors.
**What you can do after this:** You understand how the parts work together, and you know why the package has this design.

## Sequence when the app opens

```text
Tap on "Tailscale" (documents/kts-app.sh)
  → sh_integration_launcher (jailbreak) runs the scriptlet as root
  → /var/local/kmc/bin/kpm launch kindle-tailscale app 2>/dev/null
  → launch.sh loads lib.sh and calls do_app:
      register_waf    copies app/waf/* to /var/local/mesquite/kindle-tailscale/,
                      writes i18n.js from package/i18n/*.txt (write_i18n_js),
                      and registers io.github.rorar.kindletailscale in /var/local/appreg.db
      stops an old app server, deletes the results of old jobs if no job runs
      writes session.js with port (40000-49999) and token (32 hex digits)
      starts tcpsvd -c 4 -E 127.0.0.1 <port> sh app/server.sh
      lipc-set-prop com.lab126.appmgrd stop, then start app://io.github.rorar.kindletailscale
      starts the watcher: launch.sh app-watch <server PID> <port>
      waits up to 15 s until the app is in front, then the scriptlet ends
  → mesquite shows index.html. It loads session.js, i18n.js, qrcode.js, app.js.
    Until the first status: loading screen (icons/app.png, 3 dots, a step every 600 ms),
    app.js requests /api/status every 2 s. No answer for 10 s: "no connection".
    Then app.js requests /api/status every 10 s, every 2.5 s during an action or a login.
    If the status has onboarding other than done, app.js opens the setup assistant.
  → do_app_watch reads com.lab126.appmgrd activeApp every 2 s.
    App no longer in front or 30 minutes over: stop the server, delete session.js.
    If session.js has a different port, a newer session runs. The watcher then
    stops only its own server and leaves session.js alone.
```

`viewState(hadStatus, hasStatus, since, now)` in `app.js` decides what the page shows: `status` when a status is there, `loading` before the first status for `LOST_AFTER` (10000 ms) after the page loaded, else `lost`. The loading screen is the element `#loading` above the page. A timer changes the class of `#ldots` to `ld1`, `ld2`, `ld3`, so the dots appear one after another. E-ink has no smooth animation, so each step is one class change. `render` hides the loading screen at the end of the first complete status, or when `viewState` returns `lost`. After a first status, a failed request shows the text `app.lost` at once.

No part runs continuously, except tailscaled itself. The app server runs only while the app is open.

`config.xml` turns on no Kindle gestures. With a `kindle:gestures` block and no gesture handler in the page, a real finger tap crashed mesquite on a Paperwhite 4. Without the block, the touch screen sends normal mouse events. The app prevents the default action of `mousedown` and never disables a button, see [CHANGELOG.md](../../CHANGELOG.md) 0.2.3.

WebKit does not scroll the page for these mouse events. For a swipe, the touch driver sends one more event: one tick of the mouse wheel. WebKit scrolls 40 px for one tick, however far the finger moves. So `app.js` scrolls the page itself: between `mousedown` and `mouseup` the page follows the finger, and the wheel tick is not used. A press that moves less than 30 px is a tap and runs the button on `mouseup`. A press that moves further scrolls and runs nothing.

## Sequence of a quick action

```text
Tap on "Tailscale Start" (documents/kts-start.sh)
  → sh_integration_launcher (jailbreak) runs the scriptlet as root
    stdout and stderr go to fbink, which shows them on the screen
  → /var/local/kmc/bin/kpm launch kindle-tailscale start 2>/dev/null
  → KPM runs launch.sh in the package folder
  → launch.sh loads lib.sh and calls do_start
  → tailscaled continues to run in the background, with output in /tmp/kindle-tailscale
  → at "Running": launch.sh auto-update starts in the background
```

A button in the app runs the same function. For this, the app server starts `launch.sh <action>` as a background job.

## Sequence of Taildrop with cancel

```text
Tap on "Receive" in the app
  → app.js calls /api/taildrop, server.sh starts launch.sh taildrop as a job
  → do_taildrop:
      BackendState is not "Running": "Tailscale is not connected", end
      self_tagged (tailscale status --json --peers=false contains "tag:"):
        "Taildrop does not work on a Kindle with an ACL tag.", end
      delete taildrop.cancel
      tailscale file get --wait --conflict=rename <taildrop_dir> in the background,
        its PID in /tmp/kindle-tailscale/taildrop.pid
      a timer kills this PID after 300 s (KTS_TAILDROP_WAIT)
      wait for the PID, then stop the timer and delete taildrop.pid
      taildrop.cancel exists: delete it, "Waiting for files was cancelled."
      exit code 0: read the library again, "Files received."
      otherwise (timer or error): "No files waiting."
  → while the job runs, the app shows "Cancel" on the button
Tap on "Cancel"
  → app.js calls /api/cancel
  → server.sh: only if a job runs and job.name is "taildrop":
      touch taildrop.cancel, kill the PID from taildrop.pid, wait 1 s
  → answer: the state as JSON
```

The status field `tagged` is `true` when tailscaled runs and `self_tagged` succeeds. The app then shows the text `app.taildropTagged` and does not activate **Receive**.

## TUN mode

`start_daemon` in `launch.sh` chooses the mode. `mode=auto` and `mode=tun` try TUN first:

```text
launch.sh start → do_start → start_daemon
  → kill_daemon: dns_restore, stop each tailscaled
  → mode auto or tun: tun_ready
      tun_loaded: /proc/misc has "tun"                  → go on
      otherwise: modprobe tun
      still not loaded: load_bundled_tun
          for each folder kmod/<name>/:
            proc_version equals /proc/version exactly
            SHA-256 of tun.ko equals the file sha256     (else log "tun.ko checksum wrong")
            insmod tun.ko                                (else log "insmod failed")
      /dev/net/tun missing: mknod /dev/net/tun c 10 200
      /dev/net/tun is a character device, readable and writable → TUN ready
  → TUN ready: firewall_open (ACCEPT for tailscale0 in INPUT and OUTPUT),
               start tailscaled without -tun, wait 3 s
      runs:           mode file "tun", start_dns_keeper, end
      does not run:   firewall_close
  → mode tun without TUN: "TUN not available. Using userspace mode."
  → tailscaled -tun userspace-networking, mode file "userspace"
```

Both modes start tailscaled with `--socks5-server` and `--outbound-http-proxy-listen` on `proxy`. Thus the proxy for KOReader also runs in TUN mode. In TUN mode, `up_args` adds `--netfilter-mode=off --accept-dns=false`. The package sets the DNS itself, see "DNS keeper" below.

### The folder kmod

```text
package/kmod/<kernel release>_<id>/
  tun.ko         the module, stripped of debug data (strip --strip-debug)
  proc_version   the exact text of /proc/version of the kernel build
  sha256         SHA-256 of tun.ko, 64 hex digits
  config.gz      kernel configuration the module was built with
  firmware       firmware version, from tools/kmod/sources.tsv (optional)
  SOURCE.txt     source archive and its MD5, configuration, compiler, checks, license
package/kmod/LICENSE-GPL-2.0   full text of the GPL-2.0, for every tun.ko
```

`<id>` is the first 8 hex digits of the SHA-256 of `proc_version`. `load_bundled_tun` does not read the folder name; it compares `proc_version` and `sha256`.

The package ships `kmod/4.1.15-lab126_a45d9def/` for the Kindle Paperwhite 4 with firmware 5.18.1. `load_bundled_tun` compares the complete text of `/proc/version`, not only the kernel release. The text also contains the build number and the build time. `tools/kmod/build-tun.sh` writes new folders, see [development.md](development.md).

### DNS keeper

tailscaled cannot set the DNS on the Kindle, because it writes a backup to the read-only `/etc`. `/etc/resolv.conf` is a link to `/var/run/resolv.conf` on tmpfs. With `tun_dns=on`, the package changes this file:

```text
start_daemon, mode tun → start_dns_keeper
  → dns_apply
  → setsid launch.sh dns-keeper in the background, PID in /tmp/kindle-tailscale/dns.pid
do_start, at "Running" → dns_apply again (now the search domain is known)

dns_apply:
  /var/run/resolv.conf has "nameserver 100.100.100.100":
      search domain unknown or already there → end
  otherwise: copy the file to /tmp/kindle-tailscale/resolv.wifi
  write: nameserver 100.100.100.100
         the nameserver lines of resolv.wifi
         search <MagicDNSSuffix from tailscale status --json>
         options timeout:2

do_dns_keeper: while tailscaled runs and the mode file is "tun":
  sleep 30 s (KTS_DNS_INTERVAL), dns_apply

kill_daemon (Stop and each start) → dns_restore:
  kill the PID from dns.pid
  the file still has 100.100.100.100: write resolv.wifi back
  delete resolv.wifi
```

After a Wi-Fi reconnect, the Kindle writes a new `/var/run/resolv.conf` without `100.100.100.100`. The next `dns_apply` saves this new file as `resolv.wifi` and writes the resolver of Tailscale again.

### Device report

`launch.sh report` (`do_report`) writes `kindle-tailscale/device-report.tar.gz` to the USB storage. No scriptlet and no app action calls it. It collects in `/tmp/kindle-tailscale/report/`:

| File | Content |
| --- | --- |
| `proc_version` | `/proc/version` |
| `uname_r`, `uname_m` | `uname -r`, `uname -m` |
| `config.gz` | `/proc/config.gz` |
| `firmware` | first line of `/etc/prettyversion.txt` |
| `tun_state` | "tun loaded" or "tun not loaded", and the lines `CONFIG_TUN`, `CONFIG_MODULES`, `CONFIG_MODVERSIONS`, `CONFIG_MODULE_SIG` of the configuration |
| `modules/` | the first 5 `*.ko` files below 200 KB in `/lib/modules/<uname -r>` |

`tools/kmod/build-tun.sh` reads `proc_version`, `uname_r`, `config.gz`, and `modules/`. The report has no serial number and no network data.

### Stale PID file

Two starts at the same time can leave a PID file that names a process that no longer runs. Before 0.6.0, the app then showed "Off" while tailscaled ran.

- `daemon_pid` in `lib.sh` first reads `/tmp/kindle-tailscale/tailscaled.pid`. If this process does not run, it asks `pidof tailscaled`. It takes the first PID and writes it into the PID file.
- `current_mode` reads the mode file. If the file is missing, it reads `"TUN": true` from `tailscale status --json --peers=false` and writes `tun` or `userspace` into the mode file.
- `do_status` and the field `mode` of `/api/status` use `current_mode`.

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

The function `param` reads a parameter value only up to the first character that is not in `A-Za-z0-9._,-`.

| Action | Parameters | Answer | Effect |
| --- | --- | --- | --- |
| `status` | none | 200 with JSON | State, address, settings, language, KOReader state, login link, running job and its last 4 lines. `mode` is the mode in use (`tun` or `userspace`, empty when tailscaled does not run), `mode_setting` is the setting `mode`. |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `koreader-proxy-on`, `koreader-proxy-off` | none | 202, or 409 if a job runs | `launch.sh <action>` as a background job. PID, name, and output in `/tmp/kindle-tailscale/job.*` |
| `cancel` | none | 200 with JSON | Only if the running job is `taildrop`: `touch taildrop.cancel`, kill the PID from `taildrop.pid`. Other jobs continue. |
| `rollback` | v: version | 202, 409, or 400 if v is not digits and dots | `launch.sh rollback <version>` as a background job |
| `versions` | none | 200 with JSON | `current`, `latest`, `kept`, `remote`, `auto_update`, and the last 5 lines of `update.log`. `remote_versions` runs with a limit of 20 s. |
| `catalogs` | none | 200 with JSON | OPDS addresses from KOReader (`koreader-proxy.lua catalogs`), each checked with `valid_probe_url` |
| `probe` | u: address, hex-encoded | 200 with JSON, 400 for an invalid address | `hex_decode`, `valid_probe_url`, `probe`: `curl -x http://<proxy> -m 15`, only the status code |
| `done` | none | 200 with JSON | `set_setting onboarding done` |
| `quick` | v: `on`, `off`, or a list | 200 with JSON, 400 for an invalid value | `set_setting quick_actions`, `install_scriptlets`, read the library again |
| `set` | k: `lang`, `ssh`, `auto_update`, `hostname`, `expiry_note`, or `mode`, v: value | 200 with JSON, 400 for a different name or an invalid value | `set_setting`. For `hostname`, `valid_setting` permits only `A-Za-z0-9-`, no `-` at the start or end, at most 63 characters. For `mode`: `auto`, `tun`, `userspace`. The app starts the job `start` after `hostname` or `mode` if tailscaled ran. |

Answers have `Cache-Control: no-store` and no CORS header. For the reasons, see [security.md](security.md).

## Files of the package

| File | Task |
| --- | --- |
| `manifest.json` | KPM metadata: ID, version, platforms |
| `install.sh` | KPM hook after unpacking. Creates folders, copies the app entry and, depending on `quick_actions`, the quick actions, registers the app page, installs the Tailscale programs. After an upgrade, starts Tailscale again if it was running before. Always ends with 0. |
| `uninstall.sh` | KPM hook before deletion. Stops Tailscale and the app server. With `upgrade`, it records if Tailscale was running, and everything stays except the package folder. Without `upgrade`, it removes scriptlets, the app page and its registration, the programs in `bin/`, and the autostart job. Always ends with 0. |
| `launch.sh` | All actions: `app`, `app-watch`, `quick-on`, `quick-off`, `quick`, `koreader-proxy-on`, `koreader-proxy-off`, `start`, `stop`, `status`, `taildrop`, `update`, `rollback`, `logout`, `auto-update`, `autostart-on`, `autostart-off`, `autostart-run`, `dns-keeper`, `report` |
| `lib.sh` | Paths, settings with `set_setting`, languages with `msg`, checks, downloads, versions, KOReader functions, the test of an address, app registration with `register_waf` and `unregister_waf`, quick actions, helper functions |
| `tailscale.version` | Pinned Tailscale version with SHA-256 |
| `settings.default` | Template for `settings.txt` |
| `kmod/<name>/` | `tun.ko` for one Kindle kernel build, with `proc_version`, `sha256`, and `SOURCE.txt`. See "TUN mode" above. |
| `kmod/LICENSE-GPL-2.0` | License text of `tun.ko`. `load_bundled_tun` skips it, because it is not a folder with `tun.ko`. |
| `LICENSE`, `NOTICE.md`, `THIRD_PARTY.md` | Only in the built package, see "Legal files" below |
| `i18n/<code>.txt` | One language file for each language: texts of the scripts and of the app |
| `scriptlets/kts-app.sh` | Library entry **Tailscale** with an icon. Opens the app. |
| `scriptlets/kts-*.sh` | the 7 quick actions, one for each action |
| `app/server.sh` | App server: answers one HTTP request of the app |
| `app/koreader-proxy.lua` | Reads and changes the proxy in the KOReader settings. Runs with the luajit of KOReader. |
| `app/waf/` | App page: `index.html`, `app.js`, `app.css`, `config.xml`, `qrcode.js` (Kazuhiko Arase, MIT), the folder `flags/` with one SVG flag for each language and `none.svg`, and the folder `icons/` with the 4 status icons `state-ok.svg`, `state-off.svg`, `state-wait.svg`, `state-login.svg` and the app icon `app.png` |

## Legal files

| File | Content | In the package |
| --- | --- | --- |
| `LICENSE` | MIT license of kindle-tailscale, and below it the MIT license of tailscale_kual | top folder, added by `tools/build.sh` |
| `NOTICE.md` | Unofficial app, trademarks of Tailscale Inc. and Amazon, in English and German | top folder, added by `tools/build.sh` |
| `THIRD_PARTY.md` | Each third-party part with author, license, and source. For `tun.ko`: the corresponding source (Amazon's archive, configuration, build scripts) and the written offer | top folder, added by `tools/build.sh` |
| `package/kmod/LICENSE-GPL-2.0` | Full text of the GPL-2.0 for `tun.ko`, from gnu.org | `kmod/LICENSE-GPL-2.0` |

The files `LICENSE`, `NOTICE.md`, and `THIRD_PARTY.md` stay in the top folder of the repository, so that GitHub shows them. `tools/build.sh` copies `package/` and these 3 files into `dist/stage/`, packs this folder, and deletes it. It stops if one of the 4 files is missing in the archive. On the Kindle, KPM unpacks them into `/mnt/us/kmc/kpm/packages/kindle-tailscale/`. Thus the GPL text travels with the binary `tun.ko`.

The app shows a short version: the button **Info** at the foot opens `openInfoDialog` in `app.js`. The texts are the keys `app.info*` in the language files. The dialog draws no file of the package.

## Storage on the Kindle

| What | Where | Reason |
| --- | --- | --- |
| Package | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | specified by KPM |
| Programs | `/mnt/us/kindle-tailscale/bin/` | Approximately 70 MB, too large for `/var/local`. They stay during an upgrade. |
| Kept versions | `/mnt/us/kindle-tailscale/versions/<version>/` | for a rollback without download. They stay during an upgrade and after the uninstallation. |
| KOReader backups | `/mnt/us/kindle-tailscale/koreader-backup/` | next to the original KOReader settings, readable over USB. They stay after the uninstallation. |
| Settings | `/mnt/us/kindle-tailscale/settings.txt` | can be edited over USB |
| State | `/var/local/tailscale/` | not readable over USB, stays after restarts |
| Update log and time of the last check | `/var/local/tailscale/update.log`, `update.checked` | stays after restarts, so that the weekly rhythm works |
| App page, `i18n.js`, and `session.js` | `/var/local/mesquite/kindle-tailscale/` | mesquite loads the page from there. Not in the system area. |
| App registration | `/var/local/appreg.db` | Registry of the Kindle application manager. Not in the system area. |
| Logs, PID, mode, app server PID, job files, Taildrop PID and cancel marker, update lock, list of versions, DNS keeper PID (`dns.pid`), Wi-Fi DNS file (`resolv.wifi`) | `/tmp/kindle-tailscale/` | tmpfs, so that `/var/local` does not become full |
| DNS of the Kindle in TUN mode | `/var/run/resolv.conf` | tmpfs. `/etc/resolv.conf` points to it. Changed only with `tun_dns=on`. |
| Device report | `/mnt/us/kindle-tailscale/device-report.tar.gz` | only after `launch.sh report`. The user copies it over USB. |
| Autostart job | `/etc/upstart/kindle-tailscale.conf` | only after Autostart **On** |

## Status icons

The folder `app/waf/icons/` has 4 SVG files, 56 × 56 pixels, black and white for e-ink. `stateIcon(s)` in `app.js` chooses one name:

| Name | Condition, checked in this sequence | Image |
| --- | --- | --- |
| `ok` | `state` is `Running` | black circle with a white check mark |
| `wait` | a job runs, or `state` is `Starting` or `NoState` | circle with 3 dots |
| `login` | `state` is `NeedsLogin` or `NeedsMachineAuth` | circle with an exclamation mark |
| `off` | all other cases, also without a status | circle with an X |

`iconImg(name)` returns the tag `<img class="sicon" src="icons/state-<name>.svg">`. The main screen shows it next to the state, the setup assistant in step `login`. `setIcon` changes the image only when the name changes, so the e-ink screen does not redraw it at each status.

`icons/app.png` is the icon of the loading screen, 240 × 240 pixels, grayscale. It is the same image as the line `# Icon:` in `scriptlets/kts-app.sh`. A test checks that both are equal.

`register_waf` copies the folder with the rest of `app/waf/`.

## Languages

Each language is one file `package/i18n/<code>.txt`. The code has 2 lowercase letters, for example `de`, or the form `de_AT`.

- Each line has a key, the sign `=`, and the text, for example `app.connect=Connect`. Lines that start with `#` are comments.
- `{1}`, `{2}`, and so on are placeholders.
- `_name` is the name of the language in this language. `_flag` is the name of the flag image in `app/waf/flags/`, without `.svg`.
- Keys without a prefix are messages of the scripts. Keys with `app.` are texts of the app.

**Which language:** `lang` reads the setting `lang`. With `lang=auto`, `system_lang` reads the line `LANG=` from `/var/local/system/locale`, for example `de_DE`. `resolve_lang` then takes the first file that exists: `de_DE.txt`, `de.txt`, `en.txt`.

**Scripts:** `msg KEY ARG …` prints one message. It reads the text from the language in use, then from `en.txt`, then it uses the key itself. It replaces `{1}`, `{2}` with the arguments.

**App:** At each start of the app, `register_waf` writes all language files with `write_i18n_js` into one file `i18n.js`:

```text
var KTS_I18N = {"de":{"_name":"Deutsch",…},"en":{"_name":"English",…}};
```

`write_i18n_js` escapes backslashes and quotation marks. The function `t(key)` in `app.js` reads `app.<key>` from the language in `status.lang`, then from `en`, then it uses the key. `status.lang` comes from `lang` on the server. Thus the app and the scripts always use the same language. The language dialog lists all languages in `KTS_I18N`, sorted by `_name`, each with the image `flags/<_flag>.svg`.

`tests/check-i18n.sh` checks the files, see [development.md](development.md).

## Versions and updates

The programs in use are in `bin/`. Older versions are in `versions/<version>/`. `KEEP_VERSIONS=2` of them stay.

```text
launch.sh update [VERSION]     (app "update", Tailscale Update, rollback, auto-update)
  → mkdir /tmp/kindle-tailscale/update.lock, else "An update is already running."
  → without VERSION and with kindle-tailscale/tailscale_<pinned>_arm.tgz:
      install_from_tgz with the SHA-256 from tailscale.version
  → otherwise:
      without VERSION: latest_version (pkgs.tailscale.com/stable/?mode=json, TarballsVersion)
      VERSION = installed version: "up to date", end
      stop tailscaled if it runs
      VERSION in versions/:  restore_version (no download)
      VERSION = pinned:      download_and_install with the SHA-256 from tailscale.version
      other VERSION:         download_and_install with the published .sha256
      install_pair: copy as .new, check "tailscale version",
                    archive_current moves bin/ to versions/<old>/, rename .new
  → health_check:
      "tailscale version" and "tailscaled --version" run
      if tailscaled ran before: start it, BackendState "Running" within 45 s
  → ok:   update.log "A -> B ok", prune_versions, "Installed: B"
  → fail: update.log "A -> B failed, back to A", stop tailscaled, delete B,
          restore_version A, start tailscaled if it ran before,
          "Tailscale B did not work. Back to A."
```

`prune_versions` deletes the version in use from `versions/`, keeps the 2 highest version numbers, deletes the others, and deletes old `.bak` files.

**Rollback:** `launch.sh rollback VERSION` runs `do_update VERSION`. If the newest version from `latest_version_cached` is higher than VERSION, it sets `auto_update=off` and prints "Automatic update is paused, so this version stays."

**Automatic update:** After `do_start` reaches "Running", it starts `launch.sh auto-update` with `setsid` in the background. `do_auto_update` continues only if all these conditions are true:

- `auto_update=weekly`
- the time in `update.checked` is 604800 seconds (7 days) or more ago, or the file does not exist
- `latest_version` answers

Then it writes the current time into `update.checked`. If the newest version is higher than the installed one, it runs `do_update` with it. `do_autostart_run` starts only tailscaled, so the autostart at boot does not check for updates.

**List of versions:** `remote_versions` reads `https://api.github.com/repos/tailscale/tailscale/releases?per_page=12`. It takes the tags `v<digits and dots>`, keeps only stable versions (even minor number), and keeps the first 8. The list is cached for 60 minutes in `/tmp/kindle-tailscale/remote-versions`. The versions dialog shows the kept versions first, then remote versions that are not kept and not installed, at most 5 together. The label of the button "Update to" is the first remote version. The update itself asks pkgs.tailscale.com for the newest version.

## The KOReader script

`app/koreader-proxy.lua` changes the KOReader settings with KOReader's own tools. `ko_lua` runs it like this:

```text
cd /mnt/us/koreader && ./luajit <package>/app/koreader-proxy.lua settings.reader.lua ACTION …
```

The script sets `package.path` to `frontend/?.lua;common/?.lua`. Thus `require("dump")` loads `frontend/dump.lua`, the serializer of KOReader.

| Action | Effect |
| --- | --- |
| `status` | Prints 2 lines, "enabled" and "proxy", with the values of `http_proxy_enabled` and `http_proxy` |
| `set PROXY PREVFILE` | Accepts only `http://127.0.0.1:<port>`. Writes the old values to PREVFILE if PREVFILE does not exist yet. Sets `http_proxy` and `http_proxy_enabled`. |
| `restore PREVFILE` | Puts the values from PREVFILE back. A value that was missing before is removed. Deletes PREVFILE. |
| `catalogs` | Prints the `url` of each entry in `opds_servers`, one per line. No user names, no passwords. |

**Write:** The script writes `return <dump>` into `settings.reader.lua.tmp`. It loads this file again with `dofile` and compares each simple value with the data. Only then does it rename the file over `settings.reader.lua`. If a step fails, it deletes the temporary file and ends with 1.

**PREVFILE:** `proxy.prev` has 2 lines, "enabled" and "proxy", each with the sign `=` and a value. A value is `nil`, `true`, `false`, or `s:` followed by a text.

**Shell side:** `do_koreader_proxy on|off` in `launch.sh` does this in sequence:

1. `koreader_installed`: `/mnt/us/koreader/luajit` is executable and `frontend/dump.lua` exists. If not: "KOReader is not installed."
2. `koreader_running`: `ps w` shows `reader.lua`. If yes: "Close KOReader first."
3. `koreader_backup`: copy with time stamp to `koreader-backup/`, keep 5.
4. `set` or `restore`. After `set`, `koreader_proxy_state` must return `on`.

`koreader_proxy_state` returns one word for the app: `missing`, `on` (the proxy of this package is set and turned on), `other` (a different proxy is turned on), or `off`.

## The setup assistant

The setup assistant is the section "onboarding" in `app.js`. It runs completely in the app page and uses only actions of the app server.

- `OB_STEPS` has 9 steps: `lang`, `check`, `programs`, `login`, `mode`, `koreader`, `test`, `quick`, `autostart`.
- The assistant draws itself into the overlay. It draws again at each new status, so that the login and the jobs update while it is open.
- It opens one time for each page load if `status.onboarding` is not `done`. **Close** in step 1 and **Finish** in step 9 call `done`. The server then sets `onboarding` to `done`.
- The language dialog, the device name dialog, the network mode dialog, and the quick actions dialog return to the assistant when they close.
- Step `mode` shows the setting (`mode_setting`) and the mode in use (`mode`) with the button **Choose network mode**. It is always complete. The dialog `openModeDialog` is the same as in the main screen: a different choice calls `set?k=mode`, and if tailscaled ran, the job `start`.
- Step `login` shows the status icon, the device name with the button **Change device name**, and the text `app.qrMaking` while the job `start` runs without a login link.
- Step `test` calls `catalogs` one time. For each test, the function `hex` encodes the address and calls `probe?u=<hex>`. For a character above code 126, `hex` returns nothing, and the app shows the code 000 without a request. A code other than 000 that does not start with 5 counts as success.

## Lifecycle with KPM

| Event | KPM calls | Effect |
| --- | --- | --- |
| Installation | `install.sh` | Folders, app entry, app page, programs |
| Upgrade (`kpm install` with a higher version) | `uninstall.sh upgrade`, delete the package folder, unpack, `install.sh upgrade` | Programs, kept versions, settings, state, and autostart stay. If Tailscale was running before, `install.sh upgrade` starts it again. |
| `install.sh` ends with an error | `uninstall.sh` **without** `upgrade`, then delete the package | For this reason, `install.sh` always ends with 0. |
| Uninstallation | `uninstall.sh`, then delete the package folder | Scriptlets, the app page and its registration, programs in `bin/`, and autostart job are removed. Settings, state, `versions/`, and `koreader-backup/` stay. KOReader is not changed. |
| After the uninstallation and after a change of the quick actions | `lipc-set-prop com.lab126.scanner doFullScan 1` | The library reads its content again. This takes 1 to 2 minutes. |

## Why this web interface needs no root service

qingshan/tailscale also shows a web interface (WAF). A WAF cannot run shell commands. For this reason, qingshan uses a LIPC service that runs continuously and accepts commands as root, from each program on the Kindle. qingshan starts this service with its own job in the system area.

This package solves this differently:

- **Only while the app is open:** The scriptlet that you tap starts the app server. The scriptlet already runs as root. It needs no job in the system area and no continuous service. The watcher stops the app server when you leave the app, after 30 minutes at the latest. The Tailscale connection (tailscaled) keeps running. Only the buttons of the app need the app server.
- **Fixed actions:** The server knows 17 actions. It checks values like the values from `settings.txt`. There is no general command channel.
- **Token and checks:** Random port, random token, only `127.0.0.1`, check of `Host` and `Origin`, no CORS header.

For the remaining limit, see [security.md](security.md): A program that runs on the Kindle can read `session.js` while the app is open.

## Why not tailscale_kual

tailscale_kual needs KUAL. KUAL does not run with modern jailbreaks from firmware 5.19.4. Also, tailscale_kual puts the device key into the USB storage. This package takes over the start logic of tailscale_kual (MIT license) and changes the storage locations.

## Output on the screen

The launcher sends stdout and stderr to fbink. For this reason, the scripts write only with `msg` or `echo`. The scriptlets discard stderr of `kpm`, because KPM writes header lines there. Background processes get `</dev/null >file 2>&1`. If not, fbink does not get an end of file, and the scriptlet does not end.

In the app, the messages of a job go to `/tmp/kindle-tailscale/job.out`. The app shows the last 4 lines of it.
