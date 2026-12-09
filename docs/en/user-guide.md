# User guide

**For whom:** You installed kindle-tailscale and you want to know what each element of the app does and what you can set.
**What you can do after this:** You can use all functions, change settings, and safely turn the autostart on and off.

## The app Tailscale

In the library, tap the entry **Tailscale**. After a few seconds, the Kindle shows the app. On a Kindle Paperwhite 4, this takes approximately 4 seconds.

The app gets the state every 10 seconds. During an action or a login, it gets the state every 2.5 seconds. You do not have to reload anything.

To close the app, tap the close button in the title bar or go to the home screen.

| Element | What it shows or does |
| --- | --- |
| State with dot | A filled dot with "Connected": The Kindle is in the tailnet. An empty dot with "Off", "Starting …", "Login needed", "Waiting for approval", or "Stopping …": The Kindle is not in the tailnet. |
| Details below the state | "Address": Tailscale address, for example `100.64.0.1`. "Device": the name from `hostname`. "Mode" and "Proxy for KOReader": only when Tailscale runs. Also a note if the kernel is too old or the Tailscale programs are missing. |
| QR code and link | Appears only when a login is necessary. Scan the QR code with your phone. Below it is the same link as text. |
| **Connect** / **Disconnect** | Starts Tailscale and connects the Kindle to the tailnet, or stops Tailscale. The login stays saved when you disconnect. During an action, the button shows "Please wait …". |
| Message box | During an action: the name of the action and the last 4 lines of its messages. After it: the result, for example "Files received." |
| Taildrop, button **Receive** | Gets the files that you sent to the Kindle with Taildrop. Works only when the app shows "Connected". |
| Tailscale programs, button **Update** | Shows the installed Tailscale version or "Not installed". The button downloads the latest version and checks it. |
| Autostart, **Off** / **On** | Turns the start when the Kindle starts on or off. **On** needs a second tap within 10 seconds. See "Autostart" below. |
| Quick actions, **Off** / **On** | Shows or hides the 7 single entries in the library. See "Quick actions" below. |
| Tailscale SSH, **Off** / **On** | Sets `ssh`. If Tailscale runs, the app connects again, so that the setting takes effect. |
| Language, **Deutsch** / **English** | Sets `lang`. Takes effect immediately for the app and for the messages on the screen. |
| Footer | Version of the package, for example "kindle-tailscale 0.2.2". |

A button with a dashed border does not react. This occurs when an action still runs, when Tailscale is not connected (**Receive**), or when the programs are missing (**Connect**). Only one action runs at a time. If you tap a second action during this time, the app shows "Another action is still running."

## Quick actions

Quick actions are 7 single entries in the library. Each entry does the same as a button of the app, without opening the app. A tap runs it. The messages appear at the top edge of the screen.

By default, the quick actions are off. Then the library shows only the entry **Tailscale**.

| Entry | What it does | In the app | Typical message |
| --- | --- | --- | --- |
| **Tailscale Start** | Starts Tailscale and connects the Kindle to the tailnet. Without a login, it shows a login link. | **Connect** | "Tailscale: Running" |
| **Tailscale Stop** | Stops Tailscale. The login stays saved. | **Disconnect** | "Tailscale stopped." |
| **Tailscale Status** | Shows the state, Tailscale address, mode, proxy, version, and autostart. | State and details | "Tailscale: Running / Address: 100.64.0.1" |
| **Tailscale Taildrop** | Gets the files that you sent to the Kindle with Taildrop. | **Receive** | "Files received." |
| **Tailscale Update** | Downloads the latest Tailscale version and checks it. | **Update** | "Installed: 1.x.y" |
| **Tailscale Autostart on** | Turns on the start when the Kindle starts. Does not ask for confirmation. | Autostart **On** | "Autostart is on." |
| **Tailscale Autostart off** | Turns the autostart off again. | Autostart **Off** | "Autostart is off." |

**Show:**

1. Open the app **Tailscale**.
2. In the row "Quick actions", tap **On**.
3. Wait 1 to 2 minutes. During this time, the Kindle reads the folder `documents` again. Then the library shows the 7 entries.

**Hide:** In the row "Quick actions", tap **Off**. After 1 to 2 minutes, the 7 entries are no longer in the library.

On a Kindle Paperwhite 4, showing the entries took approximately 100 seconds and hiding them took 40 to 60 seconds.

The switch saves the setting `quick_actions` in `settings.txt`. Over SSH, use `/var/local/kmc/bin/kpm launch kindle-tailscale quick-on` or `quick-off`. If you change `quick_actions` manually in `settings.txt`, the change takes effect only at the next upgrade of the package.

## Settings

The settings are in the file `kindle-tailscale/settings.txt` in the USB storage. You change 3 of them directly in the app: `lang`, `ssh`, and `quick_actions`. Edit the others on a computer with a text editor. Each line has the form `name=value`. Lines that start with `#` are comments. Changes in the file take effect at the next connect.

