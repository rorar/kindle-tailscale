# Architecture

**For whom:** Developers and contributors.
**What you can do after this:** You understand how the parts work together, and you know why the package has this design.

## Sequence of a tap

```text
Tap on "Tailscale Start" (documents/kts-start.sh)
  → sh_integration_launcher (jailbreak) runs the scriptlet as root
    stdout and stderr go to fbink, which shows them on the screen
  → /var/local/kmc/bin/kpm launch kindle-tailscale start 2>/dev/null
  → KPM runs launch.sh in the package folder
  → launch.sh loads lib.sh and calls do_start
  → tailscaled continues to run in the background, with output in /tmp/kindle-tailscale
```

No part runs continuously, except tailscaled itself.

## Files of the package

| File | Task |
| --- | --- |
| `manifest.json` | KPM metadata: ID, version, platforms |
| `install.sh` | KPM hook after unpacking. Creates folders, copies scriptlets, installs the Tailscale programs. Always ends with 0. |
| `uninstall.sh` | KPM hook before deletion. With `upgrade`, everything stays except the package folder. Without `upgrade`, it removes scriptlets, programs, and the autostart job. Always ends with 0. |
| `launch.sh` | All actions: `start`, `stop`, `status`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `autostart-run` |
| `lib.sh` | Paths, settings, checks, downloads, helper functions |
| `tailscale.version` | Pinned Tailscale version with SHA-256 |
| `settings.default` | Template for `settings.txt` |
| `scriptlets/kts-*.sh` | Library entries, one for each action |

## Storage on the Kindle

| What | Where | Reason |
| --- | --- | --- |
| Package | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | specified by KPM |
| Programs | `/mnt/us/kindle-tailscale/bin/` | Approximately 70 MB, too large for `/var/local`. They stay during an upgrade. |
| Settings | `/mnt/us/kindle-tailscale/settings.txt` | can be edited over USB |
| State | `/var/local/tailscale/` | not readable over USB, stays after restarts |
| Logs, PID, mode | `/tmp/kindle-tailscale/` | tmpfs, so that `/var/local` does not become full |
| Autostart job | `/etc/upstart/kindle-tailscale.conf` | only after "Autostart on" |

## Mode selection

- `mode=userspace` (default): `tailscaled -tun userspace-networking` with SOCKS5 and HTTP proxy on the same address.
- `mode=tun`: `modprobe tun`, check or create the device node, set firewall rules for `tailscale0`, start tailscaled without `-tun`. If tailscaled does not run after 3 seconds, the start uses `userspace`.

The proxy runs in both modes. Thus the KOReader setting stays the same on all devices.

## Lifecycle with KPM

| Event | KPM calls | Effect |
| --- | --- | --- |
| Installation | `install.sh` | Folders, scriptlets, programs |
| Upgrade (`kpm install` with a higher version) | `uninstall.sh upgrade`, delete the package folder, unpack, `install.sh upgrade` | Programs, settings, state, and autostart stay. |
| `install.sh` ends with an error | `uninstall.sh` **without** `upgrade`, then delete the package | For this reason, `install.sh` always ends with 0. |
| Uninstallation | `uninstall.sh`, then delete the package folder | Scriptlets, programs, and autostart job are removed. Settings and state stay. |
| After installation and uninstallation | `lipc-set-prop com.lab126.scanner doFullScan 1` | The library reads its content again. |

## Why no web interface

qingshan/tailscale shows a web interface (WAF). A WAF cannot run shell commands. For this reason, it needs a LIPC service that accepts commands as root, from each program on the Kindle. qingshan starts this service with its own job in the system area. This package does not have the interface. Thus it needs neither the service nor the job.

## Why not tailscale_kual

tailscale_kual needs KUAL. KUAL does not run with modern jailbreaks from firmware 5.19.4. Also, tailscale_kual puts the device key into the USB storage. This package takes over the start logic of tailscale_kual (MIT license) and changes the storage locations.

## Output on the screen

The launcher sends stdout and stderr to fbink. For this reason, the scripts write only with `echo`. The scriptlets discard stderr of `kpm`, because KPM writes header lines there. Background processes get `</dev/null >file 2>&1`. If not, fbink does not get an end of file, and the scriptlet does not end.
