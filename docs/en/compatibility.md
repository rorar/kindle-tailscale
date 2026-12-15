# Compatibility

**For whom:** You have a different Kindle than the tested one and you want to know if the package runs on it.
**What you can do after this:** You check your device yourself and report the result.

## Requirements

| Requirement | Reason | Check |
| --- | --- | --- |
| Modern jailbreak with KPM | The package is a KPM package. | Enter `;kpm update` in the search bar. Text appears at the top edge. |
| Hotfix with execution in the USB storage (`/MNTUS_EXEC`) | The Tailscale programs are in the USB storage. | The installation tells you if it is missing. |
| Linux kernel 3.2 or newer | Tailscale is written in Go. From version 1.24, Go needs Linux 3.2. | over SSH: `uname -r` |
| Platform `kindlehf` or `kindlepw2` | KPM exists only for these platforms. | KPM installs the package only on these platforms. |
| optional: TUN in the kernel, or a module that the package ships | for TUN mode: every program reaches the tailnet. Without TUN, the package uses the mode `userspace`. | over SSH: `zcat /proc/config.gz \| grep CONFIG_TUN`. `# CONFIG_TUN is not set` means: no TUN in the kernel. |
| optional: KOReader in `/mnt/us/koreader` with `luajit` and `frontend/dump.lua` | The KOReader proxy changes the KOReader settings with the luajit and the serializer of KOReader itself. Without both files, the app shows "KOReader is not installed". | over SSH: `ls -l /mnt/us/koreader/luajit /mnt/us/koreader/frontend/dump.lua` |
| optional: `curl` | The test of a book server in the setup assistant uses `curl`. Without it, the test shows "HTTP 000". | over SSH: `command -v curl` |

## Models

**Rule:** supported is a Kindle with KPM (platform `kindlepw2` or `kindlehf`) and Linux 3.2 or newer, the documented minimum of Go. **Linux 3.0 and 3.1 are experimental** (Paperwhite 2 and 3, Kindle 7th gen., Voyage, Oasis 1 with 3.0.35): `install.sh` installs the programs and prints "Experimental: this Kindle has Linux 3.0. Tailscale is released for Linux 3.2 and newer only. It may run, but it is not tested." Tailscale starts only after you allow it once: in the app (note "Use anyway …", then **Allow**) or with `/var/local/kmc/bin/kpm launch kindle-tailscale allow-old-kernel` (setting `old_kernel=allow`). Tested with a real login in the emulator (PW3, firmware 5.16.2.1.1): connection, book server through the proxy (SOCKS5 and HTTP, as KOReader uses it), 12 minutes stable including a Wi-Fi outage of 45 seconds, clean logout. Not tested: a real device, standby, running for hours, TUN (Linux 3.0.35 has no TUN). Older kernels (2.6) are refused with a plain reason, for example "This Kindle has Linux 2.6 – Tailscale needs at least 3.2."

The list of models with the source of each entry (real device, emulator, firmware analysis) is in the README and in [devices.md](devices.md). In short:

| TUN | Models | What the package does |
| --- | --- | --- |
| built into the kernel | MediaTek Kindles from 2021: Paperwhite 5, Kindle 11th gen. (2022 and 2024), Scribe (2022 and 2024), Paperwhite 6, Colorsoft | uses it; no module, no download |
| module of the package or of the module list | i.MX Kindles with Linux 4.1.15: Paperwhite 4, Kindle 10th gen., Oasis 2 and 3 | loads a `tun.ko` that fits the kernel, into memory only. The package ships the module of the Paperwhite 4 with 5.18.1; it also fits 5.18.1.1.1. For other firmware versions **Look for a module** downloads one from the module list of the release (see [devices.md](devices.md) for the list) |
| module of the module list, experimental | Kindle 8th gen. (Linux 3.10), and with Linux 3.0 (experimental, see below) Paperwhite 2 and 3, Kindle 7th gen., Voyage, Oasis 1 | proxy mode; TUN with a module downloaded by **Look for a module**, only for the firmware versions of the list |
| none, proxy only | everything else with Linux 3.2 or newer, and every firmware version without a module in the list | proxy mode |

**What "fits" means:** A module fits a kernel if the kernel accepts it: the same vermagic (kernel version and options) and, for every kernel function the module calls, the same checksum (CRC) as the kernel. The text of `/proc/version` also contains the build time; two firmware versions with the same kernel source (Paperwhite 4: 5.18.1 and 5.18.1.1.1) have different texts but the same checksums. The package reads the checksums of the running kernel from the kernel modules of the system in `/lib/modules`, compares, and only then runs `insmod`. The kernel checks every checksum again and refuses a module that does not fit, without harm. In the emulator, the kernels of older Paperwhite 4 firmware and of both Oasis models refused the module of 5.18.1 ("disagrees about version of symbol module_layout"), the Kindle 8 refused it ("version magic"), and Paperwhite 4 and Kindle 10th gen. with 5.18.1.1.1 loaded it and ran TUN mode (inserted by hand in the emulator tests).

**Uncertain points, not verified on a device:**

