# Quick start

**For whom:** You have a jailbroken Kindle and you have never used a terminal.
**What you can do after this:** Your Kindle is in your Tailscale network. Through it, KOReader can reach your book servers, also when you travel.

Tailscale connects your devices into a private network, the "tailnet". Each device gets a fixed address, in any Wi-Fi network.

This guide has 12 steps and takes approximately 20 minutes.

## Requirements

Before you start, check these items:

- [ ] The Kindle has a modern jailbreak with KPM, for example from the guide on kindlemodding.org. Then the library contains entries that end in `.sh`, for example "Jobman".
- [ ] The Kindle is connected to Wi-Fi.
- [ ] You have a Tailscale account. A free account is sufficient.
- [ ] You have a computer and a USB cable for the Kindle.

For the Kindle models that work, see [compatibility.md](compatibility.md).

## Get the package

Download the latest release. You need 2 parts:

- the folder `kindle-tailscale-repo` with the files `manifest.v2.json` and `kindle-tailscale_<version>.kpkg`
- the file `kts-install.sh`

## Install

1. Connect the Kindle to the computer with USB.
2. Copy the folder `kindle-tailscale-repo` into the folder `documents` on the Kindle.
3. Copy the file `kts-install.sh` into the folder `documents` too.
4. Eject the Kindle on the computer and disconnect the cable.
5. Open the library. Tap **Tailscale Install**.
   The Kindle shows text at the top edge. At the end, it shows "Tailscale … is ready" or a note about "Tailscale Update".
6. If the note about "Tailscale Update" appears: Tap **Tailscale Update**. The Kindle then downloads approximately 33 MB.

The library now shows 7 new entries that start with "Tailscale". If they are missing: Go to the home screen one time and then go back.

## Log in

You have 2 methods. The method with the link is easier.

**Method A, with link:**

7. Tap **Tailscale Start**.
8. The Kindle shows a link that starts with `https://login.tailscale.com/`. The link is also in the file `kindle-tailscale/login-url.txt` in the USB storage.
9. Open the link on your phone or computer and log in to Tailscale.
10. Tap **Tailscale Status**. It must show "Tailscale: Running".

**Method B, with auth key:**

7. In the Tailscale admin console, go to *Settings → Keys* and create an auth key. Select "One-off", so that you can use it only one time.
8. Save the key as the file `auth.key` in the folder `kindle-tailscale` in the USB storage. The file contains only the key, for example `tskey-auth-XXXX`.
9. Tap **Tailscale Start**. The package moves the key out of the USB storage and deletes it after the login.
10. Tap **Tailscale Status**. It must show "Tailscale: Running".

## Connect KOReader

11. Open KOReader. Select the menu **Settings → Network** and long-press **HTTP proxy**. Enter `http://127.0.0.1:1055` and turn on the proxy.
12. In KOReader, add an OPDS catalog. As the address, use the Tailscale address of your server, for example `http://server.example.ts.net:25600/opds/v1.2/catalog`.

## How you can see that it works

- **Tailscale Status** shows "Tailscale: Running" and an address that starts with `100.`.
- In the Tailscale admin console, the Kindle is in the list under *Machines*.
- KOReader loads the catalog also when the Kindle is in a different Wi-Fi network.

## After a restart

Tailscale does not start automatically. After each restart of the Kindle, tap **Tailscale Start**. If you want this to occur automatically, read the section "Autostart" in [user-guide.md](user-guide.md).

## Remove

1. In the search bar of the home screen, type `;kpm uninstall kindle-tailscale` and press Enter.
2. In the Tailscale admin console, remove the Kindle under *Machines*.

More help: [troubleshooting.md](troubleshooting.md).
