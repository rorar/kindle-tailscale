# Security

**For whom:** You want to know which data is where and what the package does with root permissions.
**What you can do after this:** You can estimate the risks and you know the limits of the package.

## Where which data is

Each person who connects the Kindle to a computer can read the USB storage (`/mnt/us`). For this reason, no keys are there.

| File | Location | Readable over USB | Content |
| --- | --- | --- | --- |
| Package scripts | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | yes | Shell scripts, language files, the app page, and the kernel modules in `kmod/`, no secrets |
| Tailscale programs | `/mnt/us/kindle-tailscale/bin/` | yes | official programs from Tailscale |
| Kept versions | `/mnt/us/kindle-tailscale/versions/` | yes | up to 2 older versions of the official programs |
| `settings.txt` | `/mnt/us/kindle-tailscale/` | yes | Settings, no secrets |
| `auth.key` (only for a short time) | `/mnt/us/kindle-tailscale/` | yes | The key stays there only until the next connect. |
| `login-url.txt` (only for a short time) | `/mnt/us/kindle-tailscale/` | yes | One-time login link. Deleted after the login and at disconnect. |
| Short link (only while it runs) | `/tmp/kindle-tailscale/shortlink/` (code with permissions 600) | no | Code, Wi-Fi address, port, the login link it leads to. Gone at restart. |
| `login-confirm` (only after a login with the short link) | `/var/local/tailscale/` | no | That a login waits for your confirmation, and its account and tailnet. Deleted at **Yes, connect** and at sign-out. |
| KOReader backups | `/mnt/us/kindle-tailscale/koreader-backup/` | yes | Up to 5 copies of the KOReader settings with time stamp, and `proxy.prev` with the 2 old proxy values. The copies contain all KOReader settings, also the user names and passwords of OPDS catalogs. |
| Device key (`tailscaled.state`) | `/var/local/tailscale/` (permissions 700, root) | no | Identity of the Kindle in the tailnet |
| Update log and time of the last check | `/var/local/tailscale/update.log`, `update.checked` | no | Version numbers and times, no secrets |
| App page | `/var/local/mesquite/kindle-tailscale/` | no | Copy of the HTML, JavaScript, CSS, and texts of the app, no secrets |
| `session.js` (only while the app is open) | `/var/local/mesquite/kindle-tailscale/` (permissions 644) | no | Port and token of the app server |
| App registration | `/var/local/appreg.db` | no | One entry for `io.github.rorar.kindletailscale` with the start command of the app page |
| Logs, messages of the app actions, list of versions, copy of the Wi-Fi DNS file (`resolv.wifi`) | `/tmp/kindle-tailscale/` | no | deleted at restart |
| Device report (only after you make it) | `/mnt/us/kindle-tailscale/device-report.tar.gz` | yes | Kernel version, kernel configuration, firmware version, TUN state, up to 5 kernel modules of the Kindle. No serial number. See [compatibility.md](compatibility.md). |
| Autostart job (only if turned on) | `/etc/upstart/kindle-tailscale.conf` | no | 15-line start script |

The USB storage uses FAT. FAT does not overwrite deleted files immediately. For this reason, a person can recover a deleted auth key for some time. Use only one-off keys. The method with the QR code does not save a key at all.

**KOReader backups:** KOReader keeps its settings in `/mnt/us/koreader/settings.reader.lua`, also in the USB storage. The backups have the same content and the same protection as this original file. Each person with USB access can read both. Delete old backups if you do not need them. The uninstallation does not delete them.

The app makes the QR code itself on the Kindle, with `qrcode.js` by Kazuhiko Arase (MIT license). The login link goes to no third-party service.

## Short link

The short link (see "Login without a camera" in [user-guide.md](user-guide.md)) is the only part of the package that listens on the Wi-Fi. It exists only after you tap **Create link**.

