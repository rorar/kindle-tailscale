# Troubleshooting

**For whom:** Something does not work as expected.
**What you can do after this:** You find the cause and correct it, or you write a bug report without secret data.

## Symptoms and solutions

| Symptom | Cause | Solution |
| --- | --- | --- |
| The entry **Tailscale** is missing in the library. | The Kindle did not read the folder `documents` again yet. | Go to the home screen and go back. If this does not help: Connect the Kindle with USB and eject it again. |
| The app shows "No connection to the app." | The app server stopped, for example because the app was no longer in front (Tailscale stays connected). Since app kit 3.2 it no longer stops while the app is open, and starts again by itself if it ends; before, the session ended after 30 minutes. | Tap **Reload**: it opens the app again, which starts the server. If that does not help: close the app and open the entry **Tailscale** again. |
| The setup assistant opens at each start of the app. | The assistant opens until you finish or close it. | Tap **Finish** in step 9, or **Close** in step 1. |
| The quick actions do not appear in the library. | The library reads the folder `documents` again only after 1 to 2 minutes. | Wait 2 minutes. In the app, make sure that the button in the row "Quick actions" does not show **Off**. |
| The QR code does not scan. | The camera does not recognize the code, for example because of reflections or too little light. | Type the address below the QR code on the phone or computer, without the gaps, or use **Short link for this Wi-Fi …** (see "Login without a camera" in [user-guide.md](user-guide.md)). The link is also in `kindle-tailscale/login-url.txt`. |
| The short link does not open. | The computer is in another Wi-Fi or subnet (guest network, mobile data), the link expired or was used, the Kindle changed the Wi-Fi, or the path is not `/tslogin` ("Not found"). | Use a device in the same Wi-Fi as the Kindle and tap **New short link**. The card on the Kindle says why the old link ended. |
| "Is this your Tailscale account?" shows an account that is not yours. | Someone else in the Wi-Fi used the login link of the short link first. | Tap **No, sign out**. The Kindle was not connected. Make a new login, best with the QR code or the typed address. |
| A button in the app has a dashed border and does not react. | An action still runs, Tailscale is not connected (**Receive**), the Kindle has an ACL tag (**Receive**), the programs are missing (**Connect**), or the kernel is too old (**Versions**). | Wait until the action is complete. Connect first. Or install the programs, see the row "Tailscale programs are missing". |
| The app shows "The QR code is being made. This takes about 10 seconds …" for a long time. | The Kindle gets the login link from Tailscale and waits up to 20 seconds for it. With a slow Wi-Fi, this takes longer. The app shows this text during each connect until it has a link or shows "Connected", also when the Kindle is already logged in. | Keep the screen on and wait. If the message box shows "No login link. Check Wi-Fi and tap Start again.", check the Wi-Fi and tap **Connect** again. |
| Taildrop: "Not possible: this Kindle has an ACL tag." | Tailscale sends files only between devices of one user. A Kindle with an ACL tag, for example `tag:kindle`, belongs to no user. | No solution is possible with the tag. To use Taildrop, log in the Kindle again without a tag. This gives the Kindle the rights of your user. See "Taildrop and ACL tags" in [user-guide.md](user-guide.md). |
| Taildrop: "No files waiting." | No file arrived within 5 minutes. Or the file went to a different device. | Tap **Receive**. Then send the file again. Choose the Kindle with its device name as the target. |
| The dialog "Device name" shows "Use only letters, digits and "-". The name cannot start or end with "-"." | The name contains a space, a dot, "_", or a letter such as "ä". Or it starts or ends with "-". | Use only the letters a to z and A to Z, digits, and "-" inside the name, for example kindle-anna. |
| "Setting hostname is invalid. Using default: kindle" | The line `hostname` in `settings.txt` breaks the rules for the device name. | Set the name in the app, in the row "Device name". Or correct the line in `settings.txt`, for example `hostname=kindle-anna`. |
| Files from Taildrop do not show in the library. | Since 0.8.0, new installs receive into `/mnt/us/taildrop`. The Kindle library shows only files in `/mnt/us/documents`. | Open the files with KOReader, or in the app, row "Target folder", tap **Change** and choose `/mnt/us/documents` or a folder in it. |
| The folder dialog says "Not possible: the folder must be below /mnt/us …". | The path has one of `\ : * ? " < > |`, a folder name that starts or ends with a dot or a space, or it is not below `/mnt/us` (also through a link). Spaces and umlauts are fine since 0.9.1. | Choose a folder with **Choose a folder …**, or rename it there. |
| "Another action is still running." | The app runs only one action at a time. | Wait until the message box shows the result. Then tap again. |
| "Tailscale programs are missing" | The download during the installation failed. | In the app, tap **Versions** and then "Update to". In the setup assistant, **Update** in step 3 also works. Without Wi-Fi: see "Versions and updates" in [user-guide.md](user-guide.md). |
| The versions dialog shows no button "Update to". | The newest version is already installed. Or there is no Wi-Fi, and the list of versions is empty. | If the dialog shows "This is the newest version.", nothing is necessary. Without Wi-Fi: Turn on Wi-Fi, or use the method "Without Wi-Fi" in [user-guide.md](user-guide.md). |
| "Download failed. Check Wi-Fi." | No Wi-Fi, or pkgs.tailscale.com is not reachable. | Turn on Wi-Fi, keep the screen on, try again. If this does not help, use the offline method. |
| "Checksum wrong" | The file is damaged or it is not the expected version. | Delete the file and download it again. The package did not change anything. |
| "Not enough free space" | Less than 170 MB free in the USB storage. | Delete books or old files. |
| "Tailscale 1.x.y did not work. Back to" an older version | The new programs did not start, or the new version did not reach "Connected" within 45 seconds. The package put the version before back. This also occurs during the automatic update. Then the message is only in the update log. | Nothing is necessary. Tailscale runs with the old version. Look at the update log at the bottom of the versions dialog. Try the update again later. |
| "Tailscale 1.x.y did not work, and no older version is kept." | Like above, but no kept version was there to go back to. | Open the versions dialog. Tap "Update to", or tap a version with "download about 33 MB". |
| "Automatic update is paused, so this version stays." | You went back to an older version. The package set `auto_update=off`, so that the weekly check does not undo your choice. | Nothing is necessary. To get updates again, tap **Weekly** in the versions dialog. |
| "An update is already running." | An update from the app, from **Tailscale Update**, or from the automatic update still runs. | Wait until the update is complete. Look at the update log in the versions dialog. Then try again. |
| "Close KOReader first" | KOReader runs. KOReader writes its settings when it closes. It would overwrite the change. | Close KOReader. Then tap **On** or **Off** in the row "Proxy in KOReader" again. |
| "KOReader settings could not be changed. Nothing was changed." | The package cannot read `koreader/settings.reader.lua`, the KOReader serializer `frontend/dump.lua` is missing, or the check of the new file failed. | Open KOReader and close it again, so that KOReader writes its settings file again. Then try again. The reason is in `/tmp/kindle-tailscale/kindle-tailscale.log`, in a line that starts with "koreader-proxy:". |
| "Could not back up the KOReader settings. Nothing was changed." | The package cannot write into `kindle-tailscale/koreader-backup/`, for example because the USB storage is full. | Delete books or old files. Then try again. |
| "There are no old KOReader values to put back." | The file `proxy.prev` is missing. The package did not enter the proxy, or it already put the old values back. | Change the proxy in KOReader by hand, under **Settings → Network → HTTP proxy**. |
| Step 6 of the setup assistant shows "The server does not answer". | Tailscale is not connected. The step then also shows "Connect first (step Log in)." | Go back to step 4 and tap **Connect**. |
| Step 6 of the setup assistant shows "The server does not answer". | Your tailnet rules do not permit the Kindle to reach the server or its port. | Check the tailnet rules, see [tailnet-admins.md](tailnet-admins.md). |
| Step 6 of the setup assistant shows "The server does not answer". | The address is wrong, for example `http` instead of `https`, a wrong port, or a wrong device name. "HTTP 000" means: no answer within 15 seconds. | Use the same address as on a computer in the tailnet, with the port. Use the MagicDNS name or the `100.` address of the server. |
| A text in the app or a message on the screen is in English, although a different language is set. | The language file has no text for this message. Then the app and the scripts show the English text. | Add the missing line to the language file, see "Languages" in [development.md](development.md). `tests/check-i18n.sh` lists the missing lines. |
| "Experimental: this Kindle has Linux 3.0. …" and **Connect** does not react | Linux 3.0 (Paperwhite 2 and 3, Kindle 7th gen., Voyage, Oasis 1) is below 3.2, the minimum of Go. Tailscale starts only after you allow it. | In the app, tap **Use anyway …** and then **Allow**. Or run `/var/local/kmc/bin/kpm launch kindle-tailscale allow-old-kernel`. It ran in the emulator with a real login for 12 minutes, not on a real device; see [compatibility.md](compatibility.md). |
| "This Kindle has Linux 2.6 – Tailscale needs at least 3.2." | Linux older than 3.0 (Kindle Touch, Paperwhite 1). | No solution is possible. |
| A quick action tile such as **Tailscale Start** does not finish: the text at the top stays, the library does not come back. | Up to 0.8.0: in TUN mode, the DNS keeper kept the output of the tile open while it ran. | Update to 0.9.0. The keeper now starts detached from the tile. |
| The settings show "No tun module fits this firmware. Proxy mode." | The kernel has no TUN, and no module of the package (or from **Look for a module**) has the kernel version, options and function checksums of this kernel. | Tap **Look for a module** in the note, or write a device report, see [compatibility.md](compatibility.md). With your own `tun.ko`: choose it under **Settings > Advanced**. |
| **Use this module** says "Not possible: built for another kernel" or "… the checksums of the kernel functions differ". | The file was built for another kernel or another build of this kernel. The kernel would refuse it. | Build `tun.ko` from the GPL source of exactly your firmware, see [development.md](development.md). |
| "Modules are turned off (Settings > Advanced: do not use tun.ko)." | `tun_module=off`. | Choose **Automatic** under **Settings > Advanced**. |
| "This Kindle has TUN itself. No module is needed or downloaded." | The kernel has TUN, or the system has its own tun module. **Look for a module** downloads nothing then. | Nothing is necessary. Choose **Automatic** or **TUN** as network mode. |
| After a jailbreak with jb.sh 2.6.0 over SSH, KPM does not work or packages do not install. | A login over SSH can have `umask 077`. jb.sh then created `/var/local/kmc` with the rights 700 (seen in the emulator). | Run jb.sh with `umask 022`, or correct the rights of `/var/local/kmc`. |
| "programs on USB storage cannot run" | The hotfix of the jailbreak is missing. | Set up the jailbreak fully as the guide tells you. |
| The login link does not work anymore. | Links are valid only one time and they expire. | In the app, tap **Disconnect** and then **Connect**. The app shows a new QR code. |
| The app shows "Waiting for approval". | Your tailnet requires that an admin approves new devices. | Approve the Kindle in the Tailscale admin console under *Machines*. |
| "Auth key was not accepted." | The key is expired, already used, or copied incorrectly. | Create a new key, save it as `kindle-tailscale/auth.key`. In the app, tap **Disconnect** and then **Connect**. |
| "Not connected yet" | No Wi-Fi, or the connection needs more time. | Keep the screen on, wait 1 minute, look at the state in the app. |
| KOReader cannot reach the server. | The proxy is not set in KOReader, or your tailnet rules block the port. | In the app, set "Proxy in KOReader" to **On**. Check the tailnet rules, see [tailnet-admins.md](tailnet-admins.md). |
| The connection stops when the screen goes off. | In standby, the Kindle turns off Wi-Fi. | This is normal. After the Kindle wakes up, Tailscale connects again. |
| A different Tailscale program does not run anymore. | Only one tailscaled can run. **Connect** and **Tailscale Start** stop the others. | See [migration.md](migration.md). |
| SSH through Tailscale does not work. | `ssh` is `off`, or your tailnet rules do not permit it. | In the app, set "Tailscale SSH" to **On**, or set `ssh=on` in `settings.txt`. Check the rules. |
| The app shows "Mode: userspace", although `mode=auto` is set. | The kernel has no TUN, and no module fits this kernel. Or the module did not load. Then `/tmp/kindle-tailscale/kindle-tailscale.log` has a line with "tun.ko checksum wrong", "does not fit this kernel" or "insmod failed" with the message of the kernel. Or **Settings > Advanced** is set to "Do not use tun.ko". The settings say it in the line "Now: …". | Tailscale works, but only programs with the proxy setting reach the tailnet. The app shows a note: tap **Look for a module**, or **Write device report** and send the report as an issue, see "Your Kindle has no TUN and no bundled module" in [compatibility.md](compatibility.md). |
| **Look for a module** says "The module list could not be loaded from …". | No Wi-Fi, or the address has no list: the GitHub project is not public yet, or the release of this version has no `kmod-index.json` (HTTP 404 or 401). | Check the Wi-Fi. Otherwise write a device report. With a list on USB storage, set `kmod_url=file:///mnt/us/<folder>`. |
| "The downloaded module has a wrong size or checksum." | The download was broken or changed. Nothing was stored or loaded. | Tap **Look for a module** again. If it stays, open an issue. |
| Tailnet names, for example bookserver, do not resolve in other programs. | The mode is `userspace`. Or `tun_dns` is `off`. Or the Kindle connected to the Wi-Fi again and wrote its DNS file again. | Check the mode in the app. Set `tun_dns=on`, then tap **Disconnect** and **Connect**. After a Wi-Fi reconnect, wait 30 seconds. Then the package has put the resolver of Tailscale back. |
| The Kindle froze after **Connect**. | The bundled kernel module does not fit the kernel. | Restart the Kindle. The module is only in the memory, so the restart removes it. Set `mode=userspace` in `settings.txt` over USB. Then send a device report, see [compatibility.md](compatibility.md). If the autostart is on and the Kindle freezes again after the restart, use the recovery methods below. |

