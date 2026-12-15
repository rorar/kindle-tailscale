# User guide

**For whom:** You installed kindle-tailscale and you want to know what each element of the app does and what you can set.
**What you can do after this:** You can use all functions, change settings, and safely turn the autostart on and off.

## The app Tailscale

In the library, tap the entry **Tailscale**. After a few seconds, the Kindle shows the app. On a Kindle Paperwhite 4, this takes approximately 4 seconds.

**Loading screen:** Until the app has the first state, it shows the app icon in the middle of the screen, the name "Tailscale" and 3 dots below it. The dots grow one after another. In the library, the entry **Tailscale** has a tile with the same icon and the name, like the entry of Jobman. When the first state is there, the app shows the main screen. If the app server does not answer within approximately 10 seconds (up to 30 seconds while its answer is on the way), the app shows "No connection to the app. Tap Reload, or close the app and open it again." and the button **Reload** instead of **Connect**. **Reload** loads the page again without closing the app. The app shows this message also if the app server stops answering later. If the app server answers again, the app shows the state again. If you closed the app and open it again, it shows the loading screen again until the first state, never the old page or "No connection"; the page finds its new session by itself (it reloads once if needed).

The app gets the state every 10 seconds. During an action or a login, it gets the state every 2.5 seconds. You do not have to reload anything.

To close the app, tap the close button in the title bar or go to the home screen.

| Element | What it shows or does |
| --- | --- |
| State with icon | A black circle with a check mark and "Connected": The Kindle is in the tailnet. All other icons mean: The Kindle is not in the tailnet. 3 dots: Tailscale starts, an action runs, or "Disconnecting …". While something runs, the three dots at the end of its text appear one after the other (".", "..", "...", and again), so you can see that it still runs: "Starting", "Disconnecting", "Please wait" on the button, and the action in the message box, for example "Signing out of the tailnet". They stop as soon as it is done. A tap on an action shows it as running at once, before the Kindle answered. An exclamation mark: "Login needed", "Waiting for approval", or "Confirm the account" (after a login with the short link). An X: "Off", or the app has no connection. |
| Details below the state | "Address": Tailscale address, for example `100.64.0.1`. "Device": the name from `hostname`. "Mode" (`tun` or `userspace`) and "Proxy for KOReader": only when Tailscale runs. Also a note if the kernel is too old, for example "This Kindle has Linux 3.0 – Tailscale needs at least 3.2.", or if the Tailscale programs are missing. |
| Note "Experimental" | Only on Linux 3.0 and 3.1: "Experimental: this Kindle has Linux 3.0. Tailscale is released for Linux 3.2 and newer only. It may run, but it is not tested." **Use anyway …** opens a confirmation; **Allow** there lets Tailscale start (setting `old_kernel`). Until then **Connect** does not react. |
| Settings, gear top right | Opens the settings with the section "Advanced": which TUN module the app may load. See "Settings: Advanced" below. Without a connection to the app it opens too and offers **Reload**. |
| QR code, address and short link | Appears when a login is necessary. Scan the QR code with your phone. Below it: "No camera? Type this address in a browser, without the gaps:" and the same link, large, its code in groups of four, for example `login.tailscale.com/a/` and `1a2b 3c4d 5e6f`. **Short link for this Wi-Fi …** makes a short address instead, see "Login without a camera" below. While **Connect** runs and no link is there yet, the card shows "The QR code is being made. This takes about 10 seconds …". |
| TUN note | Only when `mode` is `auto` or `tun` and TUN could not start: "No matching TUN module for this firmware. Proxy mode is active …", with **Look for a module** and **Write device report**. See "Your Kindle has no TUN and no bundled module" in [compatibility.md](compatibility.md). With "Own tun.ko" in the settings and no file chosen yet: "No own tun.ko is chosen yet. Proxy mode." with the button **Settings**. |
| **Connect** / **Disconnect** | Starts Tailscale and connects the Kindle to the tailnet, or stops Tailscale. The login stays saved when you disconnect. During an action, the button shows "Please wait" with the moving dots. |
| Message box | During an action: the name of the action and the last 4 lines of its messages; the name and a last line that ends in "…" have the moving dots, for example "Signing out" and "Signing out of the tailnet" after **Sign out**. After it: the result, for example "Files received." |
| Taildrop note | Only on a Kindle that had kindle-tailscale before 0.8.0, once: Taildrop puts files into `/mnt/us/documents`, new installs use their own folder `/mnt/us/taildrop`. **Choose a folder …** opens the dialog "Folder for Taildrop", the same as **Change** at "Target folder", with `/mnt/us/taildrop` filled in. **Save** there takes the folder and ends the note. The × closes the note, and the folder stays. See "Taildrop folder" below. |
| Taildrop, button **Receive** / **Cancel** | **Receive** waits up to 5 minutes for files that you send to the Kindle with Taildrop. During the wait, the button shows **Cancel**. **Cancel** ends the wait. **Receive** works only when the app shows "Connected" and the Kindle has no ACL tag. See "Taildrop" below. |
| Target folder, button **Change** with a pencil | Shows the folder for Taildrop files and whether the library shows them, for example "/mnt/us/taildrop · not in the library". The button opens the dialog "Folder for Taildrop". See "Taildrop folder" below. |
| Tailscale programs, button **Versions** | Shows the installed Tailscale version and the automatic update, for example "1.106.4 · automatic update weekly". The button opens the versions dialog. See "Versions and updates" below. |
| Proxy in KOReader, **Off** / **On** | Enters the proxy of Tailscale in KOReader, or puts the old values back. See "KOReader proxy" below. Without KOReader, the row shows "KOReader is not installed" and has no buttons. |
| Autostart, **Off** / **On** | Turns the start when the Kindle starts on or off. **On** needs a second tap within 10 seconds. See "Autostart" below. |
| Quick actions, button | Shows **Off**, **All**, or a number, for example "3 of 7". The button opens a dialog with one checkbox for each quick action. See "Quick actions" below. |
| Device name, button with a pencil | The button shows the name of the Kindle in your tailnet, for example "kindle", and a pencil. It opens the dialog "Device name". See "Device name" below. |
| Network mode, button | The button shows the setting: **Automatic**, **TUN**, or **Proxy only**. Below the name, the row shows the mode in use, for example "In use now: TUN (all programs)". When Tailscale is off: "Tailscale is off. The mode applies at the next connect." The button opens the dialog "Network mode". See "Network mode" below. |
| Tailscale SSH, **Off** / **On** | Sets `ssh`. If Tailscale runs, the app connects again, so that the setting takes effect. |
| Language, button | Shows the flag and the name of the language in use. With the automatic language, it also shows "Kindle language". The button opens the language dialog. See "Language" below. |
| Footer | The buttons **Setup assistant** and **Info**, and the version of the package, for example "kindle-tailscale 0.7.0". **Info** opens the dialog "About this app". See "About this app" below. |