- **Where:** busybox `tcpsvd` on the Wi-Fi address of the Kindle (not `0.0.0.0`), port 8765 (or the next free one up to 8768), and one firewall rule `INPUT -i wlan0 -p tcp -s <subnet> -d <address> --dport <port> -j ACCEPT`. Each request also checks that the caller is in the subnet. A Kindle without netfilter (Kindle 8) has no firewall at all; there only this check limits the callers.
- **What it answers:** the link is the fixed address `http://<Wi-Fi address>:8765/tslogin`, without a random code. `GET /tslogin` (in any case) answers once with `302 Found` to the login link, and only if that link still is the current login link and points to `login.tailscale.com` or to the `--login-server` of `extra_up_args`. Every other path gets `404 Not Found` and changes nothing; there is no counter of wrong paths. The path is only compared with `tslogin`; it never reaches a shell command.
- **Who can use it:** anyone in the same Wi-Fi subnet who opens `/tslogin` while the link is valid. The address is no secret. Two things protect the login instead: the person who logs in signs in to a Tailscale account, and the Kindle shows that account and connects only after **Yes, connect**. So someone who opens `/tslogin` first can only log the Kindle into their own account. The Kindle then holds the connection (see below) and shows that account, and you tap **No, sign out**. Your link is used up then: make a new one with **New short link**.
- **End:** first use, 5 minutes, login done, Wi-Fi changed, app closed, **End link**, **Disconnect** (**Hide** does not end it), sign-out. A controller that was killed is cleaned up by the next status of the app, by the next request to the link, or at **Disconnect**. The rule is only in memory and the state in `/tmp`: a restart leaves nothing.
- **What it cannot protect:** The link and the answer are plain `http`. Whoever can read the traffic of the Wi-Fi (an open Wi-Fi, or a WPA2 network whose password they know) sees the login link and can log in with it first. Then the Kindle would be logged in to their account. For this reason a login through the short link is held: when the link is used, tailscaled gets `--shields-up` (no incoming connections); when the login is done, the app notes account and tailnet and disconnects within about 2 seconds (`tailscale down`, the login stays); the tailnet DNS is not used; **Connect**, the autostart and the quick action do not connect. Only **Yes, connect** after you saw the account connects; **No, sign out** signs out. Whoever can change the traffic (for example ARP spoofing) can also send your browser to the login link of another device; you would then approve that device in your tailnet. The Kindle then does not connect: if it still shows "The link was opened" after your login, remove the new device in the admin console of Tailscale. Use the short link only in a Wi-Fi you trust. The QR code and the typed address (`https`) do not have these limits.

## What the package does as root

On a jailbroken Kindle, scriptlets run as root. The package uses these permissions for:

- start and stop of tailscaled
- read and write in `/var/local/tailscale` and `/tmp/kindle-tailscale`
- for TUN mode (`mode=auto` or `mode=tun`): `modprobe tun`, else `insmod` of the bundled module, if necessary `mknod /dev/net/tun`, and 2 firewall rules for `tailscale0`, all only in RAM. See "The kernel module" below.
- in TUN mode with `tun_dns=on`: change `/var/run/resolv.conf` (tmpfs) and put it back at **Disconnect**. See "DNS in TUN mode" below.
- for the device report: read kernel data and copy up to 5 kernel modules to the USB storage
- when the app opens: copy the app page to `/var/local/mesquite/kindle-tailscale/`, write the texts to `i18n.js` there, register the app page in `/var/local/appreg.db`, and start the app server
- for an update or a change of version: download, check, and replace the Tailscale programs, and move the old ones to `versions/`
- for the automatic update: the same, in the background after a connect, without a tap
- for the KOReader proxy: run `luajit` from the KOReader folder with the script `app/koreader-proxy.lua`, and write `settings.reader.lua`
- for the test in the setup assistant: one HTTP request with `curl` through the local proxy
- for the autostart: write and delete `/etc/upstart/kindle-tailscale.conf`

## The system area

KindleModding specifies that package hooks do not write into the system area (rootfs). The package obeys this rule, with exactly one exception:

- Autostart **On** in the app, **Turn on autostart** in the setup assistant, and **Tailscale Autostart on** write the job. This occurs only when you tap it.
- Autostart **Off** in the app and **Tailscale Autostart off** delete it.
- The app does not change the system area. The app page and the registration are in `/var/local`.
- **Exception:** The uninstallation (`uninstall.sh`) deletes the job if it exists. An orphaned job in the system area would be worse than this change. Without a job, the uninstallation does not touch the system area. An upgrade does not change the job.

## The app server

The app is a web page. A web page cannot start programs. For this reason, the package starts a small HTTP server when the app opens: busybox `tcpsvd` with the script `appkit/server.sh` of the app kit, which hands each request to `app/api.sh`. The server runs with the permissions of the scriptlet, thus as root.

**What it accepts:**