| Name | Meaning | Default | Permitted values |
| --- | --- | --- | --- |
| `hostname` | Name of the Kindle in the tailnet | `kindle` | Letters, digits, `-` |
| `mode` | Network mode. `userspace` runs on each Kindle. `tun` needs TUN in the kernel. Without it, `tun` falls back to `userspace`. | `userspace` | `userspace`, `tun` |
| `proxy` | Address of the local proxy. SOCKS5 and HTTP share the port. | `127.0.0.1:1055` | `127.0.0.1:<port>` |
| `ssh` | Tailscale SSH: devices in the tailnet can open a root shell on the Kindle if your tailnet rules permit it. Switch in the app. | `off` | `on`, `off` |
| `taildrop_dir` | Folder for Taildrop files | `/mnt/us/documents` | Path below `/mnt/us` |
| `no_logs` | `on`: tailscaled sends no logs to Tailscale. Then Tailscale support cannot help. | `off` | `on`, `off` |
| `lang` | Language of the app and of the messages. Switch in the app. | `en` | `en`, `de` |
| `quick_actions` | `on`: The library shows the 7 single entries. `off`: The library shows only the entry **Tailscale**. Switch in the app. | `off` | `on`, `off` |
| `extra_up_args` | More flags for `tailscale up`, for example `--accept-routes` | empty | Letters, digits, `= . _ , : / -` and spaces |

The package does not use an invalid value. It uses the default and writes a line to the log. **Tailscale Start** also shows a message about the value on the screen.

## KOReader and other programs

In the mode `userspace`, programs can reach the tailnet only through the proxy. In KOReader, go to **Settings → Network → HTTP proxy** and set the address `http://127.0.0.1:1055`.

Through the proxy, addresses with `http://` work. It depends on the KOReader version if `https://` works through the proxy.

## Taildrop

With Taildrop, you send files from other devices in the tailnet to the Kindle.

1. On the phone or computer, send the file to the Kindle with Taildrop.
2. On the Kindle, open the app **Tailscale**.
3. In the row "Taildrop", tap **Receive**.
4. The file is then in the folder from `taildrop_dir`. The library updates after a short time.

With quick actions, you can do this without the app: Tap **Tailscale Taildrop**.

If a file with the same name already exists, the new file gets a changed name.

## Update Tailscale

**With Wi-Fi:** Open the app **Tailscale** and, in the row "Tailscale programs", tap **Update**. With quick actions, **Tailscale Update** also works. The package asks pkgs.tailscale.com for the latest version, downloads it, and checks the SHA-256 checksum. The package replaces the old programs only after the check is successful. The old programs stay as `.bak` files. If Tailscale was running before, it starts again after the update.

**Without Wi-Fi:**

1. On the computer, download the file `tailscale_<version>_arm.tgz` from pkgs.tailscale.com. The version must be the version in `tailscale.version` in the package.
2. Copy the file into the folder `kindle-tailscale` in the USB storage.
3. Open the app **Tailscale** and tap **Update**. The package checks the file against the saved checksum.

The update needs approximately 170 MB of free space.

**Upgrade of the package:** An upgrade of kindle-tailscale with KPM keeps the programs, the settings, and the login. If Tailscale was running before the upgrade, the upgrade starts it again.

## Autostart

By default, Tailscale starts only when you tap **Connect** in the app.

> **Caution:** The autostart writes a file into the system area of the Kindle: `/etc/upstart/kindle-tailscale.conf`. KindleModding tells packages not to do this, because an error there can disturb the start of the Kindle. For this reason, the package keeps the file minimal and includes an emergency stop. Turn on the autostart only if you know the recovery methods below.

**Turn on:**

1. Open the app **Tailscale**.
2. In the row "Autostart", tap **On**. The text below changes to "Writes to the system area. Tap On again to confirm."
3. Within 10 seconds, tap **On** again.

After the next restart, Tailscale starts automatically and connects when Wi-Fi is available. With quick actions, **Tailscale Autostart on** also works. This entry does not ask for confirmation.

**Turn off:** In the row "Autostart", tap **Off**, or tap **Tailscale Autostart off**. The package deletes the file in the system area.

**Emergency stop:** In the USB storage, in the folder `kindle-tailscale`, create an empty file with the name `NO_AUTOSTART`. Then Tailscale does not start at boot, also when the autostart is on. For more recovery methods, see [troubleshooting.md](troubleshooting.md).

**Battery:** With autostart, tailscaled runs continuously in the background. When the screen is off, the Kindle turns off Wi-Fi. After that, tailscaled connects again automatically. The additional power use is small, but measurable.

## After a firmware update or factory reset

- **Firmware update:** An update can remove the jailbreak. Then no scriptlets run, so the app does not run either. The login in `/var/local/tailscale` usually stays. If only the app is missing after the update, tap the entry **Tailscale**. It registers the app page again each time it opens.
- **Factory reset:** A reset deletes `/var/local` and with it the login and the app page. After that, the Kindle logs in as a new device. Remove the old device in the Tailscale admin console.

## Remove

Type `;kpm uninstall kindle-tailscale` in the search bar of the home screen.

- **Removed after this:** the entry **Tailscale**, the quick actions, the app page and its registration, the Tailscale programs, the autostart file.
- **Still there after this:** `settings.txt` and the login in `/var/local/tailscale`. For this reason, a new installation does not need a new login.

To delete the login: Delete the folder `/var/local/tailscale` over SSH and remove the Kindle in the Tailscale admin console.
