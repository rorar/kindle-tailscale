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

| Model | Platform | Kernel (as known to the community) | Status | TUN |
| --- | --- | --- | --- | --- |
| Kindle Paperwhite 4 (10th gen., 2018) | `kindlehf` | 4.1.15, without TUN | **tested** (firmware 5.18.1) | firmware 5.18.1: **bundled module, tested**. Other firmware: device report needed |
| Kindle Oasis 2 and 3 (9th/10th gen.) | `kindlehf` | 4.1.15 | expected | device report needed |
| Kindle 10th gen. (2019) | `kindlehf` | 4.1.x | expected | device report needed |
| Kindle Paperwhite 5, Kindle 11th gen., Scribe | `kindlehf` | 4.9 or newer | expected | device report needed |
| Kindle Paperwhite 6 (12th gen., 2024) | `kindlehf` | newer, with TUN | expected, if a jailbreak is possible | no module needed (expected) |
| Kindle Colorsoft, Kindle 12th gen. | `kindlehf` | newer | expected, if a jailbreak is possible | device report needed |
| Kindle Paperwhite 2 and 3, Voyage, Kindle 7th/8th gen. | `kindlepw2` | 3.0.35 | **probably not** (kernel below 3.2) | – |
| Kindle 5, Paperwhite 1 and older | – | 2.6.x | **not supported** | – |

"Expected" means: same platform and sufficient kernel, but no test. The kernel in the table is only as known to the community. Check it on your device with `uname -r`.

**The column TUN:** Without TUN, the package runs in the mode `userspace` on each model above with "expected". Then only programs with the proxy setting reach the tailnet.

- **Bundled module, tested:** The kernel has no TUN. The package ships `tun.ko` for exactly this kernel build and loads it into the memory. On a Kindle Paperwhite 4 with firmware 5.18.1, the module loaded, and tailscaled reported TUN.
- **No module needed (expected):** The kernel already has TUN. The Kindle Paperwhite 6 (12th generation) has TUN in the kernel, according to the project [kindle-wireguard](https://github.com/PinguIntel/kindle-wireguard). This package was not tested on it.
- **Device report needed:** Nobody knows yet if the kernel has TUN. If it has no TUN, a module must be built for its kernel build. See "Your Kindle has no TUN and no bundled module" below.

A module fits only one kernel build. A firmware update can bring a new kernel build. Then the package does not load the old module, and Tailscale runs in the mode `userspace` until a module for the new build exists.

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
4. If the output shows `CONFIG_TUN=y` or `CONFIG_TUN=m`, TUN mode is expected to work without a bundled module.

## Your Kindle has no TUN and no bundled module

The app shows "Mode: userspace", although `mode=auto` is set. Then the kernel has no TUN, and the package has no module for this kernel build. A developer can build a module for it. For this, the developer needs a device report from your Kindle. [development.md](development.md) describes the build.

The package has no scriptlet and no button in the app for the report. Make it over SSH:

1. Open an SSH connection to the Kindle.
2. Run this command:
   ```sh
   /var/local/kmc/bin/kpm launch kindle-tailscale report
   ```
3. Wait until the screen shows "Device report written: kindle-tailscale/device-report.tar.gz on USB storage. It holds no serial number."
4. Connect the Kindle to the computer with USB.
5. Copy the file `kindle-tailscale/device-report.tar.gz` to the computer.
6. Open an issue with the title "Device report: <model>".
7. Attach the file `device-report.tar.gz` to the issue.
8. Add the model and the firmware version to the issue.

**What the report contains:**

- the text of `/proc/version`: kernel version and build time
- the output of `uname -r` and `uname -m`
- the kernel configuration `/proc/config.gz`
- the first line of `/etc/prettyversion.txt`: the firmware version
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
