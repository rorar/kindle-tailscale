# Security

**For whom:** You want to know which data is where and what the package does with root permissions.
**What you can do after this:** You can estimate the risks and you know the limits of the package.

## Where which data is

Each person who connects the Kindle to a computer can read the USB storage (`/mnt/us`). For this reason, no keys are there.

| File | Location | Readable over USB | Content |
| --- | --- | --- | --- |
| Package scripts | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | yes | Shell scripts, no secrets |
| Tailscale programs | `/mnt/us/kindle-tailscale/bin/` | yes | official programs from Tailscale |
| `settings.txt` | `/mnt/us/kindle-tailscale/` | yes | Settings, no secrets |
| `auth.key` (only for a short time) | `/mnt/us/kindle-tailscale/` | yes | The key stays there only until the next **Tailscale Start**. |
| `login-url.txt` (only for a short time) | `/mnt/us/kindle-tailscale/` | yes | One-time login link. Deleted after the login and at stop. |
| Device key (`tailscaled.state`) | `/var/local/tailscale/` (permissions 700, root) | no | Identity of the Kindle in the tailnet |
| Logs | `/tmp/kindle-tailscale/` | no | deleted at restart |
| Autostart job (only if turned on) | `/etc/upstart/kindle-tailscale.conf` | no | 15-line start script |

The USB storage uses FAT. FAT does not overwrite deleted files immediately. For this reason, a person can recover a deleted auth key for some time. Use only one-off keys. The method with the login link does not save a key at all.

## What the package does as root

On a jailbroken Kindle, scriptlets run as root. The package uses these permissions for:

- start and stop of tailscaled
- read and write in `/var/local/tailscale` and `/tmp/kindle-tailscale`
- in the mode `tun`: `modprobe tun`, if necessary `mknod /dev/net/tun`, and 2 firewall rules for `tailscale0`, only in RAM
- for the autostart: write and delete `/etc/upstart/kindle-tailscale.conf`

## The system area

KindleModding specifies that package hooks do not write into the system area (rootfs). The package obeys this rule, with exactly one exception:

- **Autostart on** writes the job. This occurs only when you tap it.
- **Autostart off** deletes it.
- **Exception:** The uninstallation (`uninstall.sh`) deletes the job if it exists. An orphaned job in the system area would be worse than this change. Without a job, the uninstallation does not touch the system area. An upgrade does not change the job.

## No background service with root permissions

Other Kindle apps for Tailscale use a web interface. This interface needs a service that runs commands from the interface as root. Such a service accepts commands from each program on the Kindle. This package has no web interface and no such service. It runs only when you tap a scriptlet.

## Check of the downloads

The package downloads the Tailscale programs from `https://pkgs.tailscale.com/stable/`.

- **Pinned version:** The package checks against the SHA-256 in `tailscale.version` in the package.
- **Newer version (update):** The package checks against the `.sha256` file that Tailscale publishes next to the archive. This check protects against damaged downloads. It does not protect against an attacker who controls pkgs.tailscale.com.

The package replaces the programs only after the check is successful.

## Settings from the USB storage

A person can change `settings.txt` over USB, and the scripts run as root. For this reason, the package never runs the file. It reads only `name=value` lines and checks each value against a list of permitted characters. The package replaces invalid values with the default.

## Tailscale SSH

`ssh=on` gives devices in the tailnet a root shell on the Kindle if your tailnet rules permit it. For this reason, the default is `off`. With `on`, use rules with `"action": "check"`, see [tailnet-admins.md](tailnet-admins.md).

## Logs to Tailscale

By default, tailscaled sends diagnostic logs to Tailscale. With `no_logs=on`, you turn this off. Then Tailscale support cannot help with problems.

## Known limits

- A person who holds the Kindle and uses the jailbreak can get to `/var/local/tailscale`. Protect the Kindle like each other device in your tailnet. Remove a lost device immediately in the Tailscale admin console.
- In the mode `userspace`, only programs with a proxy setting go through Tailscale. Other programs use the normal Wi-Fi.

## Report security problems

Do not report security problems in a public issue. Use the private report through "Security → Report a vulnerability" in the repository.