A button with a dashed border does not react. This occurs when an action still runs, when Tailscale is not connected (**Receive**), when the Kindle has an ACL tag (**Receive**), when the programs are missing (**Connect**), or when the kernel is too old (**Versions**). Only one action runs at a time. If you tap a second action during this time, the app shows "Another action is still running."

**Scroll:** Move your finger up or down on the page. The page follows the finger. A swipe that starts on a button does not press the button. A button reacts only to a tap: the finger lifts after it moved less than 30 pixels.

## Login without a camera

The QR code needs a phone or webcam. Without one, you have 2 ways.

**Type the address.** The card shows the login link large: `login.tailscale.com/a/` and its code in groups of four. Type it in any browser, without the gaps. The browser goes to `https://login.tailscale.com` by itself. Nothing leaves the Kindle for this; it is the safest way.

**Short link for this Wi-Fi.** For a computer or phone in the same Wi-Fi, when typing the long address is too hard:

1. Tap **Short link for this Wi-Fi …**. The app asks "Create a short link?" and names where the link leads, for example `login.tailscale.com`. Tap **Create link**.
2. After a few seconds the card shows "Type this address into a browser in the same Wi-Fi:" and the link, for example `http://192.168.1.23:8765/tslogin`: the Wi-Fi address of the Kindle, the port 8765 and always the path `/tslogin`. Below: "Works once, for 5 more minutes. Leads to login.tailscale.com. Afterwards you confirm your account on the Kindle.", and the buttons **Hide** and **End link**. **Hide** shows the QR code and the address again and keeps the link valid; the button **Show short link (4 min left)** then brings the same link back, with the minutes left. The app never makes a second link while one is valid. Leaving the step of the setup assistant, closing a dialog or reloading the page does not end the link either: it shows again as long as it is valid. **End link** makes it invalid at once.
3. Type it in a browser in the same Wi-Fi. Capitals do not matter; any other path than `/tslogin` gets "Not found" and changes nothing. The Kindle sends the browser on to the login page (only that page; nothing else is served). The card shows "The link was opened. Log in in the browser. Then the Kindle asks you to confirm the account."
4. Log in in the browser.
5. The Kindle shows "Is this your Tailscale account?" with the account and the tailnet, for example "Account: alice@example.com". Until you answer, the Kindle is not connected and accepts no connections from the tailnet. **Yes, connect** connects. **No, sign out** signs the Kindle out again: use it if the account is not yours.

The link ends after its first use, after 5 minutes, when the login is done, when the Wi-Fi changes, when the app closes, and with **End link**. Then the card says why, for example "The short link expired.", and offers **New short link**. Only devices in the subnet of the Kindle reach the link: the app opens one port in the firewall of the Kindle for this subnet and closes it again with the link, also after a crash (the next status of the app removes what is left) and at a restart (the rule exists only in memory).

> **Caution:** Use the short link only in a Wi-Fi you trust, for example at home. The short link is plain `http`: another device in the same Wi-Fi can see the login link in it, and the first person who logs in with it owns the login. This is why the Kindle asks for the account afterwards and stays disconnected until you tap **Yes, connect**. If the browser says that the link was already used, or the account is not yours, tap **No, sign out** and make a new login. In a public Wi-Fi, scan the QR code or type the address instead. Details: "Short link" in [security.md](security.md).

The short link needs a Wi-Fi address of a home or office network (`10.x`, `172.16–31.x`, `192.168.x`, a network of at most 65,536 addresses). Otherwise the app says "No short link: the Kindle has no address in a home Wi-Fi."

**Own control server:** With `--login-server=URL` in `extra_up_args` (for example Headscale), the app shows the login links of that server too, as QR code, address and short link. Other links are never shown.

## Setup assistant

The setup assistant guides you through the first setup in 9 steps. Each step is one decision.

- It opens by itself when you open the app for the first time. This also applies to the first start after an upgrade from 0.2.x.
- It opens again at each start of the app until you tap **Finish** in step 9 or **Close** in step 1. The app then saves `onboarding` with the value `done` in `settings.txt`.
- To open it later, tap **Setup assistant** at the foot of the app.

At the top, each step shows its number, for example "Step 1 of 9". At the bottom are 2 buttons:

- Left: **Back**. In step 1, this button is **Close**.
- Right: **Next** when the step is complete, **Skip** when it is not complete, **Finish** in step 9.

You can skip each step.

| Step | What it shows | What you can tap |
| --- | --- | --- |
| 1. Language | The language in use with its flag | **Choose a language** opens the language dialog. |
| 2. Check this Kindle | 3 checkboxes: "Kernel is new enough", "Tailscale programs are present", "KOReader is installed (optional)". Without KOReader: "KOReader is not installed (optional)" with a dashed box: Tailscale works without it. | Nothing. The step is complete when the kernel is new enough. |
| 3. Tailscale programs | When the programs are there and intact: "The official Tailscale programs are installed and checked." and the installed version. When they are missing or damaged: "The official Tailscale programs are downloaded and checked (about 33 MB, Wi-Fi needed)."; damaged programs also say "The Tailscale programs are damaged; they will be downloaded again." Below: "Offered: X (newest). Choose the version for this Kindle:" and up to 5 versions (the same list as the dialog Versions: the newest of pkgs.tailscale.com, the installed one, the kept ones, recent releases), each with "installed", "newest", "kept on this Kindle" or "download about 33 MB". The newest version is chosen first. Without Wi-Fi: "No connection to pkgs.tailscale.com: only the installed version can be chosen." While a version is changed: "Changing the version" and the download line, for example "Downloading Tailscale 1.106.4 (about 33 MB)", with the moving dots | A version row chooses it. **Next** downloads nothing when the chosen version is installed and intact. Another version: the button reads **Download and continue** (or **Switch and continue** for a kept version, without a download); it downloads, checks and installs it like the dialog Versions (an older version pauses the automatic update), and the assistant goes on when the programs are that version and intact. If it did not work, the step stays and shows "That did not work." with the message. **Skip** goes on without a change. Damaged programs without Wi-Fi: "To download the programs, Wi-Fi is needed. Switch Wi-Fi on and open this step again." and **Skip**. |
| 4. Log in | The state with its icon and the "Device name". After **Connect**: "Connecting" with the moving dots, and "The QR code is being made. This takes about 10 seconds" with them too. When a login is necessary: a QR code, the link to type and **Short link for this Wi-Fi …**, as in the main screen. | **Change device name** opens the dialog "Device name". **Connect** starts Tailscale. **Short link for this Wi-Fi …**, **Hide**, **Show short link**, **End link**, **Yes, connect** and **No, sign out** work as in "Login without a camera" above. The step is complete at "Connected". |
| 5. Network mode | A text about the automatic mode, the setting, for example "Network mode: Automatic (recommended)", and the mode in use, for example "In use now: TUN (all programs)" | **Choose network mode** opens the dialog "Network mode". The step is always complete. |
| 6. KOReader | The checkbox "Proxy in KOReader". When Tailscale uses TUN on this Kindle (it runs in TUN mode, or it is off, the network mode is **Automatic** or **TUN** and the last start found TUN), the title is "KOReader (optional)" with the note "Your connection runs over TUN on this Kindle: KOReader reaches your tailnet without the proxy too. So the proxy entry is optional. Recommendation: skip." In proxy mode the step stays as it is: KOReader needs the proxy. | **Enter proxy in KOReader**. See "KOReader proxy" below. With TUN, **Skip** is the black (recommended) button. |
| 7. Test a book server (optional) | One button for each OPDS catalog in KOReader, a text field for an address, and the result ("Testing the address" with the moving dots while it waits) | "Test" with an address of a catalog, or **Test this address** for the text field |
| 8. Quick actions | What quick actions are: entries in the library, next to the app, that run one action without opening the app, for example connect or disconnect Tailscale. The selection, for example **Off** | **Quick actions** opens the quick actions dialog. |
| 9. Autostart | "Tailscale can start automatically after every restart of your device.", the checkbox "Autostart is on" or "Autostart is off", and that it writes a file to the system area, which turning it off removes again | **Turn on autostart** when it is off, **Turn off autostart** when it is on (a second run of the assistant can switch it off again) |