- Kindle 8th gen. (Linux 3.10.53) has no netfilter in its kernel. TUN mode does not depend on `iptables`: without netfilter the package sets no firewall rules and writes a line to the log. With the module of the list (5.16.2.1.1) the emulator ran TUN mode with a login, ping and HTTP; not tested on a device.
- Kindle 1, Kindle Keyboard and Kindle 4: their kernel versions are not known; they have no KPM, so the package does not run there anyway.
- MediaTek Kindles: TUN is built in according to their kernel configuration and worked in the emulator; not tried on a real device.

## Tested with version 0.3.0

On a Kindle Paperwhite 4 with firmware 5.18.1 and KOReader v2026.07.1:

- **Disconnect** and **Connect** work with a real finger. Version 0.3.0 no longer turns on Kindle gestures. Before this change, a finger tap crashed the app.
- The KOReader proxy was set and restored with the luajit and the serializer of KOReader.
- The test in the setup assistant reached a Komga OPDS address through the proxy. The server answered 401.
- Going back to Tailscale 1.104.2 with a download took 88 seconds and reached "Connected".
- Going back to the kept version 1.106.4 took 24 seconds without a download.

Other KOReader versions were not tested. The KOReader proxy needs a KOReader that has `luajit` and `frontend/dump.lua` in its folder and keeps the proxy in the keys `http_proxy` and `http_proxy_enabled` of `settings.reader.lua`.

## Check your device

1. Open an SSH connection to the Kindle, for example with Jobman.
2. Run these commands:
   ```sh
   uname -r
   ls -l /dev/net/tun
   zcat /proc/config.gz | grep CONFIG_TUN
   ls -l /MNTUS_EXEC
   ```
3. If the kernel is 3.2 or newer, the package is expected to run in the mode `userspace`.
4. If the output shows `CONFIG_TUN=y`, or a `tun.ko` exists below `/lib/modules/$(uname -r)/`, TUN mode works without a module of the package; the package then downloads nothing.
5. Own module: if you built a `tun.ko` for your kernel, choose it in the app under **Settings > Advanced**. The app shows its vermagic and whether it fits before it takes it.

## Your Kindle has no TUN and no bundled module

The app shows the note "No matching TUN module for this firmware. Proxy mode is active", when `mode` is `auto` or `tun` and TUN could not start. Then the kernel has no TUN, the system has no tun module of its own, and no module of the package fits this kernel. Tailscale works in the mode `userspace`: only programs with the proxy setting, such as KOReader, reach the tailnet.

The note has 2 buttons:

- **Look for a module** loads the module list (`kmod-index.json`) of the release of your package version from GitHub. If the list has a module for exactly your kernel build, or one that fits your kernel (same vermagic and checksums), the app downloads it, checks its size and SHA-256, and stores it in `/var/local/kindle-tailscale/kmod/`. If Tailscale runs, it connects again and uses TUN. A module with a wrong checksum is deleted; nothing is stored or loaded. If the list has no module for your Kindle yet, the message says so: then write a device report. While the GitHub project is not public or the release has no list, the download fails with the address in the message, and nothing changes.
- **Write device report** writes the report, see below. With the report, a developer can build a module for your kernel build, see [development.md](development.md).

**Send the report:**

1. In the note, tap **Write device report**. Wait until the message box shows "Device report written: kindle-tailscale/device-report.tar.gz on USB storage. It holds no serial number." Without the app: run `/var/local/kmc/bin/kpm launch kindle-tailscale report` over SSH.
2. Connect the Kindle to the computer with USB.
3. Copy the file `kindle-tailscale/device-report.tar.gz` to the computer.
4. Open an issue at <https://github.com/rorar/kindle-tailscale/issues> with the title "Device report: <model>".
5. Attach the file `device-report.tar.gz` to the issue.
6. Add the model and the firmware version to the issue.

When the module is in a release, update the package and tap **Look for a module**.

If the note says "The TUN module for this firmware did not load (checksum)" or "(insmod_failed)", a module for this kernel build exists, but it is damaged or the kernel refused it. Send a device report and the file `/tmp/kindle-tailscale/kindle-tailscale.log`.

**What the report contains:**

- the text of `/proc/version`: kernel version and build time
- the output of `uname -r` and `uname -m`
- the kernel configuration `/proc/config.gz`
- the first line of `/etc/prettyversion.txt`: the firmware version
- the first line of `/etc/version.txt`: the build number of the firmware, which names Amazon's source archive
- the TUN state: TUN loaded or not, and the lines `CONFIG_TUN`, `CONFIG_MODULES`, `CONFIG_MODVERSIONS`, and `CONFIG_MODULE_SIG` of the kernel configuration
- up to 5 kernel modules of the Kindle, each smaller than 200 KB. The build compares the symbol versions of the new module with them.

The report contains no serial number, no Tailscale address, no device name, and no data about your networks.

## Device report

Report your result as an issue with the title "Device report: <model>". Copy this template:

```text
Model:
Firmware version:
Output of uname -r:
Output of ls -l /dev/net/tun:
Package version:
Tailscale version:
KOReader version (if installed):
Mode (app Tailscale, row Mode):
Works: yes / no
If no, message on the screen:
```

Do not share a serial number, Tailscale addresses, or device names.
