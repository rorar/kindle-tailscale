# Devices

**Draft.** Which Kindle runs kindle-tailscale, and how. Each entry says where
the statement comes from:

- **device**: tested on a real Kindle.
- **emulator**: tested in the emulator (`tests/emulator/`): Amazon's firmware,
  jailbroken with jb.sh, booted in eink-emulator. The emulator runs the real
  kernel and system, but not the real Wi-Fi, so nobody logged in to a tailnet
  there. "Works" means: installed with KPM, tailscaled started, state
  `NeedsLogin`, proxy on 127.0.0.1:1055, and in TUN mode `tailscale0` up with
  the firewall rules and the tailnet DNS.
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

## Supported, TUN with the bundled module

The kernel has no TUN. The package ships `tun.ko` for one kernel build and
loads it into memory. Today the package finds a module only by the exact text
of `/proc/version`. Without a matching module, the package runs in the mode
`userspace` and the app shows the TUN note (see
[compatibility.md](compatibility.md)).

| Model | Firmware | Kernel | Source |
| --- | --- | --- | --- |
| Kindle Paperwhite 4 (10th gen., 2018) | 5.18.1 | 4.1.15 | **device** and **emulator** (KPM 0.2.2 and 0.2.4): TUN with the bundled module, all scenarios |
| Kindle Paperwhite 4 | 5.18.1.1.1 | 4.1.15 | **emulator**: userspace works; TUN `no_match` (other build date), so proxy mode. The 5.18.1 module loaded by hand works here: TUN mode, `tailscale0` up |
| Kindle Paperwhite 4 | 5.16.2.1.1, 5.16.3 | 4.1.15 | **emulator**: userspace works; TUN `no_match`. The 5.18.1 module is refused ("disagrees about version of symbol module_layout") |
| Kindle 10th gen. (2019) | 5.18.1.1.1, 5.11.1 | 4.1.15 | **emulator**: userspace works; TUN `no_match`, so proxy mode. On 5.18.1.1.1 the Paperwhite 4 module of 5.18.1 loaded by hand works (TUN mode, `tailscale0` up); on 5.11.1 it is refused |
| Kindle Oasis 2 (9th gen.) | 5.16.2.1.1 | 4.1.15 | **emulator**: userspace works; TUN `no_match`, so proxy mode |
| Kindle Oasis 3 (10th gen.) | 5.18.2.1.1, 5.12.1.1 | 4.1.15 | **emulator**: same; the 5.18.1 module is refused |

## Maybe, or later

| Model | Why | Source |
| --- | --- | --- |
| Kindle 8th gen. (2016) | Kernel 3.10.53 without TUN and without netfilter. Userspace works; TUN would need a `tun.ko` built for 3.10.53 (the 4.1.15 module is refused: wrong version magic) | **emulator** (5.16.2.1.1) |
| Kindle Scribe 3, Scribe Colorsoft (2025) | No jailbreak yet. 64-bit kernel 6.6 without TUN: a module would have to be built for arm64 | firmware |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | No jailbreak yet. Kernel 5.15.41 with `CONFIG_TUN=y`. In the emulator (5.20.3), jb.sh 2.2.1 installs KPM on Kindle 2026 and Colorsoft 2026, but `/mnt/us` stays without exec after a restart, so the Tailscale programs cannot run; the emulator does not apply jb.sh to Paperwhite 2026 | firmware, **emulator** (no working jailbreak) |

## Not supported

| Model | Why | Source |
| --- | --- | --- |
| Kindle Paperwhite 2 and 3, Voyage, Kindle 7th gen., Oasis 1 | Kernel 3.0.35. Tailscale is written in Go, and Go documents Linux 3.2 as its minimum. The package refuses to install the programs and to start (install.sh and `launch.sh start` say so). In the emulator, tailscaled 1.106.4 started by hand anyway and reached `NeedsLogin` with the proxy listening; whether a connection works was not tested | **emulator** (Paperwhite 2 and Kindle 7 5.12.2.2, Voyage 5.13.6, Paperwhite 3 and Oasis 1 5.16.2.1.1) |
| Kindle Touch, Paperwhite 1, Kindle 4 and older | Kernel 2.6, no KPM | firmware |
| Kindle 2, DX | No Wi-Fi | firmware |