> **Caution:** In step 9, **Turn on autostart** writes to the system area. Like the switch in the main screen, it asks for a second tap within 10 seconds. Read "Autostart" below before you tap it. **Turn off autostart** needs no second tap.

**Damaged programs (step 3 and Versions):** When the app installs the Tailscale programs, it writes their version and the SHA-256 of `tailscale` and `tailscaled` to `kindle-tailscale/bin/programs.sha256` (a kept version keeps its file in `versions/`). Step 3 checks them: both files are there, `tailscale version` runs and reports the recorded version, `tailscaled --version` runs, and both SHA-256 match. Anything else counts as damaged, and the next change of version (also to the same version) downloads the programs again and checks the archive against the published SHA-256 as always. Hashing both programs (about 70 MB) took about 1 to 2 s in the emulator of a Paperwhite 4; the result is kept for the same files while the app is open. Programs installed before 0.12.1 have no record yet: if they run, they are recorded at the first check.

**The test in step 7:** The app sends the address to the app server. The app server requests the address through the local proxy of Tailscale and waits at most 15 seconds. Then the app shows the HTTP status code.

- Each answer of the server counts as success, also 401 "login needed". The app then shows "The server answers (HTTP 401)".
- The code 000 means: no answer. A code that starts with 5 also counts as "The server does not answer".
- The address must start with `http://` or `https://`. It can have at most 300 characters. Spaces, quotes, and letters outside ASCII are not permitted.
- Without a connection, the step shows "Connect first (step Log in)."

On a Kindle Paperwhite 4, the test of a Komga OPDS address through the proxy answered 401.

## Versions and updates

The Tailscale programs in use are in `kindle-tailscale/bin` in the USB storage. In the versions dialog, you update them, switch the automatic update, and go back to an older version.

**Open the versions dialog:**

1. Open the app **Tailscale**.
2. In the row "Tailscale programs", tap **Versions**.

The dialog shows:

- "Installed" with the version in use
- a button "Update to" with the newest version, or the text "This is the newest version."
- the switch "Automatic update" with **Off** and **Weekly**
- the list "Go back to an older version"
- the last 5 lines of the update log
- the button **Close**

The dialog gets the list of recent stable Tailscale versions from the releases of tailscale/tailscale on GitHub. The package keeps this list for 1 hour. Without Wi-Fi, the list is empty.

### Update

1. Open the versions dialog.
2. Tap the button "Update to" with the version number.
3. Wait until the message box shows "Installed:" and the new version.

What occurs:

1. The package asks pkgs.tailscale.com for the newest stable version.
2. It downloads the archive, approximately 33 MB, and checks the SHA-256 checksum.
3. It moves the old programs to the kept versions and installs the new ones.
4. It checks the new programs. The programs must start. If Tailscale was running before, the new version must reach "Connected" within 45 seconds.
5. If the check is successful, the message box shows "Installed:" and the version.
6. If the check fails, the package puts the version before back, without asking. The message box shows "Tailscale 1.x.y did not work. Back to" and the old version.

During the update, Tailscale is disconnected for a short time. Only one update runs at a time. A second one shows "An update is already running." With quick actions, **Tailscale Update** does the same as "Update to".

A download needs approximately 170 MB of free space in the USB storage.

### Automatic update

By default, `auto_update=weekly` is set. The automatic update works like this:

- It runs in the background after each connect with **Connect** or **Tailscale Start**.
- It asks pkgs.tailscale.com at most once in 7 days. The first check runs after the first connect.
- If a newer version exists, it installs the version with the same check as a manual update. If the check fails, it goes back to the version before, without asking.
- If pkgs.tailscale.com does not answer, it tries again at the next connect.
- The autostart at boot does not start the automatic update.
- The results are in the update log at the bottom of the versions dialog.

**Turn off:** In the versions dialog, in the row "Automatic update", tap **Off**. This sets `auto_update=off`.

**Turn on:** In the versions dialog, in the row "Automatic update", tap **Weekly**.

### Go back to an older version

Under "Go back to an older version", the dialog lists up to 5 versions:

- first the kept versions, marked "kept on this Kindle"
- then other recent versions, marked "download about 33 MB"

1. Open the versions dialog.
2. Tap a version, for example "Version 1.104.2".
3. Wait until the message box shows "Installed:" and the version.

The package installs the version with the same check as an update. A kept version comes back without a download. A downloaded version is checked against the `.sha256` file that Tailscale publishes next to the archive.

If the chosen version is older than the newest version, the package pauses the automatic update. It sets `auto_update=off` and shows "Automatic update is paused, so this version stays." Without this pause, the next weekly check would undo your choice. To get updates again, tap **Weekly** in the versions dialog.

On a Kindle Paperwhite 4 with firmware 5.18.1, going back to 1.104.2 with a download took 88 seconds and reached "Connected". Going back to the kept version 1.106.4 took 24 seconds without a download.

### What "kept" means

At each change of version, the package moves the programs in use to `kindle-tailscale/versions/<version>/` in the USB storage. These are the kept versions.

