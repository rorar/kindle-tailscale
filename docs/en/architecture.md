# Architecture

**For whom:** Developers and contributors.
**What you can do after this:** You understand how the parts work together, and you know why the package has this design.

## Sequence when the app opens

```text
Tap on "Tailscale" (documents/kts-app.sh)
  → sh_integration_launcher (jailbreak) runs the scriptlet as root
  → /var/local/kmc/bin/kpm launch kindle-tailscale app 2>/dev/null
  → launch.sh loads lib.sh (and with it the app kit appkit/appkit.sh) and calls do_app,
    which runs app_open of the kit:
      register_waf    copies appkit/web/* and then app/waf/* to
                      /var/local/mesquite/kindle-tailscale/, writes i18n.js from
                      appkit/i18n/*.txt and package/i18n/*.txt (write_i18n_js),
                      and registers io.github.rorar.kindletailscale in /var/local/appreg.db
      stops an old app server, deletes the results of old jobs if no job runs
      writes session.js with port (40000-49999) and token (32 hex digits)
      starts tcpsvd -c 4 -E 127.0.0.1 <port> sh appkit/server.sh
      lipc-set-prop com.lab126.appmgrd stop, then start app://io.github.rorar.kindletailscale
      starts the watcher: launch.sh app-watch <server PID> <port>
      waits up to 15 s until the app is in front, then the scriptlet ends
  → mesquite shows index.html. It loads appkit.css, app.css, session.js, i18n.js,
    appkit.js, qrcode.js, app.js.
    Until the first status: loading screen of the kit (icons/app.png, the name, 3 dots,
    a step every 600 ms); app.js requests /api/status every second.
    No answer for 10 s: "no connection".
    Then app.js requests /api/status every 10 s, every 2.5 s during an action or a login.
    If the status has onboarding other than done, app.js opens the setup assistant.
  → app_watch (kit) reads com.lab126.appmgrd activeApp every 2 s.
    App no longer in front: stop the server, delete session.js (app kit 3.2: no time
    limit while it is in front). The server ended while the app is in front:
    start it again on the same port with the same token (at most 5 times).
    If session.js has a different port, a newer session runs. The watcher then
    stops only its own server and leaves session.js alone.
```

No part runs continuously, except tailscaled itself. The app server runs only while the app is open.

### The app kit

