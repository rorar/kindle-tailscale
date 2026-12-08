# Troubleshooting

**For whom:** Something does not work as expected.
**What you can do after this:** You find the cause and correct it, or you write a bug report without secret data.

## Symptoms and solutions

| Symptom | Cause | Solution |
| --- | --- | --- |
| The Tailscale entries are missing in the library. | The Kindle did not read the folder `documents` again yet. | Go to the home screen and go back. If this does not help: Connect the Kindle with USB and eject it again. |
| "Tailscale programs are missing" | The download during the installation failed. | Tap **Tailscale Update**. Without Wi-Fi: see "Update Tailscale" in [user-guide.md](user-guide.md). |
| "Download failed. Check Wi-Fi." | No Wi-Fi, or pkgs.tailscale.com is not reachable. | Turn on Wi-Fi, keep the screen on, try again. If this does not help, use the offline method. |
| "Checksum wrong" | The file is damaged or it is not the expected version. | Delete the file and download it again. The package did not change anything. |
| "Not enough free space" | Less than 170 MB free in the USB storage. | Delete books or old files. |
| "Kernel … is too old" | The Kindle has a Linux version older than 3.2. Tailscale does not run on it. | No solution is possible. See [compatibility.md](compatibility.md). |
| "programs on USB storage cannot run" | The hotfix of the jailbreak is missing. | Set up the jailbreak fully as the guide tells you. |
| The login link does not work anymore. | Links are valid only one time and they expire. | Tap **Tailscale Start** again. |
| "Auth key was not accepted." | The key is expired, already used, or copied incorrectly. | Create a new key, save it as `kindle-tailscale/auth.key`, tap **Tailscale Start**. |
| "Not connected yet" | No Wi-Fi, or the connection needs more time. | Keep the screen on, wait 1 minute, tap **Tailscale Status**. |
| KOReader cannot reach the server. | The proxy is not set in KOReader, or your tailnet rules block the port. | Turn on the proxy `http://127.0.0.1:1055` in KOReader. Check the tailnet rules, see [tailnet-admins.md](tailnet-admins.md). |
| The connection stops when the screen goes off. | In standby, the Kindle turns off Wi-Fi. | This is normal. After the Kindle wakes up, Tailscale connects again. |
| A different Tailscale program does not run anymore. | Only one tailscaled can run. **Tailscale Start** stops the others. | See [migration.md](migration.md). |
| SSH through Tailscale does not work. | `ssh` is `off`, or your tailnet rules do not permit it. | Set `ssh=on` in `settings.txt`, check the rules. |

## The Kindle does not start correctly after you turned on the autostart

Try the recovery methods in this sequence:

1. **Emergency stop:** Connect the Kindle with USB. In the folder `kindle-tailscale`, create an empty file `NO_AUTOSTART`. Restart the Kindle. Then tap **Tailscale Autostart off**.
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

The logs are in the RAM. They are deleted at restart:

- `/tmp/kindle-tailscale/kindle-tailscale.log`: actions of the package
- `/tmp/kindle-tailscale/tailscaled.log`: messages from tailscaled

Read them over SSH, for example with `cat /tmp/kindle-tailscale/tailscaled.log`.

## Write a bug report

Give this data:

- Kindle model and firmware version (Settings → Device Options → Device Info)
- output of `uname -r`
- version of the package and of Tailscale (**Tailscale Status**)
- the exact message on the screen
- the last 30 lines of the logs

**Never** share these items: the content of `/var/local/tailscale`, auth keys, login links, the serial number of the Kindle. Replace Tailscale addresses and device names with placeholders such as `100.64.0.1` and `kindle`.