- The package keeps the 2 newest of them by version number and deletes the older ones.
- A version that failed the check is not kept.
- A kept version comes back without a download and without Wi-Fi.
- Each kept version needs as much space as the programs in use.

### Without Wi-Fi

Without Wi-Fi, the versions dialog shows no button "Update to". Use the archive file on the USB storage instead:

1. On the computer, download the file `tailscale_<version>_arm.tgz` from pkgs.tailscale.com. The version must be the version in `tailscale.version` in the package.
2. Copy the file into the folder `kindle-tailscale` in the USB storage.
3. In the library, tap **Tailscale Update**. If the programs are missing, you can tap **Update** in step 3 of the setup assistant instead.

The package checks the file against the checksum in `tailscale.version`. After the installation, it deletes the file.

**Upgrade of the package:** An upgrade of kindle-tailscale with KPM keeps the programs, the kept versions, the settings, and the login. If Tailscale was running before the upgrade, the upgrade starts it again.

## App updates

The app itself (not the Tailscale programs, see above) checks for a newer version of kindle-tailscale and updates itself through KPM.

**Open:** in the row "App updates", tap **Updates …**. The dialog shows the installed version and what the app knows. With Wi-Fi it checks at once when it opens: **Checking** ends in three dots that appear one after the other, then it says **The app is up to date.** with the time of this check, the offered version, or **The check on TIME did not work.** (with the reason). It installs nothing by itself, and it does not check again when a check that worked ended less than a minute ago. Without Wi-Fi it starts no check and says **At the last check on TIME the app was up to date.** with the hint **No Wi-Fi. Switch Wi-Fi on to check.**, or **Not checked yet.** before the first check. It has:

- **Automatic update:** **Off** (no check in the background; **Check now** still works), **Check only** (default) or **Install**.
- **How often:** **Daily**, **Weekly** (default) or **Monthly**.
- **Check now.**

The app checks only with Wi-Fi. When a newer version exists, a banner at the very top of the app says **Update available: X**, and the tile **Tailscale** in the library has a small arrow at the bottom right. **What is new** shows what changed; **Install** starts the update, and a short message at the bottom says **Update started**. The buttons of the dialog have icons: a list (**What is new**), a magnifier (**Check now**), an arrow into a tray (**Install now**), a circular arrow (**Try again**).

**If the update needs a restart:** a release can say that the Kindle (or the app) must be restarted after it. Then a black box under **Update available** says so before you install ("After this update, restart the Kindle."), and **Install** asks once more. After the update the banner says **Restart the Kindle to finish the update to X.** with the button **Restart**, and the library tile shows a warning sign. Both go away by themselves once the Kindle was restarted (also when you restart it another way), or, for a restart of the app, when you open the app again.

**During the update** the tile shows three dots and the app keeps working. Tailscale stays connected: the update starts it again only when the new version brings other Tailscale programs or another way to start them; the mode (TUN, userspace, proxy) stays the same either way. When the update is done, the app loads again and says **Updated to X.**, and the tile shows a check mark until you open the app.

**If something goes wrong** (the new version does not install, or it does not answer), the version before comes back by itself. The app says **The update to X did not work.** with the reason, and the tile shows an exclamation mark. **Try again** starts it once more; **OK** closes the note.

**Install** installs on its own only when no action of the app runs (for example Taildrop or an update of the Tailscale programs), the battery has at least 20 % or the charger is connected, the app is not open, and no firmware update or restart runs. A version whose automatic install failed is not tried again by itself.

The log of app updates is `kindle-tailscale/update/update.log` in the USB storage.

## Quick actions

Quick actions are 7 single entries in the library. Each entry does the same as a button of the app, without opening the app. A tap runs it. The messages appear at the top edge of the screen.

By default, the quick actions are off. Then the library shows only the entry **Tailscale**.

Each entry has its own tile: a large symbol for the action (for example a play symbol for **Tailscale Start**, a square for **Tailscale Stop**) with its short name, and the small symbol of the app at the bottom right.

| Entry | Name in the list | What it does | In the app | Typical message |
| --- | --- | --- | --- | --- |
| **Tailscale Start** | `start` | Starts Tailscale and connects the Kindle to the tailnet. Without a login, it shows a login link. If Tailscale is connected already, it changes nothing and says "Tailscale is already running. Mode: tun" (or `userspace`). | **Connect** | "Tailscale: Running" |
| **Tailscale Stop** | `stop` | Stops Tailscale. The login stays saved. If Tailscale is off already, it says "Tailscale is already off." | **Disconnect** | "Tailscale stopped." |
| **Tailscale Status** | `status` | Shows the state, Tailscale address, mode, proxy, version, and autostart. | State and details | "Tailscale: Running / Address: 100.64.0.1" |
| **Tailscale Taildrop** | `taildrop` | Waits up to 5 minutes for files that you send to the Kindle with Taildrop. You cannot cancel the wait. | **Receive** | "Files received." |
| **Tailscale Update** | `update` | Installs the newest Tailscale version, with the same check as the versions dialog. | "Update to" in the versions dialog | "Installed: 1.x.y" |
| **Tailscale Autostart on** | `autostart-on` | Turns on the start when the Kindle starts. Does not ask for confirmation. | Autostart **On** | "Autostart is on." |
| **Tailscale Autostart off** | `autostart-off` | Turns the autostart off again. | Autostart **Off** | "Autostart is off." |

**Choose the quick actions:**

1. Open the app **Tailscale**.
2. In the row "Quick actions", tap the button.
3. In the dialog, tap each entry that you want. A tap sets or clears its checkbox.
4. Tap **Save**.
5. Wait 1 to 2 minutes. During this time, the Kindle reads the folder `documents` again. Then the library shows the chosen entries.

**Hide all:** In the dialog, clear all checkboxes and tap **Save**. **Cancel** closes the dialog without a change.

On a Kindle Paperwhite 4, showing the entries took approximately 100 seconds and hiding them took 40 to 60 seconds.

**The setting:** The dialog saves the setting `quick_actions` in `settings.txt`. It has 3 forms:

- `quick_actions=on`: all 7 entries
- `quick_actions=off`: no entry
- a list of names from the table, separated by commas, without spaces, for example `quick_actions=start,stop`

If the list contains an unknown name, an empty element, or a space, the package uses `off`. Over SSH, use `/var/local/kmc/bin/kpm launch kindle-tailscale quick start,stop`. The commands `quick-on` and `quick-off` also work. If you change `quick_actions` manually in `settings.txt`, the change takes effect only at the next upgrade of the package.

## Language

The app and the messages on the screen use the same language. Version 0.4.0 has the languages Deutsch and English.

**Choose the language:**

