# Devices

**Draft.** Which Kindle runs kindle-tailscale, and how. Every entry says where
the statement comes from:

- **device**: tested on a real Kindle.
- **emulator**: tested in the emulator (`tests/emulator/`): Amazon's firmware,
  jailbroken with jb.sh, booted in eink-emulator. The emulator runs the real
  kernel and system, but not the real Wi-Fi, so a login to a tailnet was not
  tested there: "works" means installed, tailscaled started, `NeedsLogin`,
  proxy on 127.0.0.1:1055, and in TUN mode `tailscale0` up.
- **firmware**: read from Amazon's update package (kernel version and
  `CONFIG_TUN`), not run.

TUN mode needs TUN in the kernel or a module for exactly this kernel build.
Without TUN, Tailscale runs in the mode `userspace`: only programs with the
proxy setting (such as KOReader) reach the tailnet.

## Supported, TUN built in

The kernel has `CONFIG_TUN=y`. TUN mode works without a module.

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle 11th gen. (2022) | 5.19.2.0.1 | 4.9.77 | **emulator**: install, userspace, TUN (`builtin`), app, uninstall |
| Kindle Paperwhite 5 (11th gen., 2021) | 5.19.2 | 4.9.77 | EMU_PW5 |
| Kindle 11th gen. (2024) | 5.20.3 | 4.9.77 | EMU_KT6 |
| Kindle Scribe (2022), Scribe (2024) | 5.20.3 | 4.9.77 | firmware |
| Kindle Paperwhite 6 (12th gen., 2024), Colorsoft (2024) | 5.20.3 | 5.15.41 | firmware |

## Supported, TUN with the bundled module

The kernel has no TUN. The package ships `tun.ko` for one kernel build and
loads it into memory. A module fits only the build it was made for (the text
of `/proc/version`).

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle Paperwhite 4 (10th gen., 2018) | 5.18.1 | 4.1.15 | **device** and **emulator**: TUN with the bundled module |
| Kindle Paperwhite 4 | other versions, e.g. 5.18.1.1.1 | 4.1.15 | EMU_PW4OTHER |
| Kindle 10th gen. (2019) | 5.18.1.1.1 | 4.1.15 | EMU_KT4 |
| Kindle Oasis 2 (9th gen.), Oasis 3 (10th gen.) | 5.16.2.1.1, 5.18.2.1.1 | 4.1.15 | firmware |

On these models, until a module for the firmware's kernel build exists, the
package runs in the mode `userspace` and the app shows the TUN note (see
[compatibility.md](compatibility.md)).

## Maybe, or later

| Model | Why | Source |
| --- | --- | --- |
| Kindle 8th gen. (2016) | EMU_KT3 | EMU_KT3_SRC |
| Kindle Scribe 3, Scribe Colorsoft (2025) | no jailbreak yet; 64-bit kernel 6.6 without TUN (a module would have to be built for arm64) | firmware |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | no jailbreak yet; kernel 5.15.41 with `CONFIG_TUN=y` | firmware |

## Not supported

| Model | Why | Source |
| --- | --- | --- |
| Kindle Paperwhite 2 and 3, Voyage, Kindle 7th gen., Oasis 1 | kernel 3.0.35. Tailscale is written in Go, and Go needs Linux 3.2 or newer. EMU_OLD | EMU_OLD_SRC |
| Kindle Touch, Paperwhite 1, Kindle 4 and older | kernel 2.6, no KPM | firmware |
| Kindle 2, DX | no Wi-Fi | firmware |