- It listens only on `127.0.0.1`. Other devices in the Wi-Fi network or in the tailnet cannot reach it.
- The port is random between 40000 and 49999. It is new each time the app opens.
- Each request needs the token of the session. The token has 32 hex digits from `/dev/urandom` and is new each time the app opens. The package writes the port and the token to `session.js`. Only the app page loads this file.
- It accepts only `GET`. Other methods get 405.
- The header `Host` must be exactly `127.0.0.1:<port>`. If not, it answers with 403. This blocks DNS rebinding.
- It refuses requests with a header `Origin` with 403. Web pages in the browser of the Kindle send this header with script requests to other addresses.
- Its answers have no CORS header. For this reason, a web page from the internet cannot read an answer.
- The server takes a parameter value only if all its characters are letters, digits, or one of `. _ , -`; otherwise the value is empty and the action answers 400. Paths and addresses come hex-encoded; the server refuses odd lengths, other characters, more than 512 bytes, and control characters such as a new line.

**What it does:** It knows only a fixed list of 21 actions. Each other request gets 404.

| Action | Effect |
| --- | --- |
| `status` | Returns the state as JSON. |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off` | Starts the same action as the matching scriptlet, as a background job. Only one job runs at a time. A second one gets 409. |
| `cancel` | Ends the wait for Taildrop files. It acts only when the running job is `taildrop`. Then it creates the marker `taildrop.cancel` and stops the waiting `tailscale file get` with the PID from `taildrop.pid`. Other jobs change files and must finish, so `cancel` does not touch them. It returns the state as JSON. |
| `report` | Writes the device report (no serial number, no network data) to `kindle-tailscale/device-report.tar.gz`, as a background job. |
| `kmod-fetch` | Looks for a TUN module for this kernel build in the module list of the release, as a background job. See "Downloaded TUN modules" below. |
| `koreader-proxy-on`, `koreader-proxy-off` | Enters the proxy in KOReader or puts the old values back, as a background job. |
| `rollback` with v=version | Installs this Tailscale version, as a background job. The version must contain only digits and dots. If not, the answer is 400. |
| `versions` | Returns the installed version, the kept versions, the recent versions from GitHub, and the last 5 lines of the update log. |
| `catalogs` | Returns the addresses of the OPDS catalogs in KOReader. See below. |
| `probe` with u=address | Requests one address through the proxy and returns the HTTP status code. See below. |
| `done` | Sets `onboarding` to `done`. |
| `quick` with v=on, v=off, or a list | Sets `quick_actions` and shows or hides the quick actions. |
| `set` with k=lang, k=ssh, k=auto_update, k=hostname, k=expiry_note, k=mode, or k=taildrop_note | Sets `lang`, `ssh`, `auto_update`, `hostname`, `expiry_note`, `mode`, or `taildrop_note`. For `mode`, only `auto`, `tun`, and `userspace` are permitted. Each other name or value gets 400. |
| `set` with k=taildrop_dir and v=folder (hex) | Sets the Taildrop folder. Only a path below `/mnt/us/` (`valid_taildrop_text`): no control characters, none of `\ : * ? " < > |`, no `//`, no part that starts or ends with `.` or a space (so no `..`), at most 512 bytes; spaces and umlauts pass. The part that exists must resolve, links included, to a folder in `/mnt/us`, and no missing part may be a link or a file (`taildrop_dir_inside`, checked again at each use). Not a file. Each other value gets 400. The path is quoted at every use and written to `settings.txt` as it is (`set_setting`, kit 2.1). |
| `dirs` with p=folder (hex) | Returns the subfolders of a folder below `/mnt/us` for the folder picker, also after resolving links; no hidden folders, no links, at most 200. A path outside `/mnt/us` gets 400. It reads names only, no file contents. |

The values go through the same check as the values from `settings.txt`. The server never runs a value from a request as a command. Thus the server is not a general command channel.

**The device name:** `set` with k=hostname accepts only letters, digits, and "-". The name cannot start or end with "-" and can have at most 63 characters. Each other value gets 400 and the server saves nothing. The app checks the same rules before it sends the name. The package passes the name to `tailscale up` only as the value of `--hostname`.

**The action `probe`:** The setup assistant uses it for the test of a book server.

- The app sends the address hex-encoded, for example `687474703a2f2f` for `http://`. Thus the request needs no escaping. The server accepts only the digits 0 to 9 and the letters a to f (also A to F) in this parameter.
- After the decoding, the address must start with `http://` or `https://`. It can have at most 300 characters. It can contain only letters, digits, and the characters `. _ ~ : / ? # @ ! & * + , = % -`. Spaces, quotes, `;`, `$`, and brackets are not permitted. Each other address gets 400.
- The server calls `curl` with the address as one single argument, through the local proxy of Tailscale, with a limit of 15 seconds. No shell reads the address.
- The answer contains only the HTTP status code, not the content of the page.