1. Open the app **Tailscale**.
2. In the row "Language", tap the button.
3. In the dialog "Choose a language", tap a language.

The app changes the language at once. **Cancel** closes the dialog without a change.

**Automatic language:** The first row of the dialog is "Like the Kindle (automatic)". On the right, it shows the language that the Kindle uses now. This row sets `lang=auto`. This is the default.

With `lang=auto`, the package finds the language like this:

1. It reads the line `LANG=` in the file `/var/local/system/locale`, for example `de_DE`.
2. It uses the language file with this exact name, for example `de_DE.txt`.
3. If this file does not exist, it uses the file with the first part of the name, for example `de.txt`.
4. If this file does not exist either, it uses English.

If a language file has no text for a message, the app and the scripts show the English text. For how to add a language, see [development.md](development.md).

## Device name

The device name is the name of the Kindle in your tailnet. The default is `kindle`. The Tailscale admin console shows the name under *Machines*. MagicDNS uses it as the name of the Kindle in the tailnet.

Give the Kindle its own name, for example kindle-anna. This helps when several people use one tailnet: By default, each Kindle is called "kindle". With its own name, each person finds their own Kindle in the list.

**Rules for the name:**

- only letters, digits, and "-"
- "-" not as the first or last character
- up to 63 characters

Tailscale shows the name in small letters. If the name breaks a rule, the dialog shows a note below the text field and saves nothing.

**Change the device name:**

1. Open the app **Tailscale**.
2. In the row "Device name", tap the button with the name and the pencil.
3. In the dialog "Device name", type the new name, for example kindle-anna.
4. Tap **Save**.

The app saves the name as `hostname` in `settings.txt`. If Tailscale runs, the app connects again, so that the new name takes effect. **Cancel** closes the dialog without a change. In step 4 of the setup assistant, **Change device name** (with the pencil) opens the same dialog.

A new name also changes the MagicDNS name of the Kindle. The Tailscale address, for example `100.64.0.1`, stays the same. For the effect on tailnet rules, see [tailnet-admins.md](tailnet-admins.md).

## Network mode

The network mode decides how programs on the Kindle reach your tailnet. The setting is `mode` in `settings.txt`. In the app, tap the button in the row "Network mode". The setup assistant offers the same dialog in step 5.

The dialog "Network mode" shows a short explanation, the mode in use, and 3 choices. The current setting has a thick border.

| Choice | Setting | What it does |
| --- | --- | --- |
| **Automatic (recommended)** | `mode=auto` | TUN if this Kindle allows it, else proxy only |
| **TUN (all programs)** | `mode=tun` | Every program reaches the tailnet. Without TUN: proxy only, and the message "TUN not available. Using userspace mode." |
| **Proxy only (userspace)** | `mode=userspace` | Only programs with the proxy setting reach the tailnet, for example KOReader |

**Cancel** closes the dialog without a change.

- When you choose a different mode and Tailscale runs, the app saves the setting and connects again. The new mode applies after this connect. During the connect, the main button shows "Please wait …".
- When Tailscale is off, the app only saves the setting. The mode applies at the next **Connect**.
- "In use now" shows the mode that tailscaled uses: "TUN (all programs)" or "proxy only (userspace)". With **Automatic**, this line tells you if TUN works on this Kindle.

For the details of TUN, see the next section.

## TUN: Tailscale for every program

In TUN mode, every program on the Kindle reaches the tailnet, for example KOReader, the browser, and programs over SSH. The programs need no proxy setting. Tailnet names also work in every program, for example bookserver and bookserver.example.ts.net.

TUN is a network device of the Linux kernel. Tailscale needs it for this mode. Without TUN, Tailscale runs in the mode `userspace`. Then only programs with the proxy setting reach the tailnet.

**How `mode=auto` works:** At each connect, the package does these steps. The Kindle's own TUN always comes first; the package downloads or loads nothing if the Kindle has it.

1. If the kernel has TUN (built in, or a tun module is loaded already), the package uses it.
2. If the Kindle has its own tun module in `/lib/modules` (Amazon may ship one, or you patched the firmware), the package loads it with `modprobe`.
3. If not, the package looks for a module of its own, as the setting "TUN module" allows (see "Settings: Advanced" below): first one built for exactly this kernel build, then one that fits this kernel (same kernel version and options, and the same checksums of the kernel functions it calls). It loads this module.
4. If TUN is still missing, or tailscaled does not start with TUN, the package starts Tailscale in the mode `userspace`.

With `mode=tun`, the package does the same steps. If TUN is not possible, the screen also shows "TUN not available. Using userspace mode."

**The bundled module:** The kernel of the Kindle Paperwhite 4 has no TUN. For this reason, the package ships the module `tun.ko` for the Kindle Paperwhite 4 with firmware 5.18.1. It also fits 5.18.1.1.1: that firmware has the same kernel, only built at another time.

- The package loads the module only if it fits the kernel and only if the checksum of the file is right. The kernel checks again when it loads the module and refuses a module that does not fit, without harm.
- The module goes into the memory only. The package writes nothing into the system area.
- A restart of the Kindle removes the module from the memory. The next connect loads it again.

For the checks and the risk, see [security.md](security.md). For other Kindles, see [compatibility.md](compatibility.md).

**Tailnet names:** tailscaled cannot set the DNS servers on the Kindle, because `/etc` is read-only. With `tun_dns=on`, the package does it:

- It puts the resolver of Tailscale, `100.100.100.100`, first into `/var/run/resolv.conf`. This file is in the RAM. `/etc/resolv.conf` points to it.
- The DNS servers of the Wi-Fi stay in the file. They answer for names outside the tailnet.
- It adds the domain of your tailnet, for example example.ts.net. Thus a short name such as bookserver also works.
- When the Kindle connects to the Wi-Fi again, the Kindle writes the file again. The package checks the file every 30 seconds and puts the resolver of Tailscale back.
- **Disconnect** puts the file of the Wi-Fi back.

**Check the mode:**

1. Open the app **Tailscale**.
2. Wait until the state shows "Connected".
3. Read the line below the state. "Mode: tun" means TUN mode. "Mode: userspace" means userspace mode. The row "Network mode" shows the same as "In use now".

**Tailscale Status** shows the same line.

**Upgrade from an older version:** An upgrade keeps `settings.txt`. A `settings.txt` from a version before 0.6.0 contains the line `mode=userspace`. Thus TUN stays off. To turn on TUN, tap the button in the row "Network mode" and then **Automatic (recommended)**. Or change the file over USB:

1. Connect the Kindle to the computer with USB.
2. Open `kindle-tailscale/settings.txt` with a text editor.
3. Change the line `mode=userspace` to `mode=auto`.
4. Save the file.
5. Eject the Kindle.
6. In the app, tap **Disconnect**.
7. Tap **Connect**.

