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
| optional: TUN in the kernel | only for `mode=tun` | over SSH: `zcat /proc/config.gz \| grep CONFIG_TUN` |

## Models

| Model | Platform | Kernel (as known to the community) | Status | Mode |
| --- | --- | --- | --- | --- |
| Kindle Paperwhite 4 (10th gen., 2018) | `kindlehf` | 4.1.15, without TUN | **tested** | `userspace` |
| Kindle Oasis 2 and 3 (9th/10th gen.) | `kindlehf` | 4.1.15 | expected | `userspace`, `tun` unknown |
| Kindle 10th gen. (2019) | `kindlehf` | 4.1.x | expected | `userspace` |
| Kindle Paperwhite 5, Kindle 11th gen., Scribe | `kindlehf` | 4.9 or newer | expected | `userspace`, `tun` possibly |
| Kindle Paperwhite 6, Colorsoft, Kindle 12th gen. | `kindlehf` | newer | expected, if a jailbreak is possible | `userspace` |
| Kindle Paperwhite 2 and 3, Voyage, Kindle 7th/8th gen. | `kindlepw2` | 3.0.35 | **probably not** (kernel below 3.2) | – |
| Kindle 5, Paperwhite 1 and older | – | 2.6.x | **not supported** | – |

"Expected" means: same platform and sufficient kernel, but no test. The kernel in the table is only as known to the community. Check it on your device with `uname -r`.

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

## Device report

Report your result as an issue with the title "Device report: <model>". Copy this template:

```text
Model:
Firmware version:
Output of uname -r:
Output of ls -l /dev/net/tun:
Package version:
Tailscale version:
Mode (app Tailscale, row Mode):
Works: yes / no
If no, message on the screen:
```

Do not share a serial number, Tailscale addresses, or device names.
