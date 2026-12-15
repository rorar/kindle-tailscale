# Devices

Which Kindle runs kindle-tailscale, and how. The README has the short list;
this page has the evidence. Each entry says where the statement comes from:

- **device**: tested on a real Kindle.
- **emulator**: tested in the emulator (`tests/emulator/`): Amazon's firmware,
  jailbroken with jb.sh, booted in eink-emulator. The emulator runs the real
  kernel and system, but not the real Wi-Fi. The automatic tests log in to no
  tailnet: "works" means installed with KPM, tailscaled started, state
  `NeedsLogin`, proxy on 127.0.0.1:1055, and in TUN mode `tailscale0` up with
  the firewall rules and the tailnet DNS. One test with a real login was made
  by hand, on Linux 3.0 (see "Experimental").
- **firmware**: read from Amazon's update package (kernel version and
  `CONFIG_TUN`), not run.

TUN mode needs TUN in the kernel or a module for exactly this kernel build.
Without TUN, Tailscale runs in the mode `userspace`: only programs with the
proxy setting (such as KOReader) reach the tailnet.

A jailbreak with KPM is always needed. Which jailbreak works on which
firmware is listed by the KindleModding Jailbreak Wizard; the emulator applies
jb.sh, the payload of the current jailbreaks, without the exploit.

## Supported, TUN in the kernel

The kernel has `CONFIG_TUN=y`. TUN mode works without a module.

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle 11th gen. (2022) | 5.19.2.0.1 | 4.9.77 | **emulator**: install, userspace, TUN (`builtin`), app, uninstall |
| Kindle 11th gen. (2024) | 5.20.3, 5.17.1.0.2 | 4.9.77 | **emulator**: same |
| Kindle Colorsoft (2024) | 5.20.3, 5.18.1 | 5.15.41 | **emulator**: same |
| Kindle Paperwhite 5 (11th gen., 2021) | 5.19.2 | 4.9.77 | **emulator**: same |
| Kindle Paperwhite 6 (12th gen., 2024) | 5.20.3 | 5.15.41 | **emulator**: same |
| Kindle Scribe (2022) | 5.20.3 | 4.9.77 | **emulator**: same |
| Kindle Scribe (2024) | 5.20.3 | 4.9.77 | **emulator**: same |

## Supported, TUN with a module

The kernel has no TUN. The package ships `tun.ko` for one kernel build
(Paperwhite 4, 5.18.1) and loads it into memory if it fits the running kernel:
the same `/proc/version`, or the same vermagic and the same CRCs of the kernel
functions it calls (since 0.9.0). For the other builds the module list of the
release has a module: **Look for a module** in the app downloads it, checks
size and SHA-256, stores it and connects again in TUN mode (see
[compatibility.md](compatibility.md)). Each module is built from Amazon's
firmware package and its GPL source, on GitHub and locally with the same bytes,
and every symbol it imports has the same CRC in the kernel of each firmware it
is listed for. Without a fitting module, the package runs in the mode
`userspace` and the app shows the TUN note.