**Tested:** On a Kindle Paperwhite 4 with firmware 5.18.1 in TUN mode, without a proxy, a server in the tailnet answered at its Tailscale address, at its short name, and at its full MagicDNS name. The internet also worked. A name lookup took approximately 10 ms. The KOReader proxy on `127.0.0.1:1055` still worked.

## Settings: Advanced

Tap the gear top right in the app. The settings open with the section **Advanced**. It has one setting: **TUN module (tun.ko)**, the setting `tun_module` in `settings.txt`. Below it, the section **Notes** has the button **Show hints again**: it shows the notes you closed again, also the one about the Taildrop folder (for any folder), and closes the settings. `launch.sh hints-reset` does the same. At the end, **Reload** loads the page again without closing the app (from a computer: `kdev app reload kindle-tailscale` of kindle-devkit, or `launch.sh app-reload`).

The line "Now: …" says in plain words what TUN mode uses on this Kindle, for example "TUN is built into the kernel.", "The tun module of the package for this firmware is loaded." or "No tun module fits this firmware. Proxy mode."

| Choice | Setting | What it does |
| --- | --- | --- |
| **Automatic** | `tun_module=auto` | The module of the package for this Kindle, or one from **Look for a module** |
| **Do not use tun.ko** | `tun_module=off` | The app never loads a module. Without TUN of its own, the Kindle uses the proxy mode |
| **Own tun.ko** | `tun_module=custom` | Only your own file, see below |

All three use the Kindle's own TUN first, if it has one. A change takes effect at the next connect; if Tailscale runs, the app connects again at once. A module of the package that is loaded already is removed when the setting no longer allows it (or at the latest with the next restart).

**Use your own tun.ko:**

1. Copy your `tun.ko` to the Kindle over USB, for example into the folder `kindle-tailscale`.
2. In the settings, tap **Own tun.ko** or **Choose a tun.ko file …**.
3. Choose the folder with the file and tap **Choose this folder**. The app checks the `.ko` files in it. The first check reads the modules of the Kindle and can take a minute.
4. Tap the file. The app shows "Built for: …" (the kernel version and options of the file) and "This Kindle: …".
5. If it says "It fits this kernel.", tap **Use this module**.

The app copies the file to `/var/local/kindle-tailscale/kmod/custom/` and loads it at the next connect, into memory only. It takes only a kernel module for this Kindle whose kernel version, options and function checksums are those of this kernel. Otherwise it says why, for example "Not possible: built for another kernel". **Automatic** switches back to the module of the package; the copied file stays until you choose another one.

## KOReader proxy

In the mode `userspace`, programs reach the tailnet only through the proxy. KOReader needs the proxy address `http://127.0.0.1:1055`. The app can enter it for you.

In TUN mode, KOReader does not need the proxy. A proxy that is set in KOReader does no harm: the package runs the proxy in both modes.

**What changes:** The package changes exactly 2 values in the KOReader settings file `koreader/settings.reader.lua`:

- `http_proxy` gets the address from the setting `proxy`, by default `http://127.0.0.1:1055`.
- `http_proxy_enabled` gets the value `true`.

All other KOReader settings stay as they are. The package writes the file with the program luajit and the serializer of KOReader itself. Thus the file has the format that KOReader writes. The package first writes a temporary file and reads it again as a check. Only then does it replace the settings file. If the file cannot be read, the package does not change it.

**Backup:** Before each change, the package copies the settings file to `kindle-tailscale/koreader-backup/` in the USB storage. The name has a time stamp, for example `settings.reader.lua.20261209-143000`. The package keeps the 5 newest copies. At the first change, it also saves the 2 old values in the file `proxy.prev` in the same folder.

> **Caution:** Close KOReader before you tap **On** or **Off**. KOReader writes its settings when it closes. It would overwrite the change. If KOReader runs, the app shows "Close KOReader first" and changes nothing.

**Enter the proxy:**

1. Close KOReader.
2. Open the app **Tailscale**.
3. In the row "Proxy in KOReader", tap **On**.
4. Wait until the message box shows "KOReader uses the proxy http://127.0.0.1:1055."

**Undo:**

1. Close KOReader.
2. Open the app **Tailscale**.
3. In the row "Proxy in KOReader", tap **Off**.
4. Wait until the message box shows "The old KOReader proxy settings are back."

The package puts back the 2 values from `proxy.prev` and then deletes this file. If a value did not exist before, the package removes it again.

If KOReader uses a different proxy, the row shows "KOReader uses another proxy". A tap on **On** replaces it. **Off** then puts the other proxy back.

**Manually:** In KOReader, go to **Settings → Network → HTTP proxy** and set the address `http://127.0.0.1:1055`.

Through the proxy, addresses with `http://` work. It depends on the KOReader version if `https://` works through the proxy. The proxy of the package was tested with KOReader v2026.07.1, see [compatibility.md](compatibility.md).

## Sign out of the tailnet

The row **Sign out of the tailnet** removes the login of this Kindle. After that, a new login is needed, for example with the QR code. A sign-out also ends a pending "Confirm the account".

> **Caution:** The next login decides the owner. The person who logs in becomes the owner of the device. ACL tags are removed and must be given again if you want them. The device entry in the Tailscale admin console stays until you remove it there.

1. In the app, in the row "Sign out of the tailnet", tap **Sign out**.
2. Read the dialog "Sign out this Kindle?".
3. Tap **Sign out** to go on, or **Cancel**.
4. After that, tap **Connect** to log in again.

How to remove an ACL tag: Tailscale removes the last tag of a device only with a new login. Sign the Kindle out here, then log in again with your account.

## Key expiry

A Kindle without an ACL tag belongs to a user. Its login expires after a time (180 days by default in Tailscale). After that, a new login is needed. Devices with a tag have no key expiry.

If the Kindle has no tag, the app shows a dashed note with the expiry date above the big button. The setup assistant shows it in step 4.

1. Open the Tailscale admin console and go to *Machines*.
2. Open the entry of your Kindle.
3. Choose **Disable key expiry**.

After that, the note in the app disappears.

## Settings

The settings are in the file `kindle-tailscale/settings.txt` in the USB storage. The app sets 13 of them: `lang`, `ssh`, `quick_actions`, `auto_update`, `update_auto`, `update_check`, `onboarding`, `hostname`, `mode`, `taildrop_dir`, `taildrop_note`, `tun_module`, and `old_kernel`. Edit the others on a computer with a text editor. Each line has the form `name=value`. Lines that start with `#` are comments. Changes in the file take effect at the next connect.

