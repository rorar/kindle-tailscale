# Quick start

**For whom:** You have a jailbroken Kindle and you have never used a terminal.
**What you can do after this:** Your Kindle is in your Tailscale network. Through it, KOReader can reach your book servers, also when you travel.

Tailscale connects your devices into a private network, the "tailnet". Each device gets a fixed address, in any Wi-Fi network.

This guide takes approximately 20 minutes. After the installation, a setup assistant in the app guides you. If you do not want to use the assistant, use the manual path further below.

## Requirements

Before you start, check these items:

- [ ] The Kindle has a modern jailbreak with KPM, for example from the guide on kindlemodding.org. Then the library contains entries that end in `.sh`, for example "Jobman".
- [ ] The Kindle is connected to Wi-Fi.
- [ ] You have a Tailscale account. A free account is sufficient.
- [ ] You have a computer and a USB cable for the Kindle.
- [ ] You have a phone with a camera, or a PC or laptop with a webcam and software that reads QR codes (for example CoBang on Linux). Without a camera, it also works, see method A.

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
   After a few seconds, the Kindle shows the app Tailscale. Then the setup assistant opens by itself.

If the entry **Tailscale** is missing: Go to the home screen one time and then go back.

## Set up with the assistant

The assistant has 9 steps. At the top, it shows "Step 1 of 9". The right button at the bottom shows **Next** when a step is complete and **Skip** when it is not complete. You can skip each step.

**Language and check:**

1. In step 1 "Language", tap **Next**. To use a different language, first tap **Choose a language** and then the language.
2. In step 2 "Check this Kindle", tap **Next**. If "Kernel is new enough" has no check mark, Tailscale does not run on this Kindle. See [compatibility.md](compatibility.md).

**Tailscale programs:**

3. In step 3 "Tailscale programs", look for the button **Update**. If the step already shows "Installed" with a version, skip to step 6 of this list.
4. Tap **Update**. The Kindle downloads approximately 33 MB.
5. Wait until "Installed" with a version number appears.
6. Tap **Next**.

**Log in:**

Step 4 "Log in" also shows the "Device name" of the Kindle, by default "kindle". If several people use your tailnet, give the Kindle its own name before you tap **Connect**, for example kindle-anna. The button **Change device name** opens the dialog for the name. For the rules, see "Device name" in [user-guide.md](user-guide.md).

7. In step 4 "Log in", tap **Connect**. The step shows "The QR code is being made. This takes about 10 seconds …".
8. Wait a few seconds. The step shows a QR code and below it a link that starts with `https://login.tailscale.com/`.
9. Scan the QR code with the camera of your phone. The phone opens the login page of Tailscale.
   Without a phone, you can also use the webcam of a PC or laptop with software that reads QR codes, for example CoBang on Linux.
10. On this page, log in to Tailscale.
11. Wait until the step shows "Connected".
12. Tap **Next**.

To log in with an auth key instead: Save the file `auth.key` as in method B below, before you tap **Connect**.

**Network mode:**

13. In step 5 "Network mode", read the line "In use now". "TUN (all programs)" means: every program on the Kindle reaches the tailnet. "proxy only (userspace)" means: only programs with the proxy setting, such as KOReader.
14. Tap **Next**. "Automatic (recommended)" fits most people. To choose another mode, first tap **Choose network mode**. See "Network mode" in [user-guide.md](user-guide.md).

**KOReader:**

> **Caution:** Close KOReader before the next step. KOReader writes its settings when it closes. It would overwrite the change.

15. In step 6 "KOReader", tap **Enter proxy in KOReader**.
16. Wait until the checkbox "Proxy in KOReader" has a check mark.
17. Tap **Next**.

**Test of a book server:**

18. In step 7 "Test a book server (optional)", tap the button "Test" with the address of your OPDS catalog. If no button is there, type the address in the text field, for example `http://bookserver.example.ts.net:25600/opds/v1.2/catalog`, and tap **Test this address**.
19. Wait for the result. "The server answers" is correct, also with "HTTP 401".
20. Tap **Next**.

**Quick actions and autostart:**

21. In step 8 "Quick actions", tap **Next**. The library then shows only the entry **Tailscale**. To get single entries such as **Tailscale Start**, first tap **Quick actions**.

