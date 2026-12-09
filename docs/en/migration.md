# Migration from other Tailscale solutions

**For whom:** You already use Tailscale on the Kindle, with tailscale_kual, qingshan/tailscale, or a KOReader plugin.
**What you can do after this:** You change to kindle-tailscale, and 2 solutions do not interfere with each other.

## Why only one solution can run

All these solutions start their own tailscaled. Most of them use the same proxy port 1055 and stop other tailscaled processes when they start. **Connect** in the app of this package also stops each running tailscaled. For this reason, keep only one solution installed.

## What the package takes over

- **Programs:** The installation takes over `tailscale` and `tailscaled` from these folders if the version agrees with the package version. Then no download is necessary.
  - `/mnt/us/extensions/tailscale/bin/` (tailscale_kual)
  - `/mnt/us/tailscale/bin/` (qingshan/tailscale)
  - `/mnt/us/koreader/plugins/tailscale.koplugin/bin/` (KOReader plugin)
- **Login:** The package uses `/var/local/tailscale/` as the state folder. If your previous login was there, it stays. If not, you log in the Kindle again.

## From tailscale_kual

1. In KUAL, tap "Stop Tailscaled", or restart the Kindle.
2. Install kindle-tailscale as [quickstart.md](quickstart.md) tells you.
3. Over USB, delete the folder `extensions/tailscale` and your own scriptlets for Tailscale from `documents`, together with their `.sdr` folders.
4. If tailscale_kual had its state in `extensions/tailscale/bin/tailscaled.state`: The package does not take over the login. Log in the Kindle again and remove the old device in the Tailscale admin console.

## From qingshan/tailscale

1. Type `;kpm uninstall tailscale` in the search bar. The uninstallation also removes the autostart job of that package.
2. Install kindle-tailscale as [quickstart.md](quickstart.md) tells you.
3. The login of qingshan is in `/mnt/us/tailscale/var/`. The package does not take it over. Log in the Kindle again.
4. Then delete the folder `tailscale` in the USB storage. It contains the old device key.

## From the KOReader plugin

1. In the plugin, select "Disconnect and Stop Service".
2. Delete the folder `koreader/plugins/tailscale.koplugin`.
3. Install kindle-tailscale as [quickstart.md](quickstart.md) tells you.
4. Check the proxy in KOReader. Some plugins use port 1056. This package uses `http://127.0.0.1:1055`.

## Check

1. Open the app **Tailscale**. It must show "Connected".
2. In the Tailscale admin console, make sure that the Kindle is only one time in the list under *Machines*. Remove duplicate entries.
