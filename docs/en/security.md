# Security

**For whom:** You want to know which data is where and what the package does with root permissions.
**What you can do after this:** You can estimate the risks and you know the limits of the package.

## Where which data is

Each person who connects the Kindle to a computer can read the USB storage (`/mnt/us`). For this reason, no keys are there.

| File | Location | Readable over USB | Content |
| --- | --- | --- | --- |
| Package scripts | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | yes | Shell scripts, language files, and the app page, no secrets |
| Tailscale programs | `/mnt/us/kindle-tailscale/bin/` | yes | official programs from Tailscale |
| Kept versions | `/mnt/us/kindle-tailscale/versions/` | yes | up to 2 older versions of the official programs |
| `settings.txt` | `/mnt/us/kindle-tailscale/` | yes | Settings, no secrets |
| `auth.key` (only for a short time) | `/mnt/us/kindle-tailscale/` | yes | The key stays there only until the next connect. |
| `login-url.txt` (only for a short time) | `/mnt/us/kindle-tailscale/` | yes | One-time login link. Deleted after the login and at disconnect. |
| KOReader backups | `/mnt/us/kindle-tailscale/koreader-backup/` | yes | Up to 5 copies of the KOReader settings with time stamp, and `proxy.prev` with the 2 old proxy values. The copies contain all KOReader settings, also the user names and passwords of OPDS catalogs. |
| Device key (`tailscaled.state`) | `/var/local/tailscale/` (permissions 700, root) | no | Identity of the Kindle in the tailnet |
| Update log and time of the last check | `/var/local/tailscale/update.log`, `update.checked` | no | Version numbers and times, no secrets |
| App page | `/var/local/mesquite/kindle-tailscale/` | no | Copy of the HTML, JavaScript, CSS, and texts of the app, no secrets |
| `session.js` (only while the app is open) | `/var/local/mesquite/kindle-tailscale/` (permissions 644) | no | Port and token of the app server |
| App registration | `/var/local/appreg.db` | no | One entry for `io.github.rorar.kindletailscale` with the start command of the app page |
| Logs, messages of the app actions, list of versions | `/tmp/kindle-tailscale/` | no | deleted at restart |
| Autostart job (only if turned on) | `/etc/upstart/kindle-tailscale.conf` | no | 15-line start script |

The USB storage uses FAT. FAT does not overwrite deleted files immediately. For this reason, a person can recover a deleted auth key for some time. Use only one-off keys. The method with the QR code does not save a key at all.

**KOReader backups:** KOReader keeps its settings in `/mnt/us/koreader/settings.reader.lua`, also in the USB storage. The backups have the same content and the same protection as this original file. Each person with USB access can read both. Delete old backups if you do not need them. The uninstallation does not delete them.

The app makes the QR code itself on the Kindle, with `qrcode.js` by Kazuhiko Arase (MIT license). The login link goes to no third-party service.

## What the package does as root

On a jailbroken Kindle, scriptlets run as root. The package uses these permissions for:

- start and stop of tailscaled
- read and write in `/var/local/tailscale` and `/tmp/kindle-tailscale`
- in the mode `tun`: `modprobe tun`, if necessary `mknod /dev/net/tun`, and 2 firewall rules for `tailscale0`, only in RAM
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

The app is a web page. A web page cannot start programs. For this reason, the package starts a small HTTP server when the app opens: busybox `tcpsvd` with the script `app/server.sh`. The server runs with the permissions of the scriptlet, thus as root.

**What it accepts:**

- It listens only on `127.0.0.1`. Other devices in the Wi-Fi network or in the tailnet cannot reach it.
- The port is random between 40000 and 49999. It is new each time the app opens.
- Each request needs the token of the session. The token has 32 hex digits from `/dev/urandom` and is new each time the app opens. The package writes the port and the token to `session.js`. Only the app page loads this file.
- It accepts only `GET`. Other methods get 405.
- The header `Host` must be exactly `127.0.0.1:<port>`. If not, it answers with 403. This blocks DNS rebinding.
- It refuses requests with a header `Origin` with 403. Web pages in the browser of the Kindle send this header with script requests to other addresses.
- Its answers have no CORS header. For this reason, a web page from the internet cannot read an answer.
- The server reads a parameter value only up to the first character that is not a letter, a digit, or one of `. _ , -`.

**What it does:** It knows only a fixed list of 17 actions. Each other request gets 404.

| Action | Effect |
| --- | --- |
| `status` | Returns the state as JSON. |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off` | Starts the same action as the matching scriptlet, as a background job. Only one job runs at a time. A second one gets 409. |
| `cancel` | Ends the wait for Taildrop files. It acts only when the running job is `taildrop`. Then it creates the marker `taildrop.cancel` and stops the waiting `tailscale file get` with the PID from `taildrop.pid`. Other jobs change files and must finish, so `cancel` does not touch them. It returns the state as JSON. |
| `koreader-proxy-on`, `koreader-proxy-off` | Enters the proxy in KOReader or puts the old values back, as a background job. |
| `rollback` with v=version | Installs this Tailscale version, as a background job. The version must contain only digits and dots. If not, the answer is 400. |
| `versions` | Returns the installed version, the kept versions, the recent versions from GitHub, and the last 5 lines of the update log. |
| `catalogs` | Returns the addresses of the OPDS catalogs in KOReader. See below. |
| `probe` with u=address | Requests one address through the proxy and returns the HTTP status code. See below. |
| `done` | Sets `onboarding` to `done`. |
| `quick` with v=on, v=off, or a list | Sets `quick_actions` and shows or hides the quick actions. |
| `set` with k=lang, k=ssh, k=auto_update, or k=hostname | Sets `lang`, `ssh`, `auto_update`, or `hostname`. Each other name gets 400. |

The values go through the same check as the values from `settings.txt`. The server never runs a value from a request as a command. Thus the server is not a general command channel.

**The device name:** `set` with k=hostname accepts only letters, digits, and "-". The name cannot start or end with "-" and can have at most 63 characters. Each other value gets 400 and the server saves nothing. The app checks the same rules before it sends the name. The package passes the name to `tailscale up` only as the value of `--hostname`.

**The action `probe`:** The setup assistant uses it for the test of a book server.

- The app sends the address hex-encoded, for example `687474703a2f2f` for `http://`. Thus the request needs no escaping. The server accepts only the digits 0 to 9 and the letters a to f in this parameter.
- After the decoding, the address must start with `http://` or `https://`. It can have at most 300 characters. It can contain only letters, digits, and the characters `. _ ~ : / ? # @ ! & * + , = % -`. Spaces, quotes, `;`, `$`, and brackets are not permitted. Each other address gets 400.
- The server calls `curl` with the address as one single argument, through the local proxy of Tailscale, with a limit of 15 seconds. No shell reads the address.
- The answer contains only the HTTP status code, not the content of the page.

**The action `catalogs`:** It reads the OPDS catalogs from the KOReader settings with `app/koreader-proxy.lua`. It returns only the addresses. User names and passwords stay in the file. Each address goes through the same check as an address for `probe`.

**How long it runs:** A watcher checks every 2 seconds if the app is still in front. When you leave the app, the watcher stops the server and deletes `session.js`. After 30 minutes at the latest, this also occurs when the app is open. After that, the app shows "No connection to the app."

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

## Report security problems

Do not report security problems in a public issue. Use the private report through "Security → Report a vulnerability" in the repository.
