# User guide

**For whom:** You installed kindle-tailscale and you want to know what each entry does and what you can set.
**What you can do after this:** You can use all functions, change settings, and safely turn the autostart on and off.

## The entries in the library

Each entry is a "scriptlet", a small program that the Kindle shows like a book. A tap runs it. The messages appear at the top edge of the screen.

| Entry | What it does | Typical message |
| --- | --- | --- |
| **Tailscale Start** | Starts Tailscale and connects the Kindle to the tailnet. Without a login, it shows a login link. | "Tailscale: Running" |
| **Tailscale Stop** | Stops Tailscale. The login stays saved. | "Tailscale stopped." |
| **Tailscale Status** | Shows the state, Tailscale address, mode, proxy, version, and autostart. | "Tailscale: Running / Address: 100.64.0.1" |
| **Tailscale Taildrop** | Gets the files that you sent to the Kindle with Taildrop. | "Files received." |
| **Tailscale Update** | Downloads the latest Tailscale version and checks it. | "Installed: 1.x.y" |
| **Tailscale Autostart on** | Turns on the start when the Kindle starts. See below. | "Autostart is on." |
| **Tailscale Autostart off** | Turns the autostart off again. | "Autostart is off." |

## Settings

The settings are in the file `kindle-tailscale/settings.txt` in the USB storage. Edit it on a computer with a text editor. Each line has the form `name=value`. Lines that start with `#` are comments. Changes take effect at the next **Tailscale Start**.

| Name | Meaning | Default | Permitted values |
| --- | --- | --- | --- |
| `hostname` | Name of the Kindle in the tailnet | `kindle` | Letters, digits, `-` |
| `mode` | Network mode. `userspace` runs on each Kindle. `tun` needs TUN in the kernel. Without it, `tun` falls back to `userspace`. | `userspace` | `userspace`, `tun` |
| `proxy` | Address of the local proxy. SOCKS5 and HTTP share the port. | `127.0.0.1:1055` | `127.0.0.1:<port>` |
| `ssh` | Tailscale SSH: devices in the tailnet can open a root shell on the Kindle if your tailnet rules permit it. | `off` | `on`, `off` |
| `taildrop_dir` | Folder for Taildrop files | `/mnt/us/documents` | Path below `/mnt/us` |
| `no_logs` | `on`: tailscaled sends no logs to Tailscale. Then Tailscale support cannot help. | `off` | `on`, `off` |
| `lang` | Language of the messages | `en` | `en`, `de` |
| `extra_up_args` | More flags for `tailscale up`, for example `--accept-routes` | empty | Letters, digits, `= . _ , : / -` and spaces |

The package does not use an invalid value. **Tailscale Start** shows a message about it and uses the default.

## KOReader and other programs

In the mode `userspace`, programs can reach the tailnet only through the proxy. In KOReader, go to **Settings → Network → HTTP proxy** and set the address `http://127.0.0.1:1055`.

Through the proxy, addresses with `http://` work. It depends on the KOReader version if `https://` works through the proxy.

## Taildrop

With Taildrop, you send files from other devices in the tailnet to the Kindle.

1. On the phone or computer, send the file to the Kindle with Taildrop.
2. On the Kindle, tap **Tailscale Taildrop**.
3. The file is then in the folder from `taildrop_dir`. The library updates after a short time.

If a file with the same name already exists, the new file gets a changed name.

## Update Tailscale

**With Wi-Fi:** Tap **Tailscale Update**. The package asks pkgs.tailscale.com for the latest version, downloads it, and checks the SHA-256 checksum. The package replaces the old programs only after the check is successful. The old programs stay as `.bak` files. If Tailscale was running before, it starts again after the update.

**Without Wi-Fi:**

1. On the computer, download the file `tailscale_<version>_arm.tgz` from pkgs.tailscale.com. The version must be the version in `tailscale.version` in the package.
2. Copy the file into the folder `kindle-tailscale` in the USB storage.
3. Tap **Tailscale Update**. The package checks the file against the saved checksum.

The update needs approximately 170 MB of free space.

## Autostart

By default, Tailscale starts only when you tap **Tailscale Start**.

> **Caution:** The autostart writes a file into the system area of the Kindle: `/etc/upstart/kindle-tailscale.conf`. KindleModding tells packages not to do this, because an error there can disturb the start of the Kindle. For this reason, the package keeps the file minimal and includes an emergency stop. Turn on the autostart only if you know the recovery methods below.

**Turn on:** Tap **Tailscale Autostart on**. After the next restart, Tailscale starts automatically and connects when Wi-Fi is available.

**Turn off:** Tap **Tailscale Autostart off**. The package deletes the file in the system area.

**Emergency stop:** In the USB storage, in the folder `kindle-tailscale`, create an empty file with the name `NO_AUTOSTART`. Then Tailscale does not start at boot, also when the autostart is on. For more recovery methods, see [troubleshooting.md](troubleshooting.md).

**Battery:** With autostart, tailscaled runs continuously in the background. When the screen is off, the Kindle turns off Wi-Fi. After that, tailscaled connects again automatically. The additional power use is small, but measurable.

## After a firmware update or factory reset

- **Firmware update:** An update can remove the jailbreak. Then no scriptlets run. The login in `/var/local/tailscale` usually stays.
- **Factory reset:** A reset deletes `/var/local` and with it the login. After that, the Kindle logs in as a new device. Remove the old device in the Tailscale admin console.

## Remove

Type `;kpm uninstall kindle-tailscale` in the search bar of the home screen.

- **Removed after this:** scriptlets, Tailscale programs, autostart file.
- **Still there after this:** `settings.txt` and the login in `/var/local/tailscale`. For this reason, a new installation does not need a new login.

To delete the login: Delete the folder `/var/local/tailscale` over SSH and remove the Kindle in the Tailscale admin console.
