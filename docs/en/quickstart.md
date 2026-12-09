# Quick start

**For whom:** You have a jailbroken Kindle and you have never used a terminal.
**What you can do after this:** Your Kindle is in your Tailscale network. Through it, KOReader can reach your book servers, also when you travel.

Tailscale connects your devices into a private network, the "tailnet". Each device gets a fixed address, in any Wi-Fi network.

This guide has 4 parts and takes approximately 20 minutes.

## Requirements

Before you start, check these items:

- [ ] The Kindle has a modern jailbreak with KPM, for example from the guide on kindlemodding.org. Then the library contains entries that end in `.sh`, for example "Jobman".
- [ ] The Kindle is connected to Wi-Fi.
- [ ] You have a Tailscale account. A free account is sufficient.
- [ ] You have a computer and a USB cable for the Kindle.
- [ ] You have a phone with a camera. Without a camera, it also works, see method A.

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
   The Kindle shows text at the top edge. At the end, it shows "Tailscale … is ready. Open the app: Tailscale" or "Tailscale programs are not installed yet".
6. In the library, open the new entry **Tailscale**.
   After a few seconds, the Kindle shows the app Tailscale. The state is at the top. Below it is the large button **Connect**.
7. If the row "Tailscale programs" shows the text "Not installed": In this row, tap **Update**. The Kindle then downloads approximately 33 MB. Wait until a version number replaces "Not installed".

If the entry **Tailscale** is missing: Go to the home screen one time and then go back.

The library shows only this one entry. If you prefer the actions as single entries, for example **Tailscale Start**: In the app, set the row "Quick actions" to **On**. The library shows them after 1 to 2 minutes. For more information, see [user-guide.md](user-guide.md).

## Log in

You have 2 methods. The method with the QR code is easier.

**Method A, with QR code:**

1. In the app, tap **Connect**.
2. Wait a few seconds. The app shows "Login needed", a QR code, and below it a link that starts with `https://login.tailscale.com/`.
3. Scan the QR code with the camera of your phone. The phone opens the login page of Tailscale.
4. On this page, log in to Tailscale.
5. Look at the Kindle. The app updates automatically and shows "Connected".

Without a phone camera: Type the link below the QR code on a computer. The link is also in the file `kindle-tailscale/login-url.txt` in the USB storage.

**Method B, with auth key:**

1. In the Tailscale admin console, go to *Settings → Keys* and create an auth key. Select "One-off", so that you can use it only one time.
2. Save the key as the file `auth.key` in the folder `kindle-tailscale` in the USB storage. The file contains only the key, for example `tskey-auth-XXXX`.
3. Open the app **Tailscale** and tap **Connect**. The package moves the key out of the USB storage and deletes it after the login.
4. Wait until the app shows "Connected".

## Connect KOReader

1. Open KOReader. Select the menu **Settings → Network** and long-press **HTTP proxy**. Enter `http://127.0.0.1:1055` and turn on the proxy.
2. In KOReader, add an OPDS catalog. As the address, use the Tailscale address of your server, for example `http://bookserver.example.ts.net:25600/opds/v1.2/catalog`.

## How you can see that it works

- The app shows "Connected", a filled dot, and an address that starts with `100.`, for example `100.64.0.1`.
- In the Tailscale admin console, the Kindle is in the list under *Machines*.
- KOReader loads the catalog also when the Kindle is in a different Wi-Fi network.

## After a restart

Tailscale does not start automatically. After each restart of the Kindle, open the app **Tailscale** and tap **Connect**. If you want this to occur automatically, read the section "Autostart" in [user-guide.md](user-guide.md).

## Remove

1. In the search bar of the home screen, type `;kpm uninstall kindle-tailscale` and press Enter.
2. In the Tailscale admin console, remove the Kindle under *Machines*.

More help: [troubleshooting.md](troubleshooting.md).