| Name | Meaning | Default | Permitted values |
| --- | --- | --- | --- |
| `hostname` | Name of the Kindle in the tailnet. Dialog in the app, see "Device name" above. | `kindle` | Letters, digits, `-`. No `-` at the start or end. Up to 63 characters. |
| `mode` | Network mode. `auto`: TUN if possible, else `userspace`. `tun`: like `auto`, and the screen shows "TUN not available. Using userspace mode." when TUN is not possible. `userspace`: only programs with the proxy setting reach the tailnet. Dialog in the app, see "Network mode" above. | `auto` | `auto`, `tun`, `userspace` |
| `tun_dns` | Only in TUN mode. `on`: tailnet names such as bookserver work in every program. The package puts the resolver of Tailscale first into `/var/run/resolv.conf`. `off`: the package does not change this file. | `on` | `on`, `off` |
| `proxy` | Address of the local proxy. SOCKS5 and HTTP share the port. | `127.0.0.1:1055` | `127.0.0.1:<port>` |
| `ssh` | Tailscale SSH: devices in the tailnet can open a root shell on the Kindle if your tailnet rules permit it. Switch in the app. | `off` | `on`, `off` |
| `taildrop_dir` | Folder for Taildrop files. Only files in `/mnt/us/documents` or a folder in it show in the Kindle library. Dialog in the app, see "Taildrop folder" below. | `/mnt/us/taildrop`; installs before 0.8.0 keep `/mnt/us/documents` | Path below `/mnt/us`; spaces and umlauts are fine; not `\ : * ? " < > |`, no folder name that starts or ends with `.` or a space, no `..`; it must stay in `/mnt/us` also through links |
| `taildrop_note` | The note about the Taildrop folder of installs before 0.8.0. `done` after you closed it or chose a folder. `again` after **Show hints again**: the note shows for every folder. | `show` | `show`, `done`, `again` |
| `tun_module` | Which tun module the package may load for TUN mode, if the Kindle has no TUN of its own. `auto`: the module of the package or one from **Look for a module**. `custom`: only your own file, chosen in the settings. `off`: none. Dialog in the app, see "Settings: Advanced" above. | `auto` | `auto`, `custom`, `off` |
| `old_kernel` | Only on Linux 3.0 and 3.1 (Paperwhite 2 and 3, Kindle 7th gen., Voyage, Oasis 1): experimental. `ask`: Tailscale does not start; the app shows a note with **Use anyway …**. `allow`: you allowed it (in the app, or with `launch.sh allow-old-kernel`). | `ask` | `ask`, `allow` |
| `kmod_url` | Folder of the module list `kmod-index.json` for **Look for a module**. Empty: the GitHub release of the installed version. | empty | empty, `https://…`, or `file:///…` (for example a list on USB storage) |
| `no_logs` | `on`: tailscaled sends no logs to Tailscale. Then Tailscale support cannot help. | `off` | `on`, `off` |
| `lang` | Language of the app and of the messages. `auto` follows the language of the Kindle. Dialog in the app. | `auto` | `auto`, or the name of a language file in `package/i18n/`, for example `en`, `de` |
| `quick_actions` | Single entries in the library. `on`: all 7. `off`: none, only the entry **Tailscale**. Or a list, for example `start,stop`. Dialog in the app. | `off` | `on`, `off`, or a list of `start`, `stop`, `status`, `taildrop`, `update`, `autostart-on`, `autostart-off`, separated by commas |
| `auto_update` | Automatic update of the Tailscale programs, at most once a week, after a connect. Switch in the versions dialog. | `weekly` | `weekly`, `off` |
| `onboarding` | `new`: The setup assistant opens at the start of the app. The app sets `done` when you finish or close the assistant. This line is not in the template, the app adds it. | `new` | `new`, `done` |
| `update_auto` | Updates of the app itself, see "App updates" above. `off`: no check in the background. `check`: check and show. `install`: check and install on its own. | `check` | `off`, `check`, `install` |
| `update_check` | How often the app checks for an update of itself. | `weekly` | `daily`, `weekly`, `monthly` |
| `update_url` | Another update source for the app: the `manifest.v2.json` of a KPM repository. Empty: the releases of kindle-tailscale on GitHub. | empty | empty, `https://…/manifest.v2.json`, or `file:///…/manifest.v2.json` |
| `extra_up_args` | More flags for `tailscale up`, for example `--accept-routes` | empty | Letters, digits, `= . _ , : / -` and spaces |

The package does not use an invalid value. It uses the default and writes a line to the log. **Tailscale Start** also shows a message about the value on the screen.

## Taildrop

With Taildrop, you send files from other devices in the tailnet to the Kindle.

> **Caution:** Taildrop does not work on a Kindle with an ACL tag. See "Taildrop and ACL tags" below.

1. On the Kindle, open the app **Tailscale**.
2. In the row "Taildrop", tap **Receive**. The row shows "Waiting for files. Send them now from your other device."
3. On the phone or computer, send the file to the Kindle with Taildrop.
4. Wait until the message box shows "Files received in /mnt/us/taildrop." With a folder in `documents/`, it shows "Files received. The library updates in a moment."

The file is then in the folder from `taildrop_dir`, see "Taildrop folder" below. Files that you sent before you tapped **Receive** also arrive. If a file with the same name already exists, the new file gets a changed name.

The app waits up to 5 minutes. If no file arrives in this time, the message box shows "No files waiting." To end the wait earlier, tap **Cancel** in the row "Taildrop". The message box then shows "Waiting for files was cancelled."

With quick actions, you can do this without the app: Tap **Tailscale Taildrop**. It also waits up to 5 minutes, but you cannot cancel it.

### Taildrop folder

The row "Target folder" shows where received files go.

- **New installs:** `/mnt/us/taildrop`, in the USB storage next to `documents`. The Kindle library does not show files there. KOReader finds them with its file browser.
- **Installs before 0.8.0:** keep `/mnt/us/documents`, where the library shows the files. The app shows a note once. **Choose a folder …** opens the folder dialog with `/mnt/us/taildrop` filled in; the × closes the note and keeps `documents`. Files that are already there stay where they are.

**Choose a folder:**

1. In the row "Target folder", tap **Change**.
2. Type the path in the text field, for example `/mnt/us/documents/Taildrop`. Or tap **Choose a folder …**: the folder list shows the folders of the USB storage. Tap a folder to open it, **One level up** to go back, and **Choose this folder** to take it. The dialog "Folder for Taildrop" then shows the path. **New folder** creates a folder in the shown one, **Rename** gives the shown folder another name (not for `/mnt/us` and the folders of the system, such as `documents`). A name has at most 40 characters; the counter below the field shows how many.
3. Tap **Save**.

