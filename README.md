# kindle-tailscale

[Deutsch](README.de.md)

> **Unofficial app.** kindle-tailscale is not made, endorsed, or supported by Tailscale Inc. or by Amazon. "Tailscale" is a trademark of Tailscale Inc. "Kindle" and "Amazon" are trademarks of Amazon.com, Inc. or its affiliates. See [NOTICE.md](NOTICE.md) and [THIRD_PARTY.md](THIRD_PARTY.md).

kindle-tailscale connects a jailbroken Kindle to your [Tailscale](https://tailscale.com) network. KOReader can then reach your book servers over a fixed, encrypted connection, at home and on the road. You install the package with KPM, the package manager of modern Kindle jailbreaks. You operate it through the app "Tailscale" in the library.

The package downloads the Tailscale programs from pkgs.tailscale.com and checks them. It does not contain them.

<sub>Screenshots from the emulator (Paperwhite 4, firmware 5.18.1, no network, not logged in). The device name is the default, kindle.</sub>

## Preview

<img src="docs/images/app/start.gif" width="300" alt="Animation: the app opens with its loading screen, shows the state, then Change opens the folder picker for Taildrop">
<img src="docs/images/app/connect.gif" width="300" alt="Animation: Connect, the app shows a QR code, the login link in groups of four and the button Short link for this Wi-Fi; Create a short link? with Create link; the short link http://10.0.2.15:8765/tslogin; the link was opened in a browser; Is this your Tailscale account? demo, Yes, connect; Connected with address 100.64.0.2; Disconnect, Disconnecting, Off">
<img src="docs/images/app/assistant.gif" width="300" alt="Animation: the setup assistant from step 1 to 9: language, check of the Kindle, Tailscale programs, login with QR code, Connected, network mode, KOReader, book server test, quick actions, autostart; at the end the app is connected">
<img src="docs/images/app/scroll.gif" width="300" alt="Animation: the app page from top to bottom: state, Disconnect, Taildrop, target folder, Tailscale programs, app updates, proxy in KOReader, autostart, quick actions, device name, network mode, Tailscale SSH, sign out, language, setup assistant, info">

<sub>Connecting with the short link and the whole page, recorded in the emulator with a local test control server (Headscale) instead of a Tailscale account: the login link, the account demo and the address come from that server; a browser on the PC opened the short link through the emulated Wi-Fi.</sub>

<details>
<summary>Screenshots</summary>

<img src="docs/images/app/main.png" width="260" alt="The app Tailscale: state Off, device name kindle, Connect, Taildrop, target folder, Tailscale programs, app updates, autostart, quick actions">
<img src="docs/images/library/tiles.png" width="390" alt="Library tiles of Tailscale and Kindle Devkit; the round mark at the bottom right shows an app update (arrow: available, check mark: updated)">
<img src="docs/images/settings/advanced.png" width="260" alt="Settings, Advanced: TUN module Automatic, Do not use tun.ko, Own tun.ko">
<img src="docs/images/settings/taildrop-folder.png" width="260" alt="Folder for Taildrop: folder picker with One level up, New folder, Rename, Choose this folder">

</details>

## 1. Onboarding

kindle-tailscale connects a jailbroken Kindle to your [Tailscale](https://tailscale.com) network. KOReader can then reach your book servers over a fixed, encrypted connection, at home and on the road.

### Setup assistant

The setup assistant has 9 steps, from the language to the autostart:

1. Language
2. Check this Kindle (kernel new enough, Tailscale programs present, KOReader not installed — optional)
3. Tailscale programs
4. Log in (QR code and login link)
5. Connected
6. Network mode
7. KOReader
8. Book server test
9. Quick actions and autostart

At the end, the app is connected.

<details>
<summary>Setup assistant screenshots</summary>

<img src="docs/images/onboarding/check.png" width="200" alt="Setup assistant, step 2 of 9, Check this Kindle: kernel new enough, Tailscale programs present, KOReader not installed (optional, a dashed box)">
<img src="docs/images/onboarding/login.png" width="200" alt="Setup assistant, step 4 of 9, Log in: Login needed, device name kindle, QR code and login link">
<img src="docs/images/onboarding/connected.png" width="200" alt="Setup assistant, step 4 of 9, Log in: Connected, device name kindle, the login does not expire">

</details>

### Login

Scan the QR code with your phone. No camera? Type the login link, shown large in groups of four, or ask for a **short link** for this Wi-Fi (`http://<Kindle>:8765/tslogin`, once, 5 minutes; afterwards the Kindle shows the account and connects only when you confirm it). Or use an auth key file. Your own control server (Headscale) works too.

### Device name

Give the Kindle its own name in your tailnet, for example kindle-anna, in the app and in the setup assistant.

### First connection

After this, Tailscale should add the Kindle to your [Machines](https://login.tailscale.com/admin/machines) page on the Tailscale admin console. You can now see the IP address assigned by Tailscale for your Kindle and use it to `ssh root@<kindle-ip>`!

**Recommended:** In the [Tailscale admin console](https://login.tailscale.com/admin/machines), find your Kindle, click the three-dot menu, and select **Disable key expiry**. After this one-time step, the Kindle reconnects to your tailnet on every reboot without needing the `auth.key` file again. The auth key is only needed for the very first registration.

**Note:** Make sure the Kindle screen is on, else the Kindle sleeps the Wi-Fi. You also cannot connect to the Kindle via SSH when it is connected to a PC using the cable.

## 2. App Connect & Settings

### Connect and disconnect

The app "Tailscale" is a single entry in the library, with the state at a glance (status icon) and one button to connect and disconnect. Click **Check Tailscale status** to see whether the client is `Running` or `Stopped`. If you see `Stopped`, click **Start Tailscale** and check again.

Note: This only checks via the `tailscale` binary. There is no output if `tailscaled` is stopped.

### Quick actions

Up to 7 single entries in the library, each one selectable in the app.

### Settings

- **TUN for every program**, also on the Paperwhite 4 (bundled kernel module). The app uses the Kindle's own TUN first and downloads nothing then; **Settings > Advanced** can load your own `tun.ko` or no module at all. Every program on the Kindle reaches the tailnet and its names, without a proxy setting. You choose the **network mode** (Automatic, TUN, Proxy only) in the app.
- **Proxy for KOReader** on `127.0.0.1:1055`, SOCKS5 and HTTP. The app enters it in KOReader, with backup and undo.
- **Autostart** if you want it, with confirmation and a kill switch.
- **Languages:** German and English, automatically like the Kindle. A new language is one file and a flag image.
- **No continuous service** with root rights: the app server runs only while the app is open. No change to the root file system without your consent.
- Node key **outside USB storage**.

### Taildrop target folder

Choose the directory in which to receive files from Taildrop in the app (default `/mnt/us/taildrop`). You can change it anytime in the settings.

### Devices

**Rule:** supported is every Kindle with a jailbreak and KPM (platform `kindlepw2` or `kindlehf`) and Linux 3.2 or newer (Tailscale is written in Go, which names 3.2 as its minimum). On such a Kindle the proxy mode always works: KOReader and other programs with a proxy setting reach the tailnet. TUN mode (every program) depends on the kernel. Linux 3.0 is experimental (group 5). An older kernel is refused with the reason.

How each entry was checked:

- **device**: tested on a real Kindle. Only the Paperwhite 4 with firmware 5.18.1.
- **emulator**: tested in an emulator with Amazon's original firmware and a jailbreak (install, proxy mode, TUN mode, app server), not on a real device of this model.
- **firmware**: read from Amazon's update package (kernel version and configuration), not run.

Five groups and the refused rest:

**1. TUN built into the kernel** (MediaTek, 2021 and later): no module, TUN works out of the box.

| Model | Linux | Checked |
| --- | --- | --- |
| Kindle Paperwhite 5 (11th gen., 2021), firmware 5.19.2 | 4.9.77 | emulator |
| Kindle 11th gen. (2022), 5.19.2.0.1 | 4.9.77 | emulator |
| Kindle Scribe (2022), 5.20.3 | 4.9.77 | emulator |
| Kindle 11th gen. (2024), 5.20.3 | 4.9.77 | emulator |
| Kindle Paperwhite 6 (12th gen., 2024), 5.20.3 | 5.15.41 | emulator |
| Kindle Colorsoft (2024), 5.20.3 | 5.15.41 | emulator |
| Kindle Scribe (2024), 5.20.3 | 4.9.77 | emulator |

**2. TUN with a module** (i.MX, Linux 4.1.15, no TUN in the kernel): the package loads a `tun.ko` built for the kernel, into memory only. The Paperwhite 4 module is in the package; for the other builds the app offers **Look for a module**: it loads the module list of the release, checks size and SHA-256, and connects again in TUN mode. Each module is built from Amazon's firmware and GPL source and matches the kernel's own symbol CRCs.

| Model | Linux | Checked |
| --- | --- | --- |
| Kindle Paperwhite 4 (10th gen., 2018), firmware 5.18.1 | 4.1.15 | **device**: module in the package, TUN mode tested |
| Kindle Paperwhite 4, 5.18.1.1.1; Kindle 10th gen. (2019), 5.18.1.1.1 | 4.1.15 | emulator: the same module fits by vermagic and CRCs and loads without a download |
| Kindle Paperwhite 4, 5.13.7 to 5.17.1.0.3; Kindle 10th gen. 5.11.1 | 4.1.15 | emulator: module downloaded, TUN mode with a real login |
| Kindle Paperwhite 4, 5.10.2, 5.10.3 | 4.1.15 | firmware: the module of Kindle 10th gen. 5.11.1 fits by CRCs (the emulator does not boot these versions) |
| Kindle Oasis 2 (2017), 5.16.2.1.1 | 4.1.15 | emulator: module downloaded, TUN mode with a real login |
| Kindle Oasis 3 (2019), 5.12.1.1, 5.18.2.1.1 | 4.1.15 | emulator: module downloaded, TUN mode with a real login |

**3. Experimental: TUN on Kindle 8 and on Linux 3.0** (download in the app, as group 2)

| Model | Linux | Checked |
| --- | --- | --- |
| Kindle 8th gen. (2016), 5.16.2.1.1 | 3.10.53 | emulator: module downloaded, TUN mode with a real login. The kernel has no netfilter, so the package sets no firewall rules. Not tested on a device |
| Kindle Paperwhite 2, Kindle 7th gen. (5.12.2.2), Paperwhite 3 (5.16.2.1.1), Voyage (5.13.6), Oasis 1 (5.16.2.1.1) | 3.0.35 | emulator: module downloaded, TUN mode with a real login, after allowing the old kernel (group 5). Not tested on a device |

**4. Maybe, or later**

| Model | Why | Checked |
| --- | --- | --- |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | Linux 5.15 with TUN built in, but no jailbreak yet | firmware |
| Kindle Scribe 3, Scribe Colorsoft (2025) | 64-bit kernel 6.6 without TUN; no jailbreak yet | firmware |
| Other firmware versions of the models in groups 2 and 3 | a 4.1.15 build with the same symbol CRCs takes a module of the list without its own entry; other builds need a device report | – |

**5. Experimental: Linux 3.0** (below the minimum of Go): the package installs with a warning ("Experimental: this Kindle has Linux 3.0. Tailscale is released for Linux 3.2 and newer only. It may run, but it is not tested."), and Tailscale starts only after you allow it once in the app (two steps) or with `launch.sh allow-old-kernel`. Proxy mode, and TUN mode with the downloaded module (group 3).

| Model | Linux | Checked |
| --- | --- | --- |
| Kindle Paperwhite 2, 3, Kindle 7th gen., Voyage, Oasis 1 | 3.0.35 | emulator: tested with a real login (PW3, firmware 5.16.2.1.1): connection, book server through the proxy, 12 minutes stable including a Wi-Fi outage. Not tested: a real device, standby, running for hours |

**6. Not supported**

| Model | Why | Checked |
| --- | --- | --- |
| Kindle Touch, Paperwhite 1 | Linux 2.6.31, no KPM | firmware |
| Kindle 4, Kindle Keyboard, Kindle 1 | no KPM; kernel not known | – |
| Kindle 2, Kindle DX | no Wi-Fi, Linux 2.6.22 | firmware |

All details, the evidence and how to check your own Kindle: [docs/en/devices.md](docs/en/devices.md) and [docs/en/compatibility.md](docs/en/compatibility.md).

## 3. Taildrop

[Taildrop](https://tailscale.com/docs/features/taildrop?tab=linux) lets you send files from your phone to the Kindle.

- The app waits up to 5 minutes for incoming files, and you can cancel the wait.
- You choose the target folder in the app (default `/mnt/us/taildrop`).
- Not possible on a Kindle with an ACL tag.

**How to receive:**

1. Configure the directory in which to receive files in the app settings. Defaults to `/mnt/us/taildrop`.
2. Send files from your source machine to your Kindle.
3. Click on **Receive Taildrop Files** to get the files.

NOTE: If you re-send a file, Taildrop refuses to overwrite it. This results in a non-zero exit code. Please always check your library (or the configured folder) before checking the logs at `/mnt/us/extensions/tailscale/bin/taildrop_receive_files_log.txt`.

## 4. Sneak Preview v1.0.0

The next major release v1.0.0 is in preparation. Planned highlights:

- **Exit-Node:** route your Kindle's traffic through a chosen tailnet node
- **Devices & Ping:** view tailnet devices and ping them from the app
- **Settings:** expanded settings panel
- **Split-Tunneling:** choose which apps or destinations go through Tailscale

v1.0.0 is being prepared (no release yet). A full completeness check will follow.

## Which document fits you?

| You are … | Read … |
| --- | --- |
| new and want to start | [Quick start](docs/en/quickstart.md) |
| a user who wants to know all features | [User guide](docs/en/user-guide.md) |
| stuck with a problem | [Troubleshooting](docs/en/troubleshooting.md) |
| the admin of your tailnet | [For tailnet admins](docs/en/tailnet-admins.md) |
| careful about data and rights | [Security](docs/en/security.md) |
| the owner of another Kindle model | [Devices](docs/en/devices.md) and [Compatibility](docs/en/compatibility.md) |
| a user of another Tailscale solution | [Migration](docs/en/migration.md) |
| a developer or contributor | [Architecture](docs/en/architecture.md) and [Development](docs/en/development.md) |

## License

MIT, see [LICENSE](LICENSE). Parts of the start logic come from [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT). The QR code generator `package/app/waf/qrcode.js` is by Kazuhiko Arase (MIT). The bundled kernel module `tun.ko` is under the GPL-2.0; [THIRD_PARTY.md](THIRD_PARTY.md) says where its source is. All third-party parts: [THIRD_PARTY.md](THIRD_PARTY.md). Trademarks and notices: [NOTICE.md](NOTICE.md). The app shows a short version under **Info**.