**The action `catalogs`:** It reads the OPDS catalogs from the KOReader settings with `app/koreader-proxy.lua`. It returns only the addresses. User names and passwords stay in the file. Each address goes through the same check as an address for `probe`.

**How long it runs:** A watcher checks every 2 seconds if the app is still in front. When you leave the app, the watcher stops the server and deletes `session.js`. While the app is open the server keeps running (app kit 3.2; before, it stopped after 30 minutes also with the app open). If it ends while the app is open, the watcher starts it again on the same port with the same token (at most 5 times). Only when appmgrd gives no answer at all about the app in front does the session end after 30 minutes.

**Checked on a device:** On a Kindle Paperwhite 4 with firmware 5.18.1, a request without a token got 403, and a request with `Origin` also got 403. After the app was left, the server did not run anymore.

**Comparison:** Other Kindle apps for Tailscale use a service that runs continuously and accepts commands as root from each program on the Kindle. The app server of this package runs only while the app is open, and it knows only the actions above.

## Check of the downloads

The package downloads the Tailscale programs from `https://pkgs.tailscale.com/stable/`.

- **Pinned version:** The package checks against the SHA-256 in `tailscale.version` in the package.
- **Newer version (update):** The package checks against the `.sha256` file that Tailscale publishes next to the archive.
- **Older version (download in the versions dialog):** The package checks in the same way against the `.sha256` file that Tailscale publishes next to the archive.
- **Kept version:** It comes back without a download and without a new checksum check. These are the programs that the Kindle used before.

The check against the `.sha256` file protects against damaged downloads. It does not protect against an attacker who controls pkgs.tailscale.com.

The package replaces the programs only after the check is successful. After that, it checks that the new programs run. If they do not run, it puts the version before back.

**List of versions:** The versions dialog gets the list of recent versions from `https://api.github.com/repos/tailscale/tailscale/releases`. The package takes only the version numbers from this answer. It uses a version only if it contains only digits and dots. The download itself always comes from pkgs.tailscale.com.

## Automatic update

With `auto_update=weekly` (default), the package installs new Tailscale versions without a tap:

- It runs as root, in the background, after a connect with **Connect** or **Tailscale Start**.
- It asks pkgs.tailscale.com at most once in 7 days.
- It uses the same checksum check and the same check of the new programs as a manual update. If the new version fails, the package puts the version before back.
- Each change is in `/var/local/tailscale/update.log`.

If you want to decide about each new version yourself, set `auto_update=off`. Then the package downloads nothing without a tap.

## The kernel module

The package ships `tun.ko` in `kmod/` for known Kindle kernel builds. The first one is for the Kindle Paperwhite 4 with firmware 5.18.1 (Linux 4.1.15-lab126). Its kernel has no TUN, but it accepts modules.

**Source:** The module comes from Amazon's GPL source `Kindle_src_5.18.1_4417610025.tar.gz`, listed at https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720. The build uses the kernel configuration of the device (`/proc/config.gz`). The only change is `CONFIG_TUN=m`. `SOURCE.txt` next to the module names the MD5 of the source archive, the compiler, and the checks. `tools/kmod/` in the repository rebuilds the module in a container, see [development.md](development.md).

**Checks before the release:**

- The version string of the module (vermagic) equals the one of the modules on the device.
- 1116 of 1116 symbol versions (CRCs) that the build shares with the modules on the device are equal.
- `module_layout` is equal.
- `insmod` worked on a Kindle Paperwhite 4 with firmware 5.18.1, and tailscaled reported TUN.

**Checks on the Kindle before each load:**

- `/proc/version` of the Kindle must be exactly the text in the file `proc_version` next to the module. This text contains the kernel version and the build time. Another firmware has another text, so the package does not load the module there.
- The SHA-256 of `tun.ko` must equal the file `sha256` next to it.
- The kernel itself checks the symbol versions of the module (`CONFIG_MODVERSIONS=y`) and refuses a module that does not fit.

**Memory only:** The package loads the module with `insmod` into the memory. It writes nothing into the system area. A restart removes the module. The next connect loads it again.

**Risk:** A module that does not fit the kernel can freeze the Kindle. The checks above make this unlikely, but they cannot exclude it. A restart of the Kindle ends the problem, because the module is only in the memory. After that, set `mode=userspace` and send a device report, see [troubleshooting.md](troubleshooting.md).

**Limit of the checksum:** The SHA-256 protects against a damaged file. It does not protect against a person with USB access: the module and its checksum are in the package folder in the USB storage, like the scripts of the package, which also run as root.