The folder must be below `/mnt/us`. Spaces and umlauts are fine, for example `/mnt/us/Hörbücher/Kinder 2`. Not allowed: `\ : * ? " < > |`, a folder name that starts or ends with a dot or a space, and a link that leads out of `/mnt/us`; the dialog then shows a note and saves nothing. The folder does not need to exist: Taildrop creates it with the first file. The library reads its content again after Taildrop only if the folder is `/mnt/us/documents` or a folder in it.

### Taildrop and ACL tags

Tailscale sends files only between devices of the same user. A device with an ACL tag, for example `tag:kindle`, belongs to no user. For this reason, Taildrop does not work on a Kindle with a tag. On a Kindle Paperwhite 4 with the tag `tag:kindle`, `tailscale file cp` from a computer failed with "cannot send files: peer is owned by a different user".

With a tag, the row "Taildrop" shows "Not possible: this Kindle has an ACL tag. Tailscale sends files only between devices of one user." The button **Receive** does not react. **Tailscale Taildrop** shows "Taildrop does not work on a Kindle with an ACL tag."

You have to choose:

- **With a tag:** The tailnet rules limit what the Kindle can reach, for example only your book server. Taildrop does not work. [tailnet-admins.md](tailnet-admins.md) recommends this.
- **Without a tag:** Taildrop works. The Kindle belongs to your user and gets your rights in the tailnet. It can reach each device that you can reach.

**Remove the tag:** Log in the Kindle again as your user. The Kindle then joins the tailnet as a new device without a tag.

> **Caution:** Step 3 deletes the login and the update log of the Kindle. Do not save an auth key with a tag as `kindle-tailscale/auth.key` before step 4. If you do, the Kindle gets the tag again.

1. In the app, tap **Disconnect**.
2. In the Tailscale admin console, remove the Kindle under *Machines*.
3. Over SSH, delete the folder `/var/local/tailscale`.
4. In the app, tap **Connect**.
5. Scan the QR code with your phone.
6. Log in to Tailscale with your user.

## Autostart

By default, Tailscale starts only when you tap **Connect** in the app.

> **Caution:** The autostart writes a file into the system area of the Kindle: `/etc/upstart/kindle-tailscale.conf`. KindleModding tells packages not to do this, because an error there can disturb the start of the Kindle. For this reason, the package keeps the file minimal and includes an emergency stop. Turn on the autostart only if you know the recovery methods below.

**Turn on:**

1. Open the app **Tailscale**.
2. In the row "Autostart", tap **On**. The text below changes to "Writes to the system area. Tap On again to confirm."
3. Within 10 seconds, tap **On** again.

After the next restart, Tailscale starts automatically and connects when Wi-Fi is available. With quick actions, **Tailscale Autostart on** also works. **Turn on autostart** in step 9 of the setup assistant also works and asks for a second tap. The quick action does not ask for confirmation.

**Turn off:** In the row "Autostart", tap **Off**, or tap **Tailscale Autostart off**. The package deletes the file in the system area.

**Emergency stop:** In the USB storage, in the folder `kindle-tailscale`, create an empty file with the name `NO_AUTOSTART`. Then Tailscale does not start at boot, also when the autostart is on. For more recovery methods, see [troubleshooting.md](troubleshooting.md).

**Restart of the user interface:** The Kindle also runs the autostart when its user interface starts again (**Restart user interface** of kindle-devkit, its UI watchdog after a white screen). If Tailscale is already connected (or connecting) then, it keeps running without a break; only a stopped or broken tailscaled is started again.

**Battery:** With autostart, tailscaled runs continuously in the background. When the screen is off, the Kindle turns off Wi-Fi. After that, tailscaled connects again automatically. The additional power use is small, but measurable.

## After a firmware update or factory reset

- **Firmware update:** An update can remove the jailbreak. Then no scriptlets run, so the app does not run either. The login in `/var/local/tailscale` usually stays. If only the app is missing after the update, tap the entry **Tailscale**. It registers the app page again each time it opens.
- **Factory reset:** A reset deletes `/var/local` and with it the login and the app page. After that, the Kindle logs in as a new device. Remove the old device in the Tailscale admin console.

## Remove

> **Caution:** Close KOReader before the removal. If the app entered the proxy in KOReader, the removal puts the old KOReader values back, but only while KOReader is closed. If KOReader is open, KOReader keeps the proxy, and nothing answers on this address without Tailscale. Then undo the proxy by hand, see "KOReader proxy" above.

1. Close KOReader.
2. Open the app **Tailscale**.
3. In the row "Proxy in KOReader", tap **Off**.
4. Type `;kpm uninstall kindle-tailscale` in the search bar of the home screen.

- **Removed after this:** the entry **Tailscale**, the quick actions, the app page and its registration, the Tailscale programs in `kindle-tailscale/bin`, the autostart file.
- **Still there after this:** `settings.txt`, the folders `kindle-tailscale/versions` and `kindle-tailscale/koreader-backup` in the USB storage, and the login and the update log in `/var/local/tailscale`. For this reason, a new installation does not need a new login.

To free the space of the kept versions: Delete the folder `kindle-tailscale/versions` over USB.

To delete the login: Delete the folder `/var/local/tailscale` over SSH and remove the Kindle in the Tailscale admin console.

## About this app

Tap **Info** at the foot of the app. The dialog "About this app" shows:

- the version of the package, for example "kindle-tailscale 0.7.0"
- the note that this is an unofficial app, not made, endorsed, or supported by Tailscale Inc. or by Amazon
- the trademarks of Tailscale Inc. and Amazon, and that Tailscale uses the WireGuard® protocol ("WireGuard" is a registered trademark of Jason A. Donenfeld)
- the license of the app: MIT
- a short list of the third-party parts: the Tailscale programs (BSD-3-Clause, downloaded, not in the package), `tun.ko` (GPL-2.0), qrcode-generator (MIT), and tailscale_kual (MIT)
- where the full texts are
- links in the text itself: **MIT license** and **LICENSE** open `LICENSE`, **Changes** opens `CHANGELOG.md`, **Third-party parts** and **THIRD_PARTY.md** open `THIRD_PARTY.md`, **NOTICE.md** opens `NOTICE.md`, each on GitHub (bold and underlined; same question as the links below)
- links to the source code on GitHub, the README, this user guide, troubleshooting and the device list, in the language of the app. A link asks first ("Open in the browser?"), then opens the page in the Kindle's browser; that needs Wi-Fi. Close the browser to come back to the app.

**Close** closes the dialog. The full texts are in the files `LICENSE`, `NOTICE.md`, and `THIRD_PARTY.md`. They are in the package folder `kmc/kpm/packages/kindle-tailscale/` on the USB storage, and in the repository. The license text of `tun.ko` is `kmod/LICENSE-GPL-2.0` in the package folder.