> **Caution:** In step 9, the button **Turn on autostart** writes a file into the system area of the Kindle at once. Leave it off if you do not know the recovery methods in [user-guide.md](user-guide.md).

22. In step 9 "Autostart", tap **Finish**.

The assistant closes. The app shows "Connected". If KOReader has no OPDS catalog yet, add it now, see "Connect KOReader" below.

To open the assistant again, tap **Setup assistant** at the foot of the app.

## Manual path without the assistant

Use this path if you closed the assistant or if a step of the assistant did not work.

### Tailscale programs

If the row "Tailscale programs" shows the text "Not installed":

1. In this row, tap **Versions**.
2. In the dialog, tap the button "Update to" with the version number. The Kindle then downloads approximately 33 MB.
3. Wait until a version number replaces "Not installed".

### Log in

You have 2 methods. The method with the QR code is easier.

**Method A, with QR code:**

1. In the app, tap **Connect**.
2. Wait a few seconds. First the app shows "The QR code is being made. This takes about 10 seconds …". Then it shows "Login needed", a QR code, and below it a link that starts with `https://login.tailscale.com/`.
3. Scan the QR code with the camera of your phone. The phone opens the login page of Tailscale.
   Without a phone, you can also use the webcam of a PC or laptop with software that reads QR codes, for example CoBang on Linux.
4. On this page, log in to Tailscale.
5. Look at the Kindle. The app updates automatically and shows "Connected".

To change the device name, tap the button in the row "Device name", see [user-guide.md](user-guide.md).

Without a phone camera: Type the address below the QR code in a browser on any computer, without the gaps. Or tap **Short link for this Wi-Fi …** and type the short address on a computer in the same Wi-Fi; afterwards confirm your account on the Kindle with **Yes, connect**. See "Login without a camera" in [user-guide.md](user-guide.md). The link is also in the file `kindle-tailscale/login-url.txt` in the USB storage.

**Method B, with auth key:**

1. In the Tailscale admin console, go to *Settings → Keys* and create an auth key. Select "One-off", so that you can use it only one time.
2. Save the key as the file `auth.key` in the folder `kindle-tailscale` in the USB storage. The file contains only the key, for example `tskey-auth-XXXX`.
3. Open the app **Tailscale** and tap **Connect**. The package moves the key out of the USB storage and deletes it after the login.
4. Wait until the app shows "Connected".

### Connect KOReader

> **Caution:** Close KOReader before step 1.

1. In the app, in the row "Proxy in KOReader", tap **On**. Alternative without the app: In KOReader, select the menu **Settings → Network** and long-press **HTTP proxy**. Enter `http://127.0.0.1:1055` and turn on the proxy.
2. Open KOReader.
3. In KOReader, add an OPDS catalog. As the address, use the Tailscale address of your server, for example `http://bookserver.example.ts.net:25600/opds/v1.2/catalog`.

The library shows only the entry **Tailscale**. If you prefer the actions as single entries, for example **Tailscale Start**: In the app, in the row "Quick actions", tap the button and choose them. The library shows them after 1 to 2 minutes. For more information, see [user-guide.md](user-guide.md).

## How you can see that it works

- The app shows "Connected", a black circle with a check mark, and an address that starts with `100.`, for example `100.64.0.1`.
- In the Tailscale admin console, the Kindle is in the list under *Machines*.
- KOReader loads the catalog also when the Kindle is in a different Wi-Fi network.

## After a restart

Tailscale does not start automatically. After each restart of the Kindle, open the app **Tailscale** and tap **Connect**. If you want this to occur automatically, read the section "Autostart" in [user-guide.md](user-guide.md).

## Remove

> **Caution:** If the app entered the proxy in KOReader, undo it first. KOReader keeps the proxy after the removal.

1. Close KOReader.
2. Open the app **Tailscale**.
3. In the row "Proxy in KOReader", tap **Off**.
4. In the search bar of the home screen, type `;kpm uninstall kindle-tailscale` and press Enter.
5. In the Tailscale admin console, remove the Kindle under *Machines*.

More help: [troubleshooting.md](troubleshooting.md).