### Downloaded TUN modules

On a Kindle without a matching module, **Look for a module** in the app can download one (`launch.sh kmod-fetch`). Only after this tap, never on its own.

- The list `kmod-index.json` comes from the GitHub release of the installed version, over HTTPS (or from the setting `kmod_url`: `https://` or `file:///` only, without spaces or shell characters). The app takes only the entry whose `proc_version_sha256` equals the SHA-256 of the exact bytes of `/proc/version`.
- Every value of the entry is checked before use: the file name only `tun-<A-Z a-z 0-9 . _ + ->.ko` (no path), the SHA-256 64 hex digits, the size a number up to 4 MB, an optional URL like `kmod_url`. Another index format stops the search.
- The module must have exactly this size and SHA-256. Otherwise the file is deleted, nothing is stored, nothing is loaded.
- It is stored in `/var/local/kindle-tailscale/kmod/<name>/` (not readable over USB) with a copy of `/proc/version` and its SHA-256. From then on, the normal loader treats it like a module of the package, with the same checks before each load.
- **Trust:** The SHA-256 in the list protects against a broken or changed download, not against a changed list: whoever can change the release can change both. The list comes from the same place as the package itself. A module goes into the list only after an `insmod` test on a device with that kernel build, see [development.md](development.md).

## DNS in TUN mode

tailscaled cannot set the DNS servers on the Kindle. It tries to write a backup to `/etc/resolv.pre-tailscale-backup.conf`, but `/etc` is read-only. For this reason, the package starts tailscaled in TUN mode with `--accept-dns=false` and sets the DNS itself, if `tun_dns=on`:

- `/etc/resolv.conf` is a link to `/var/run/resolv.conf`. This file is on tmpfs, thus only in the RAM. The package changes only this file.
- Before the first change, the package copies the file of the Wi-Fi to `/tmp/kindle-tailscale/resolv.wifi`.
- The new file has `nameserver 100.100.100.100` first, then the DNS servers of the Wi-Fi, then the search domain of the tailnet.
- A background process checks the file every 30 seconds. After a Wi-Fi reconnect, it saves the new file of the Wi-Fi and writes the resolver of Tailscale again.
- **Disconnect** stops this process and puts the file of the Wi-Fi back. Each connect does the same before it starts tailscaled.
- A restart of the Kindle also removes the change, because the file is in the RAM.

With `tun_dns=off`, the package does not change the file.

## Settings from the USB storage

A person can change `settings.txt` over USB, and the scripts run as root. For this reason, the package never runs the file. It reads only `name=value` lines and checks each value against a list of permitted characters. The package replaces invalid values with the default. The app writes only checked values into the file.

The language files in `package/i18n/` are also only read, never run. The package reads them with `sed` and `awk`, and the app gets them as JavaScript strings in `i18n.js`.

## Tailscale SSH

`ssh=on` gives devices in the tailnet a root shell on the Kindle if your tailnet rules permit it. For this reason, the default is `off`. With `on`, use rules with `"action": "check"`, see [tailnet-admins.md](tailnet-admins.md).

## Logs to Tailscale

By default, tailscaled sends diagnostic logs to Tailscale. With `no_logs=on`, you turn this off. Then Tailscale support cannot help with problems.

## Known limits

- A person who holds the Kindle and uses the jailbreak can get to `/var/local/tailscale`. Protect the Kindle like each other device in your tailnet. Remove a lost device immediately in the Tailscale admin console.
- While the app is open, each program on the Kindle that runs as root or as a different local user, for example as the user `framework`, can read `session.js`. The file has the permissions 644. With the token, such a program can start the actions of the app server, for example turn on the autostart or Tailscale SSH, or change the device name. With `probe`, it can let the Kindle request addresses in the tailnet and learn the status code. With `catalogs`, it can read the addresses of your OPDS catalogs. It cannot run other commands through the server. For this reason, install only programs that you trust.
- The KOReader proxy runs the program `luajit` from the KOReader folder as root. This folder is in the USB storage. A person with USB access can replace this program. KOReader itself also runs from this folder.
- In the mode `userspace`, only programs with a proxy setting go through Tailscale. Other programs use the normal Wi-Fi.
- In TUN mode, every program on the Kindle reaches the tailnet. Your tailnet rules decide what the Kindle can reach, see [tailnet-admins.md](tailnet-admins.md).

## Report security problems

Do not report security problems in a public issue. Use the private report through "Security → Report a vulnerability" in the repository.