The parts that do not depend on Tailscale come from the app kit of [kindle-devkit](https://github.com/rorar/kindle-devkit), folder `package/appkit/`: the session (`app_open`, `app_watch`), the HTTP server with its checks (`appkit/server.sh`), settings, texts, JSON, the registry entry, autostart and quick actions (`appkit/appkit.sh`), and in the page the touch handling, the buttons, the loading screen, the dialogs, the language and quick action dialogs and the folder picker (`appkit/web/appkit.js`, `appkit.css`). The kit's own documentation is `docs/appkit.md` in kindle-devkit.

The package uses the kit unchanged. `tools/sync-appkit.sh` copies it from a kindle-devkit commit and writes `tools/appkit.sha256`; `tests/run.sh` fails if a vendored file differs. A fix to the kit belongs in kindle-devkit. `lib.sh` sets the kit's names (`AK_APP`, `AK_WAF_ID`, `AK_DEFAULTS`, `AK_QUICK_ACTIONS`, `AK_AUTOSTART_NOTE`) and checks the Tailscale settings in `app_valid_setting`. `app/api.sh` holds the actions of the app (`app_route`), `app.js` only the Tailscale page.

**Loading screen:** `app.js` calls `AK.init` with the name and `icons/app.png`. The kit shows a normal block and hides the page with the class `ak-busy` on `<body>`. Up to 0.7, the app showed a fixed overlay; WebKit 534 did not paint it while the page loaded, and the page showed through. Each good answer calls `AK.online()`; a failed one asks `AK.offline()`, which returns `false` during the first 10 s, so the app tries again and shows no error yet.

**Touch:** `config.xml` turns on no Kindle gestures. With a `kindle:gestures` block and no gesture handler in the page, a real finger tap crashed mesquite on a Paperwhite 4. Without the block, the touch screen sends normal mouse events. WebKit does not scroll the page for them; for a swipe, the touch driver sends one tick of the mouse wheel, and WebKit scrolls only 40 px for it. So the kit scrolls the page itself: between `mousedown` and `mouseup` the page follows the finger, and the wheel tick is not used. Buttons are bound with `AK.bindPress`: a press that moves less than 30 px is a tap and runs the button after `mouseup`; a press that moves further scrolls and runs nothing. No button is ever `disabled`, see [CHANGELOG.md](../../CHANGELOG.md) 0.2.3. `app.js` has no event handlers of its own; a test checks this.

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
  → app.js calls /api/taildrop, app/api.sh starts launch.sh taildrop as a job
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
      exit code 0, taildrop_dir in /mnt/us/documents: read the library again, "Files received."
      exit code 0, another folder: "Files received in <folder>." (no library scan)
      otherwise (timer or error): "No files waiting."
  → while the job runs, the app shows "Cancel" on the button
Tap on "Cancel"
  → app.js calls /api/cancel
  → app/api.sh: only if a job runs and job.name is "taildrop":
      touch taildrop.cancel, kill the PID from taildrop.pid, wait 1 s
  → answer: the state as JSON
```

The status field `tagged` is `true` when tailscaled runs and `self_tagged` succeeds. The app then shows the text `app.taildropTagged` and does not activate **Receive**.

### Taildrop folder

The setting `taildrop_dir` is the folder for received files. New installs use `/mnt/us/taildrop` (from `settings.default`). Installs before 0.8.0 have `taildrop_dir=/mnt/us/documents` in their `settings.txt` and keep it; `install.sh` writes this line if it is missing in an existing `settings.txt`, so a missing line never moves the files of an old install.

- `valid_taildrop_dir` in `lib.sh` (0.9.1) allows paths below `/mnt/us/` whose parts follow the kit's folder-name rules (`ak_valid_name`): spaces and umlauts pass; no control characters, none of `\ : * ? " < > |`, no part that starts or ends with `.` or a space, no `//`, at most 512 bytes (`valid_taildrop_text`); and the path must stay in `/mnt/us` on disk, links resolved (`taildrop_dir_inside`). `get` checks it at every use and falls back to the default. `do_taildrop` quotes the path for `mkdir` and `tailscale file get`.
- The app row **Target folder** shows the path and whether the library shows the files (`taildrop_in_library`: the folder is `/mnt/us/documents` or below it). The dialog has a text field and **Choose a folder …**, the folder picker of the kit (`AK.folderPicker` with `edit: true`, server actions `dirs`, `mkdir` and `rename`): **New folder** and **Rename** in the picker, see the folder picker in kindle-devkit's `docs/appkit.md`. **Choose this folder** and **Cancel** come back to the dialog through the kit's callbacks (`onPick`, `onCancel`). It sends the path hex-encoded (`AK.hex`): `set?k=taildrop_dir&v=<hex>`. The server decodes it with `param_hex`, removes a last `/`, checks it with `valid_taildrop_dir`, refuses a file (`notdir`), stores it and sets `taildrop_note=done`.
- `taildrop_note` (`show`, `done` or `again`): while it is `show` and the folder is `/mnt/us/documents`, the app shows a note once, with **Choose a folder …** (opens the same dialog as **Change**, with `/mnt/us/taildrop` filled in) and a close button (sets `done`, the folder stays). Saving a folder sets `done` too. `again` (action `hints-reset`, button **Show hints again** in the settings, `launch.sh hints-reset`; also sets `expiry_note=show`) shows the note for any folder: the folder and whether the library shows its files; **Choose a folder …** then starts at the folder in use.

## TUN mode

`start_daemon` in `launch.sh` chooses the mode. `mode=auto` and `mode=tun` try TUN first. `tun_ready` and the module checks are in `lib.sh`. The system comes first: a module of the package is loaded only if the Kindle has no TUN of its own.

```text
launch.sh start → do_start → start_daemon
  → kill_daemon: dns_restore, stop each tailscaled
  → mode auto or tun: tun_ready
      a module of this package is loaded (/tmp/kindle-tailscale/tun_loaded) and the
        setting tun_module no longer allows it: rmmod tun (works only while unused)
      1. /proc/misc has "tun":
           not in /proc/modules                        → reason builtin
           loaded by this package since boot           → reason stays (ok, compatible, custom)
           loaded by kindle-tailscale 0.8 (reason ok)  → reason ok
           else                                        → reason system_module
      2. CONFIG_TUN=y in /proc/config.gz               → reason builtin
      3. tun.ko below /lib/modules/<uname -r>/: modprobe tun, else insmod that file
                                                       → reason system_module
      4. load_tun_module (only now a module of the package):
           tun_module=off                              → reason off
           folders: auto = kmod/<name>/ and /var/local/kindle-tailscale/kmod/<name>/
                    custom = /var/local/kindle-tailscale/kmod/custom/ only
                    (none: custom_missing or no_match)
           pass 1, exact: proc_version equals /proc/version
           pass 2, fits:  ko_fits tun.ko = ok (vermagic and CRCs, see below)
           each: SHA-256 of tun.ko equals the file sha256 (else log, reason checksum)
                 insmod tun.ko → reason ok (pass 1), compatible (pass 2), custom (own module)
                 insmod refused → log the kernel's message, reason insmod_failed
           nothing fits                                → reason no_match
      /dev/net/tun missing: mknod /dev/net/tun c 10 200
      /dev/net/tun is a character device, readable and writable → TUN ready
  → TUN ready: firewall_open (ACCEPT for tailscale0 in INPUT and OUTPUT; a kernel
               without iptables, like Kindle 8 with Linux 3.10: no rules, a line in the log),
               start tailscaled without -tun, wait 3 s
      runs:           mode file "tun", start_dns_keeper, end
      does not run:   firewall_close
  → mode tun without TUN: "TUN not available. Using userspace mode."
  → tailscaled -tun userspace-networking, mode file "userspace"
  (mode userspace: reason not_tried)
```

The reason is in `/tmp/kindle-tailscale/tun_reason`; the status field `tun_reason` reports it (`not_tried` if the file is missing). The settings of the app show it in plain words. With `mode` `auto` or `tun` and the reason `no_match`, `checksum` or `insmod_failed`, the app shows a note with **Write device report** (job `report`) and, for `no_match`, **Look for a module** (job `kmod-fetch`, see "Module index" below). With `tun_module=custom` the note points to the settings instead.

### Which module fits: vermagic and CRCs

A module fits a kernel if the kernel accepts it: with `CONFIG_MODVERSIONS` (on every Kindle kernel checked) the kernel compares at `insmod` the vermagic of the module (kernel version and options, for example `4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8`) and, for every symbol the module imports, the CRC in its section `__versions` with the CRC of the kernel. The text of `/proc/version` also holds the build time, so another firmware with the same kernel source (Paperwhite 4: 5.18.1 and 5.18.1.1.1) has another `/proc/version` but the same CRCs.

The Kindle has no list of its CRCs: `/proc/kallsyms` of the 4.1.15 kernel has no `__crc_` symbols (checked in the emulator, `CONFIG_KALLSYMS_ALL=y`), and there is no `/proc/kcore`. The modules of the system in `/lib/modules/<uname -r>/` know them: their `__versions` hold the CRCs of the symbols they import.

- `ko_versions FILE`: "NAME 0xCRC" for every entry of `__versions`, read with `od`, `tail`, `head` and `awk` of busybox (ELF header, section table, section names, the section). Only 32-bit little-endian ARM relocatable files (`ko_is_elf`).
- `ko_vermagic FILE`: the vermagic from `.modinfo`.
- `kernel_modinfo`: once per boot, from the 40 smallest modules of the system: their vermagic (`/tmp/kindle-tailscale/kernel.vermagic`) and the union of their CRCs (`kernel.crcs`; a symbol with two CRCs is left out). A copy for this `/proc/version` stays in `/var/local/kindle-tailscale/kmod/kernel/`, so a restart does not read the modules again (14 s in the emulator, less on the device).
- `ko_fits FILE`: `ok` if the vermagic is the one of the system's modules (without modules: at least the release is `uname -r`) and every import that the system's modules also import has the same CRC, `module_layout` among them (it describes the layout of `struct module`). Else `notelf`, `vermagic` or `crc`.

The check covers part of the imports (PW4: 63 of 110 with the 40 smallest modules). The kernel checks all of them at `insmod` and refuses a module with one wrong CRC without harm. Checked in the emulator with the PW4 module and one changed CRC each: `printk`, `module_layout`, and `register_netdevice` (a symbol no module of the system imports) were refused ("disagrees about version of symbol …"), a changed vermagic ("version magic … should be …") too; nothing crashed. A vermagic that differs only in the release would be accepted by the kernel; `ko_fits` refuses it anyway.

### Module index

`do_kmod_fetch` (`launch.sh kmod-fetch`) runs only after a tap on **Look for a module**:

```text
system_tun is builtin, loaded or module: "This Kindle has TUN itself", nothing downloaded, end
tun_module=off: "Modules are turned off", end
copy /proc/version to /tmp/kindle-tailscale/kmod-fetch/proc_version, SHA-256 of it
base = setting kmod_url, else https://github.com/rorar/kindle-tailscale/releases/download/v<version>
fetch <base>/kmod-index.json                 (file:///… is copied; failure: message with the address)
kmod_index_entries: "format" must be 1 or 2; one line per module
kmod_pick: the entry with this proc_version_sha256 (exact),
           else (format 2) the first entry whose vermagic and imports fit (ko_fits rules)
  none: "No module for this firmware …", end
check asset (tun-<name>.ko, name only A-Z a-z 0-9 . _ + -), sha256 (64 hex), size (≤ 4 MB),
  url (optional, https:// or file:///)
fetch url, else <base>/<asset>
size and SHA-256 differ: delete, "wrong size or checksum", nothing stored
fits entry: ko_fits on the downloaded file must say ok, else nothing stored
store /var/local/kindle-tailscale/kmod/<name>/ tun.ko, proc_version (the copy), sha256
tailscaled runs and mode is not userspace: do_start (tun_ready → load_tun_module finds it)
```

The format of `kmod-index.json` (version 2, written by `tools/kmod/make-index.sh`; version 1 is still read) is in [development.md](development.md), "Module index". The stored module stays across restarts; `load_tun_module` treats it like a module of the package. Its `proc_version` is the one of this Kindle, so the next start takes it in pass 1; after a firmware update pass 2 checks it again.

### Own module (Settings > Advanced)

The settings of the app (gear top right) choose `tun_module`: `auto`, `custom` or `off`. **Choose a tun.ko file …** opens the kit's folder picker; the server action `kofiles?p=<hex>` lists the `.ko` files of the folder (at most 20, no links, no hidden names) with name, size, vermagic and the result of `ko_fits`. The page shows the vermagic of the file and the one of the kernel. Only a file with `ok` offers **Use this module**: `kouse?p=<hex>` checks the path below `/mnt/us` (`ak_resolve`) and the name (`*.ko`), runs `kmod_custom_store`: `ko_fits` again, copy to `/var/local/kindle-tailscale/kmod/custom/` with `sha256`, `proc_version` (of this Kindle), `vermagic` and `source` (the path), compare the SHA-256 with the original, and set `tun_module=custom`. A refused file gets the reason (`notelf`, `vermagic`, `crc`, `failed`) as HTTP 400. If Tailscale runs, the app connects again.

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

`<id>` is the first 8 hex digits of the SHA-256 of `proc_version`. `load_tun_module` does not read the folder name; it compares `proc_version` and `sha256`, then checks vermagic and CRCs.

The package ships `kmod/4.1.15-lab126_a45d9def/` for the Kindle Paperwhite 4 with firmware 5.18.1. On 5.18.1 it loads in pass 1 (`/proc/version` is the same text). On 5.18.1.1.1, `/proc/version` differs only in the build time; the module fits by vermagic and CRCs and loads in pass 2 without a download (reason `compatible`). `tools/kmod/build-tun.sh` writes new folders, see [development.md](development.md).

### DNS keeper

tailscaled cannot set the DNS on the Kindle, because it writes a backup to the read-only `/etc`. `/etc/resolv.conf` is a link to `/var/run/resolv.conf` on tmpfs. With `tun_dns=on`, the package changes this file:

```text
start_daemon, mode tun → start_dns_keeper
  → dns_apply
  → ak_spawn sh launch.sh dns-keeper: setsid in the background, stdin, stdout and
    stderr /dev/null; the keeper writes its PID to /tmp/kindle-tailscale/dns.pid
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

**Why `ak_spawn`:** The library launcher of the jailbreak reads the output of a tile such as **Tailscale Start** to the end. Up to 0.8.0 the keeper was started with `sys setsid sh launch.sh dns-keeper … &`. `sys` is a shell function, so busybox ash forked a shell for it that waited for the keeper; that shell still held a copy of the caller's output (ash keeps the original descriptor when it redirects a function call). The output stayed open as long as the keeper ran, and a tile could wait for minutes. `ak_spawn` (app kit 2.1) forks a subshell that closes the descriptors 3 to 19, sets stdin, stdout and stderr to `/dev/null` and replaces itself with `setsid`, so no shell of the package stays behind and no descriptor of the caller reaches the keeper (busybox 1.28 passes saved descriptors even to `prog >/dev/null 2>&1 &`). The automatic update and `tailscale up` for the login link start the same way. `tests/run.sh` runs `launch.sh start` in TUN mode with busybox ash through a pipe and checks that it ends while the keeper runs; it also checks that no package script starts a shell function in the background.

### Device report

`launch.sh report` (`do_report`) writes `kindle-tailscale/device-report.tar.gz` to the USB storage. The app calls it with **Write device report** in the TUN note (server action `report`). It collects in `/tmp/kindle-tailscale/report/`:

| File | Content |
| --- | --- |
| `proc_version` | `/proc/version` |
| `uname_r`, `uname_m` | `uname -r`, `uname -m` |
| `config.gz` | `/proc/config.gz` |
| `firmware` | first line of `/etc/prettyversion.txt` |
| `version` | first line of `/etc/version.txt`: the build number, which names Amazon's source archive |
| `tun_state` | "tun loaded" or "tun not loaded", and the lines `CONFIG_TUN`, `CONFIG_MODULES`, `CONFIG_MODVERSIONS`, `CONFIG_MODULE_SIG` of the configuration |
| `modules/` | the first 5 `*.ko` files below 200 KB in `/lib/modules/<uname -r>` |

`tools/kmod/build-tun.sh` reads `proc_version`, `uname_r`, `config.gz`, and `modules/`. The report has no serial number and no network data.

### Stale PID file

Two starts at the same time can leave a PID file that names a process that no longer runs. Before 0.6.0, the app then showed "Off" while tailscaled ran.

- `daemon_pid` in `lib.sh` first reads `/tmp/kindle-tailscale/tailscaled.pid`. If this process does not run, it asks `pidof tailscaled`. It takes the first PID and writes it into the PID file.
- `current_mode` reads the mode file. If the file is missing, it reads `"TUN": true` from `tailscale status --json --peers=false` and writes `tun` or `userspace` into the mode file.
- `do_status` and the field `mode` of `/api/status` use `current_mode`.

## Rules of the app server

`tcpsvd` starts `appkit/server.sh` (the server of the app kit) one time for each connection, with a maximum of 4 connections at the same time. The script reads the request from stdin and writes the answer to stdout. It sources `app/api.sh`, which loads `lib.sh` and defines `app_route`. It checks in this sequence:

| Check | On failure |
| --- | --- |
| Method is `GET` | 405 |
| `Host` is exactly `127.0.0.1:<port>` | 403 |
| no header `Origin` | 403 |
| Parameter t is the token of the session | 403 |
| Path starts with `/api/`, the action has only `a-z 0-9 -` | 404 |
| `app_route` in `app/api.sh` knows the action | 404 |

The function `param` returns a parameter value only if all its characters are in `A-Za-z0-9._,-`; otherwise it returns nothing, and the action answers 400. Up to 0.7, it cut the value at the first other character. Paths and addresses come hex-encoded and are read with `param_hex`, which refuses odd lengths, other characters, more than 512 bytes and control characters.

| Action | Parameters | Answer | Effect |
| --- | --- | --- | --- |
| `status` | none | 200 with JSON | State, address, settings, language, KOReader state, login link, running job and its last 4 lines. `mode` is the mode in use (`tun` or `userspace`, empty when tailscaled does not run), `mode_setting` is the setting `mode`. |
| `start`, `restart`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `koreader-proxy-on`, `koreader-proxy-off`, `logout`, `report`, `kmod-fetch` | none | 202, or 409 if a job runs | `launch.sh <action>` as a background job. PID, name, and output in `/tmp/kindle-tailscale/job.*` |
| `cancel` | none | 200 with JSON | Only if the running job is `taildrop`: `touch taildrop.cancel`, kill the PID from `taildrop.pid`. Other jobs continue. |
| `shortlink` | none | 200 with JSON | Makes the short login link: `launch.sh shortlink-serve app` in the background (ak_spawn), waits up to 8 s for `short.state` `ready` or `error` (with `short.reason`: `nowifi`, `nologin`, `firewall`, `port`, `listen`). The link is always `http://<Wi-Fi address>:8765/tslogin` (the next free port up to 8768 if 8765 is taken); the field `short` of the status has `state`, `link`, `id` (the end time of this link, so the page tells two links at the same address apart), `left`, `host`, `reason`. 409 `confirm` while a login waits for the confirmation. See "Short link" in [security.md](security.md). |
| `shortlink-close` | none | 200 with JSON | Ends the short link (listener, firewall rule, the ticket for its one use). |
| `login-confirm` | v: `yes` or `no` | 202, 409, or 400 | Job: the answer to "Is this your Tailscale account?". `yes` removes `/var/local/tailscale/login-confirm` and connects (`launch.sh restart`), `no` signs out. |
| `rollback` | v: version | 202, 409, or 400 if v is not digits and dots | `launch.sh rollback <version>` as a background job |
| `versions` | none | 200 with JSON | `current`, `latest`, `kept`, `remote`, `auto_update`, and the last 5 lines of `update.log`. `remote_versions` runs with a limit of 20 s. |
| `catalogs` | none | 200 with JSON | OPDS addresses from KOReader (`koreader-proxy.lua catalogs`), each checked with `valid_probe_url` |
| `probe` | u: address, hex-encoded | 200 with JSON, 400 for an invalid address | `param_hex`, `valid_probe_url`, `probe`: `curl -x http://<proxy> -m 15`, only the status code |
| `dirs` | p: folder, hex-encoded (default `/mnt/us`) | 200 with JSON, 400 for a path outside `/mnt/us` | `reply_dirs` of the kit: the subfolders for the folder picker, without hidden folders and links, at most 200 |
| `mkdir`, `rename` | p: folder, n: name, both hex-encoded | 200 with JSON; 400, 403, 409 or 500 with a reason | `reply_mkdir` and `reply_rename` of the kit (app kit 2): **New folder** and **Rename** in the folder picker, below `/mnt/us` only |
| `kofiles` | p: folder, hex-encoded | 200 with JSON, 400 for a path outside `/mnt/us` | the `.ko` files of the folder with name, size, vermagic and `fit` (`ok`, `notelf`, `vermagic`, `crc`), and `kernel_vermagic`; see "Own module" above |
| `kouse` | p: file, hex-encoded | 200 with JSON, 400 with the reason | `kmod_custom_store`: check, copy to `/var/local/kindle-tailscale/kmod/custom/`, `tun_module=custom` |
| `done` | none | 200 with JSON | `set_setting onboarding done` |
| `hints-reset` | none | 200 with JSON | `hints_reset`: `taildrop_note=again`, `expiry_note=show` (button **Show hints again**) |
| `quick` | v: `on`, `off`, or a list | 200 with JSON, 400 for an invalid value | `set_setting quick_actions`, `install_scriptlets kts-` with the chosen actions, read the library again |
| `set` | k: `lang`, `ssh`, `auto_update`, `hostname`, `expiry_note`, `mode`, `taildrop_note`, or `tun_module`, v: value | 200 with JSON, 400 for a different name or an invalid value | `set_from_query` of the kit, then `set_setting`. For `hostname`, `valid_setting` permits only `A-Za-z0-9-`, no `-` at the start or end, at most 63 characters. For `mode`: `auto`, `tun`, `userspace`. The app starts the job `restart` after `hostname`, `ssh`, `mode` or `tun_module` if tailscaled ran (`start` leaves a connected Tailscale as it is). |
| `set` with k=`taildrop_dir` | v: folder, hex-encoded | 200 with JSON, 400 `value` or `notdir` | see "Taildrop folder" above |

Answers have `Cache-Control: no-store` and no CORS header. For the reasons, see [security.md](security.md).

## Files of the package

| File | Task |
| --- | --- |
| `manifest.json` | KPM metadata: ID, version, platforms |
| `install.sh` | KPM hook after unpacking. Creates folders, copies the app entry and, depending on `quick_actions`, the quick actions, registers the app page, installs the Tailscale programs. In an existing `settings.txt` without `taildrop_dir`, it writes `/mnt/us/documents`. After an upgrade, starts Tailscale again if it was running before. Always ends with 0. |
| `uninstall.sh` | KPM hook before deletion. Stops Tailscale and the app server. With `upgrade`, it records if Tailscale was running, and everything stays except the package folder. Without `upgrade`, it removes scriptlets, the app page and its registration, the programs in `bin/`, and the autostart job. Always ends with 0. |
| `launch.sh` | All actions: `app`, `app-watch`, `quick-on`, `quick-off`, `quick`, `koreader-proxy-on`, `koreader-proxy-off`, `start`, `restart`, `stop`, `status`, `hints-reset`, `taildrop`, `update`, `rollback`, `logout`, `auto-update`, `autostart-on`, `autostart-off`, `autostart-run`, `dns-keeper`, `report`, `kmod-fetch` |
| `lib.sh` | Sets the names of the app kit and loads `appkit/appkit.sh`. Paths, the Tailscale settings (`app_valid_setting`, `valid_taildrop_dir`), checks, TUN (`tun_ready`, `load_tun_module`, the module checks `ko_*`, `kernel_modinfo`, `kmod_custom_store`), `spawn`, downloads, versions, KOReader functions, the test of an address |
| `appkit/` | The app kit of kindle-devkit, unchanged: `appkit.sh` (settings, texts, JSON, app registration, session, autostart, quick actions), `server.sh` (HTTP checks, jobs), `web/` (`appkit.js`, `appkit.css`, status and action icons, flags), `i18n/` (texts `kit.*`) |
| `tailscale.version` | Pinned Tailscale version with SHA-256 |
| `settings.default` | Template for `settings.txt` |
| `kmod/<name>/` | `tun.ko` for one Kindle kernel build, with `proc_version`, `sha256`, and `SOURCE.txt`. See "TUN mode" above. |
| `kmod/LICENSE-GPL-2.0` | License text of `tun.ko`. `load_tun_module` skips it, because it is not a folder with `tun.ko`. |
| `LICENSE`, `NOTICE.md`, `THIRD_PARTY.md` | Only in the built package, see "Legal files" below |
| `i18n/<code>.txt` | One language file for each language: texts of the scripts and of the app |
| `scriptlets/kts-app.sh` | Library entry **Tailscale** with an icon. Opens the app. |
| `scriptlets/kts-*.sh` | the 7 quick actions, one for each action |
| `app/api.sh` | The actions of the app (`app_route`), see "Rules of the app server" |
| `app/shortlink-http.sh` | One request to the short login link (busybox `tcpsvd` on the Wi-Fi address, started by `launch.sh shortlink-serve`): subnet, only `GET /tslogin` (any case), once, 302 to the login link; every other path 404 |
| `app/koreader-proxy.lua` | Reads and changes the proxy in the KOReader settings. Runs with the luajit of KOReader. |
| `app/waf/` | App page: `index.html`, `app.js`, `app.css`, `config.xml`, `qrcode.js` (Kazuhiko Arase, MIT), and the app icon `icons/app.png`. Flags and the status and pencil icons come from `appkit/web/`. |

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
| Taildrop files | `taildrop_dir`: `/mnt/us/taildrop` (new installs) or `/mnt/us/documents` (installs before 0.8.0) | readable over USB; only files in `documents/` show in the library |
| State | `/var/local/tailscale/` | not readable over USB, stays after restarts |
| Update log and time of the last check | `/var/local/tailscale/update.log`, `update.checked` | stays after restarts, so that the weekly rhythm works |
| App page, `i18n.js`, and `session.js` | `/var/local/mesquite/kindle-tailscale/` | mesquite loads the page from there. Not in the system area. |
| App registration | `/var/local/appreg.db` | Registry of the Kindle application manager. Not in the system area. |
| Logs, PID, mode, app server PID, job files, Taildrop PID and cancel marker, update lock, list of versions, DNS keeper PID (`dns.pid`), Wi-Fi DNS file (`resolv.wifi`) | `/tmp/kindle-tailscale/` | tmpfs, so that `/var/local` does not become full |
| DNS of the Kindle in TUN mode | `/var/run/resolv.conf` | tmpfs. `/etc/resolv.conf` points to it. Changed only with `tun_dns=on`. |
| Device report | `/mnt/us/kindle-tailscale/device-report.tar.gz` | only after `launch.sh report` or **Write device report**. The user copies it over USB. |
| Downloaded TUN modules | `/var/local/kindle-tailscale/kmod/<name>/` | only after **Look for a module**; checked before it is stored. Not readable over USB. |
| Own TUN module | `/var/local/kindle-tailscale/kmod/custom/` | only after **Use this module** in the settings; checked before it is stored |
| CRCs of the kernel | `/var/local/kindle-tailscale/kmod/kernel/` (`crcs`, `vermagic`, `proc_version`); per boot also `/tmp/kindle-tailscale/kernel.*` | read from the modules of the system when a module of the package does not match `/proc/version` exactly |
| Module of this package loaded | `/tmp/kindle-tailscale/tun_loaded` | `package <name>` or `custom`; tmpfs, like the module |
| TUN reason | `/tmp/kindle-tailscale/tun_reason` | tmpfs, written at each start of tailscaled |
| Autostart job | `/etc/upstart/kindle-tailscale.conf` | only after Autostart **On**. Written by `ak_autostart_on` of the kit; the text is byte for byte the job of 0.7 and earlier (`tests/fixtures/kts-autostart.conf`), and a job that exists is not written again. It runs `launch.sh autostart-run` on every `framework_ready`, also after a restart of the user interface; `do_autostart_run` keeps a tailscaled that runs with BackendState Running or Starting (and starts the DNS keeper again in TUN mode if it is gone), and starts it only otherwise. |

## Status icons

The folder `appkit/web/icons/` of the kit has 4 status icons, 56 × 56 pixels, black and white for e-ink. `stateIcon(s)` in `app.js` chooses one name:

| Name | Condition, checked in this sequence | Image |
| --- | --- | --- |
| `ok` | `state` is `Running` | black circle with a white check mark |
| `wait` | a job runs, or `state` is `Starting` or `NoState` | circle with 3 dots |
| `login` | `state` is `NeedsLogin` or `NeedsMachineAuth` | circle with an exclamation mark |
| `off` | all other cases, also without a status | circle with an X |

`AK.iconImg(name)` returns the tag `<img class="sicon" src="icons/state-<name>.svg">`. The main screen shows it next to the state, the setup assistant in step `login`. `AK.setIcon` changes the image only when the name changes, so the e-ink screen does not redraw it at each status.

The pencil `icons/edit.svg` of the kit marks the buttons that open an edit dialog: the device name, the Taildrop folder, and **Change device name** in the setup assistant. The Kindle font has no pencil character (U+270E), so it is an SVG.

**App icon:** `tools/make-icon.py` (from kindle-devkit) draws both app pictures from one symbol, `tools/icons/tailscale.svg` (three connected nodes in a frame; own work, not the Tailscale logo, see [NOTICE.md](../../NOTICE.md)):

```sh
python3 tools/make-icon.py --symbol tools/icons/tailscale.svg --name Tailscale \
    --scriptlet package/scriptlets/kts-app.sh --square package/app/waf/icons/app.png
```

- the library tile in the line `# Icon:` of `scriptlets/kts-app.sh`: 477 × 729 pixels, the symbol and the name "Tailscale" in DejaVu Serif Bold, like the tile of Jobman
- `icons/app.png` for the loading screen: 240 × 240 pixels, the symbol only

Both are grayscale with the 16 levels of the screen. The same symbol and tool versions give byte-identical files; `tests/run.sh` checks this when Pillow, `rsvg-convert` and DejaVu Serif are there.

`register_waf` copies `appkit/web/` first, then `app/waf/`, into the page folder.

## Languages

Each language is one file `package/i18n/<code>.txt`. The code has 2 lowercase letters, for example `de`, or the form `de_AT`.

- Each line has a key, the sign `=`, and the text, for example `app.connect=Connect`. Lines that start with `#` are comments.
- `{1}`, `{2}`, and so on are placeholders.
- `_name` is the name of the language in this language. `_flag` is the name of the flag image in `appkit/web/flags/`, without `.svg`.
- Keys without a prefix are messages of the scripts. Keys with `app.` are texts of the app.

**Which language:** `lang` reads the setting `lang`. With `lang=auto`, `system_lang` reads the line `LANG=` from `/var/local/system/locale`, for example `de_DE`. `resolve_lang` then takes the first file that exists: `de_DE.txt`, `de.txt`, `en.txt`.

**Scripts:** `msg KEY ARG …` prints one message. It reads the text from the language in use, then from `en.txt`, then it uses the key itself. It replaces `{1}`, `{2}` with the arguments.

The kit brings its own texts in `appkit/i18n/<code>.txt` (keys `kit.*`, for example the folder picker). A key that the app lacks comes from there; a key in the app's file wins.

**App:** At each start of the app, `register_waf` writes all language files with `write_i18n_js` into one file `i18n.js`, the kit texts first:

```text
var AK_I18N = {"de":{"kit.cancel":"Abbrechen",…,"_name":"Deutsch",…},"en":{…}};
```

`write_i18n_js` escapes backslashes and quotation marks. `AK.t(key, …)` in the page reads `app.<key>` from the language in `status.lang` (`AK.setLang`), then from `en`, then it uses the key, and fills `{1}`, `{2}`. `status.lang` comes from `lang` on the server. Thus the app and the scripts always use the same language. The language dialog of the kit lists all languages in `AK_I18N`, sorted by `_name`, each with the image `flags/<_flag>.svg`.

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
- The assistant draws itself into the dialog of the kit (`AK.dialog`). It draws again at each new status, so that the login and the jobs update while it is open; the same HTML is not drawn again.
- It opens one time for each page load if `status.onboarding` is not `done`. **Close** in step 1 and **Finish** in step 9 call `done`. The server then sets `onboarding` to `done`.
- The language dialog, the device name dialog, the network mode dialog, and the quick actions dialog return to the assistant when they close. The kit has one dialog at a time, so `subDialog` in `app.js` waits until the other dialog is closed and then draws the assistant again. The Taildrop folder dialog comes back the same way after the folder picker.
- Step `mode` shows the setting (`mode_setting`) and the mode in use (`mode`) with the button **Choose network mode**. It is always complete. The dialog `openModeDialog` is the same as in the main screen: a different choice calls `set?k=mode`, and if tailscaled ran, the job `start`.
- Step `login` shows the status icon, the device name with the button **Change device name** (with the pencil), and the text `app.qrMaking` while the job `start` runs without a login link.
- Step `test` calls `catalogs` one time. For each test, `AK.hex` encodes the address as UTF-8 and calls `probe?u=<hex>`. The server refuses an address with characters outside `valid_probe_url` (400), and the app shows the code 000. A code other than 000 that does not start with 5 counts as success.

## Lifecycle with KPM

| Event | KPM calls | Effect |
| --- | --- | --- |
| Installation | `install.sh` | Folders, app entry, app page, programs |
| Upgrade (`kpm install` with a higher version) | `uninstall.sh upgrade`, delete the package folder, unpack, `install.sh upgrade` | Programs, kept versions, settings, state, and autostart stay. Since 0.10.0 tailscaled keeps running (it runs from its copy in `/var/local`); only the DNS keeper stops and the new package starts its own. `install.sh upgrade` starts tailscaled again only if the programs or the start logic changed (see [App updates](#app-updates)). Up to 0.9.1 `uninstall.sh upgrade` stopped it, so the first upgrade from such a version still restarts it (mark `restart-after-upgrade`). |
| `install.sh` ends with an error | `uninstall.sh` **without** `upgrade`, then delete the package | For this reason, `install.sh` always ends with 0. During a self-update of the app the full `uninstall.sh` acts like `upgrade` (`ak_update_keep_on_uninstall`), and the updater installs the version before again. |
| Uninstallation | `uninstall.sh`, then delete the package folder | Scriptlets, the app page and its registration, programs in `bin/`, and autostart job are removed. Settings, state, `versions/`, and `koreader-backup/` stay. KOReader is not changed. |
| After the uninstallation and after a change of the quick actions | `lipc-set-prop com.lab126.scanner doFullScan 1` | The library reads its content again. This takes 1 to 2 minutes. |

## App updates

The app updates itself through KPM with the app kit (kit 3; see "Updates" in `docs/appkit.md` of kindle-devkit for the check, the library tile, the updater and the rollback). Source: `https://github.com/rorar/kindle-tailscale/releases/latest/download/manifest.v2.json` (`AK_UPDATE_URL` in `lib.sh`, `update_url` for another one). These are separate from the Tailscale programs (`auto_update`, [Versions and updates](#versions-and-updates)).

What is Tailscale in it:

- **tailscaled is not part of the app update.** `start_daemon` writes `/tmp/kindle-tailscale/tsd.stamp`: an MD5 of size and time of `bin/tailscale` and `bin/tailscaled`, of the SHA-256 files of the package's tun modules, and of the text of the start logic (the functions `TSD_START_FUNCS` in `launch.sh` and `lib.sh`: `start_daemon`, `kill_daemon`, `firewall_open`, `firewall_close`, `tun_ready`, `load_tun_module`, `kmod_dirs`, `kmod_insmod`, `kmod_sha_ok`, `ko_fits`, `crcs_fit`, `run_copy`, `up_args`, `netfilter_present`, `system_tun`). `install.sh upgrade` runs `launch.sh upgrade-resume`: the same stamp in the new package means tailscaled keeps running with its PID, and only the DNS keeper starts again (TUN mode); another stamp means `do_start restart` in the same mode. Before 0.10.0 every app update stopped and started Tailscale (about 25 s without the tailnet).
- **Hooks:** `app_update_busy` (an update of the Tailscale programs runs: `update.lock`), `app_update_snapshot` (PID, mode, BackendState, stamp of tailscaled before the update), `app_update_health` (a tailscaled that ran before runs after the update, in the same mode, and is `Running` again if it was, within 45 s; whether it kept its PID is logged).
- **Ticks:** the kit checks when the app opens; Tailscale adds a check after a connect (`do_start`), at the autostart (`autostart-run`) and about every 10 minutes in the DNS keeper.

## Why this web interface needs no root service

qingshan/tailscale also shows a web interface (WAF). A WAF cannot run shell commands. For this reason, qingshan uses a LIPC service that runs continuously and accepts commands as root, from each program on the Kindle. qingshan starts this service with its own job in the system area.

This package solves this differently:

- **Only while the app is open:** The scriptlet that you tap starts the app server. The scriptlet already runs as root. It needs no job in the system area and no continuous service. The watcher stops the app server when you leave the app, after 30 minutes at the latest. The Tailscale connection (tailscaled) keeps running. Only the buttons of the app need the app server.
- **Fixed actions:** The server knows 21 actions. It checks values like the values from `settings.txt`. There is no general command channel.
- **Token and checks:** Random port, random token, only `127.0.0.1`, check of `Host` and `Origin`, no CORS header.

For the remaining limit, see [security.md](security.md): A program that runs on the Kindle can read `session.js` while the app is open.

## Why not tailscale_kual

tailscale_kual needs KUAL. KUAL does not run with modern jailbreaks from firmware 5.19.4. Also, tailscale_kual puts the device key into the USB storage. This package takes over the start logic of tailscale_kual (MIT license) and changes the storage locations.

## Output on the screen

The launcher sends stdout and stderr to fbink. For this reason, the scripts write only with `msg` or `echo`. The scriptlets discard stderr of `kpm`, because KPM writes header lines there. Background processes get `</dev/null >file 2>&1`. If not, fbink does not get an end of file, and the scriptlet does not end.

In the app, the messages of a job go to `/tmp/kindle-tailscale/job.out`. The app shows the last 4 lines of it.