## The Kindle does not start correctly after you turned on the autostart

Try the recovery methods in this sequence:

1. **Emergency stop:** Connect the Kindle with USB. In the folder `kindle-tailscale`, create an empty file `NO_AUTOSTART`. Restart the Kindle. Then open the app **Tailscale** and set "Autostart" to **Off**. With quick actions, **Tailscale Autostart off** also works.
2. **Emergency script of the jailbreak:** In the main folder of the USB storage, create a file `emergency.sh` with this content and restart the Kindle. The jailbreak hotfix runs it at boot.
   ```sh
   #!/bin/sh
   mntroot rw
   rm -f /etc/upstart/kindle-tailscale.conf
   mntroot ro
   ```
   Then delete `emergency.sh` again.
3. **SSH:** If SSH works over USB or Wi-Fi, run the same 3 commands there.

## Logs

These logs are in the RAM. They are deleted at restart:

- `/tmp/kindle-tailscale/kindle-tailscale.log`: actions of the package, also when the app opens and closes, and errors of the KOReader proxy
- `/tmp/kindle-tailscale/tailscaled.log`: messages from tailscaled
- `/tmp/kindle-tailscale/job.out`: messages of the last action from the app

This log stays after a restart:

- `/var/local/tailscale/update.log`: each change of version, with the result. The versions dialog shows its last 5 lines.

Read them over SSH, for example with `cat /tmp/kindle-tailscale/tailscaled.log`.

## Write a bug report

Give this data:

- Kindle model and firmware version (Settings → Device Options → Device Info)
- output of `uname -r`
- version of the package (footer of the app) and of Tailscale (row "Tailscale programs" in the app)
- for problems with the KOReader proxy: the KOReader version
- the exact message on the screen
- the last 30 lines of the logs

**Never** share these items: the content of `/var/local/tailscale`, auth keys, login links, QR codes, the content of `session.js`, the serial number of the Kindle, the files in `kindle-tailscale/koreader-backup`. These files are copies of the KOReader settings and can contain the passwords of your OPDS catalogs. Replace Tailscale addresses and device names with placeholders such as `100.64.0.1` and `kindle`.