"Download test" below: the emulator scenario `ts_kmod` (Amazon's firmware,
jailbreak, the app's own download from a copy of the module list), then
`insmod`, TUN mode, a real login at a throwaway Headscale (address from
100.64.0.0/10 on `tailscale0`), and `tailscale ping`, ICMP ping and HTTP over
`tailscale0` to a second node.

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle Paperwhite 4 (10th gen., 2018) | 5.18.1 | 4.1.15 | **device** and **emulator** (KPM 0.2.2 and 0.2.4): TUN with the bundled module, all scenarios |
| Kindle Paperwhite 4 | 5.18.1.1.1 | 4.1.15 | **emulator**: only the build time in `/proc/version` differs; the 5.18.1 module fits by vermagic and CRCs and loads without a download (TUN reason `compatible`, `tailscale0` up) |
| Kindle 10th gen. (2019) | 5.18.1.1.1 | 4.1.15 | **emulator**: the same; the Paperwhite 4 module of 5.18.1 fits its kernel and loads without a download |
| Kindle Paperwhite 4 | 5.13.7 to 5.17.1.0.3 (5.13.7, 5.14.2, 5.15.1, 5.16.2.1.1, 5.16.3, 5.16.9, 5.16.21, 5.17.1, 5.17.1.0.3) | 4.1.15 | **emulator**: download test passed on 5.13.7, 5.16.3 and 5.17.1.0.3 (one module for all nine builds: their kernels have the same CRCs) |
| Kindle 10th gen. (2019) | 5.11.1 | 4.1.15 | **emulator**: download test passed (module of Paperwhite 4 5.10.2: same CRCs) |
| Kindle Paperwhite 4 | 5.10.2, 5.10.3 | 4.1.15 | **firmware**: module from the 5.10.2 source, the kernel's CRCs equal those of Kindle 10th gen. 5.11.1, where the download test passed. The emulator does not boot these versions |
| Kindle Oasis 2 (9th gen.) | 5.16.2.1.1 | 4.1.15 | **emulator**: download test passed |
| Kindle Oasis 3 (10th gen.) | 5.12.1.1, 5.18.2.1.1 | 4.1.15 | **emulator**: download test passed on both (one module each) |

Built, not in the module list, because the emulator cannot run that firmware
(boot loop, or the package cannot be imported): Paperwhite 4 5.10.1.2 and Oasis 2
5.9.2. Their modules match the kernel's own CRC table; they wait for a test.

## Experimental: TUN on Kindle 8 and on Linux 3.0

The same download, for kernels without `CONFIG_MODVERSIONS`: the kernel checks
only the version string of a module, so each module is built from the GPL
source of that very firmware and listed for that `/proc/version` only (Paperwhite
3 5.16.2.1.1 takes the Paperwhite 2 module because its own source gives the
same bytes). Not tested on a device.

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle 8th gen. (2016) | 5.16.2.1.1 | 3.10.53 | **emulator**: download test passed. The kernel has no netfilter: the package sets no firewall rules, TUN works without them |
| Kindle Paperwhite 2, Kindle 7th gen. | 5.12.2.2 (same kernel) | 3.0.35 | **emulator**: download test passed on Paperwhite 2 and on Kindle 7th gen. (after allowing the old kernel, see below) |
| Kindle Paperwhite 3 | 5.16.2.1.1 | 3.0.35 | **emulator**: download test passed |
| Kindle Voyage | 5.13.6 | 3.0.35 | **emulator**: download test passed |
| Kindle Oasis 1 | 5.16.2.1.1 | 3.0.35 | **emulator**: download test passed (the first run failed: under load the app was still busy with Connect and refused the download with 409; the scenario now waits for the job) |

Built, not in the module list (the emulator cannot import or prepare the
package): Kindle 8th gen. 5.8.2.1 and Oasis 1 5.7.4.

## Maybe, or later

| Model | Why | Source |
| --- | --- | --- |
| Kindle Scribe 3, Scribe Colorsoft (2025) | No jailbreak yet. 64-bit kernel 6.6 without TUN: a module would have to be built for arm64 | firmware |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | No jailbreak yet. Kernel 5.15.41 with `CONFIG_TUN=y`. In the emulator (5.20.3), jb.sh 2.2.1 installs KPM on Kindle 2026 and Colorsoft 2026, but `/mnt/us` stays without exec after a restart, so the Tailscale programs cannot run; the emulator does not apply jb.sh to Paperwhite 2026 | firmware, **emulator** (no working jailbreak) |

## Experimental: Linux 3.0

Kernel 3.0.35, below 3.2, the minimum that Go documents. The package installs
the programs with the warning "Experimental: this Kindle has Linux 3.0.
Tailscale is released for Linux 3.2 and newer only. It may run, but it is not
tested." Tailscale starts only after the user allowed it once: in the app
(**Use anyway …**, two steps) or with `launch.sh allow-old-kernel` (setting
`old_kernel=allow`). The kernel has no TUN: proxy mode, and TUN mode with a downloaded module (see above).

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle Paperwhite 2 and 3, Kindle 7th gen., Voyage, Oasis 1 | 5.12.2.2 (Paperwhite 2, Kindle 7), 5.13.6 (Voyage), 5.16.2.1.1 (Paperwhite 3, Oasis 1) | 3.0.35 | **emulator**: tailscaled 1.106.4 runs and reaches `NeedsLogin` with the proxy listening on all five. With 0.9.0 (Paperwhite 3 5.16.2.1.1, Paperwhite 2 5.12.2.2): install with the warning, start refused until allowed, then userspace mode. Tested with a real login (Paperwhite 3, firmware 5.16.2.1.1): connection, book server through the proxy, 12 minutes stable including a Wi-Fi outage. Not tested: a real device, standby, running for hours |

## Not supported

| Model | Why | Source |
| --- | --- | --- |
| Kindle Touch, Paperwhite 1 | Linux 2.6.31, no KPM | firmware |
| Kindle 4, Kindle Keyboard, Kindle 1 | No KPM; kernel not known | – |
| Kindle 2, DX | No Wi-Fi, Linux 2.6.22 | firmware |
