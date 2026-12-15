# Changelog

All notable changes to this project are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow
[Semantic Versioning](https://semver.org/).

## [0.12.1] - 2026-12-15

<!-- update-action: none -->

The setup assistant after the finger test of 0.12.0: what is optional says so, what runs shows the moving dots, and every choice can be undone. The short link is a fixed address. App kit 3.4 of kindle-devkit 0.8.3.

### Changed

- **The short link is the fixed address `http://<Wi-Fi address>:8765/tslogin`**, without a random code: easier to type and to say. Only `/tslogin` (in any case) leads to the login, once, with a 302 to the current login link; every other path gets 404 and changes nothing, so the counter of 10 wrong codes is gone (and the end reason "too many wrong codes"). The two things that protect the login stay: the person who logs in signs in to a Tailscale account, and after a login through the short link the Kindle shows the account and connects only after **Yes, connect** (with `--shields-up` and no tailnet DNS until then). Someone in the same Wi-Fi who opens `/tslogin` first can only log the Kindle into their own account; the Kindle then shows that account, you tap **No, sign out**, and make a new link. Everything else stays: once, 5 minutes, own subnet only, the listener on the Wi-Fi address only, the temporary firewall rule and every cleanup. "Create a short link?" shows the new address, keeps the warning about a trusted Wi-Fi and says that the Kindle asks you to confirm your account afterwards; the link on the screen says it too. See "Short link" in `docs/en/security.md`.
- **Short link: Hide and Show short link.** The link had one button, **Close link**, which ended it, and afterwards only **New short link** was offered. Now **Hide** shows the QR code and the address again and keeps the link valid, and **Show short link (4 min left)** brings the same link back with its minutes; **End link** (German **Link beenden**) ends it at once. The app never makes a second link while one is valid. Leaving the step of the assistant, closing a dialog or reloading the page never ended the link: it showed again as long as it was valid, which is unchanged.
- **Moving dots wherever something runs** (app kit 3.4). The three dots at the end of a running text appear one after the other, as in **App updates**: "Melde vom Tailnet ab" after **Abmelden** (English "Signing out of the tailnet") and the job name in the message box, "Bitte warten" on the main button ("Please wait"), "Startet" and "Trenne" in the state line ("Starting", "Disconnecting"), and in the assistant "Verbinde" and the QR code line of step 4, "Aktualisiere" in step 3, the KOReader change in step 6, "Teste die Adresse" in step 7 ("Testing the address") and the autostart change in step 9. One timer for the whole page; the dots stop as soon as the state changes, a dialog covers them, or the app goes to the background. An action now shows as running from the tap on: on a Kindle a status takes seconds, and **Abmelden** often ended before any status showed it, so the page stood on "Verbunden" for about 6 s and then jumped to the result (seen in the emulator). The running state ends with the first status asked for after the server started the action, or at once when the server refuses it ("Another action is still running."). Also: while **Create link** waits, the card keeps "The short link is being made" instead of showing **Short link for this Wi-Fi …** again for some seconds.
- **Setup assistant, step 2:** "KOReader ist installiert (optional)" ("KOReader is installed (optional)"); without KOReader "KOReader ist nicht installiert (optional)" with a dashed box, so it does not read as an error.
- **Setup assistant, step 3: a version picker, and damaged programs are downloaded again.** The step lists up to 5 versions (the same answer as the dialog **Versions**: the newest of pkgs.tailscale.com, the installed, the kept and recent ones) and chooses the newest first. **Next** downloads nothing when that version is installed and intact; another version reads **Download and continue** (**Switch and continue** for a kept one, without a download), changes the version like **Versions** with the moving dots and the size, and goes on when the programs are that version and intact. An install now records the SHA-256 of `tailscale` and `tailscaled` (`bin/programs.sha256`); programs that are missing one file, do not run, report another version or have another SHA-256 count as damaged: the step says "The Tailscale programs are damaged; they will be downloaded again." (German "Die Tailscale-Programme sind beschädigt; sie werden neu geladen.") and a change to the same version downloads them again (it said "up to date" before). Without Wi-Fi only the installed version can be chosen; damaged programs then say that Wi-Fi is needed. Checked in the emulator (Paperwhite 4, 5.18.1): one changed byte in `tailscaled` (it still ran and reported 1.106.4) was found by its SHA-256, the step downloaded 1.106.4 again from a local copy of the release, and the new file had the original SHA-256. Hashing both programs took about 1 to 2 s there; the result is kept per file and app session.
- `fetch` gives its download program no stdout and 20 s to connect: a download that never got an answer (no name resolution) kept the answer of **Versions** waiting far past its time limit (over 100 s in the emulator without network; now about 20 s).
- **Setup assistant, step 3** says what is true: with the programs installed "The official Tailscale programs are installed and checked." (German "Die offiziellen Tailscale-Programme sind geladen und geprüft.") and the version; the download text with "about 33 MB, Wi-Fi needed" only when they are missing (finger test: it read as if **Next** would download now).
- **Setup assistant, step 6:** when Tailscale reaches the tailnet over TUN on this Kindle, the step is "KOReader (optional)" with the note "Deine Verbindung läuft auf diesem Kindle über TUN: KOReader erreicht dein Tailnet auch ohne Proxy. Der Proxy-Eintrag ist daher optional. Empfehlung: Überspringen." ("Your connection runs over TUN on this Kindle: KOReader reaches your tailnet without the proxy too. So the proxy entry is optional. Recommendation: skip."), and **Überspringen** is the black button. In proxy mode the step is as before.
- **Setup assistant, step 8** says what quick actions are: entries in the library, next to the app, that run one action without opening the app, for example connect or disconnect Tailscale, and that the choice can be changed in the app at any time.
- **Setup assistant, step 9:** "Tailscale kann nach jedem Neustart deines Gerätes automatisch starten." ("Tailscale can start automatically after every restart of your device."); "Die meisten lassen das aus." is gone. The step shows "Autostart ist an" or "Autostart ist aus", says that turning it off removes the file in the system area again, and offers **Autostart ausschalten** ("Turn off autostart") when it is on: a second run of the assistant could only turn it on before.
- **Setup assistant: every button has its text centred** (**Überspringen**, **Sprache wählen**, **Gerätenamen ändern** and the others were left-aligned).
- App kit 3.4 of kindle-devkit 0.8.3: `AK.dotsHtml`, `AK.syncDots`, moving dots in any cell of the page.

### Fixed

- **After Sign out the page showed "Off" with Disconnect for about 10 s** (seen in the emulator): the status that saw the end of the job still held the state of tailscaled from the middle of it, and the next status came 10 s later. After an action the page now asks once more after 2.5 s.
- **Step 4 of the setup assistant offered Connect while Tailscale was starting** ("Startet" with a black **Verbinden**). It now shows the state with the moving dots and no button until the start is over.

## [0.12.0] - 2026-12-15

<!-- update-action: none -->

TUN modules for the Kindles without TUN, in the module list of the release (no change of the app: **Look for a module** of 0.11.0 reads the list of the release v0.11.0, where the new list and modules can be added).

App kit 3.3 of kindle-devkit 0.8.2: the app keeps its connection while it is open; App updates checks when it opens and says what the app really knows. Login without a camera: the login link to type, and on request a short link in the Wi-Fi.

### Added

- **Module list with 23 kernel builds** (`kmod/`, published as `kmod-index.json` and `tun-*.ko` of the release): Paperwhite 4 5.10.2, 5.10.3, 5.13.7 to 5.17.1.0.3, 5.18.1, 5.18.1.1.1; Kindle 10th gen. 5.11.1, 5.18.1.1.1; Oasis 2 5.16.2.1.1; Oasis 3 5.12.1.1, 5.18.2.1.1 (Linux 4.1.15); experimental: Kindle 8th gen. 5.16.2.1.1 (Linux 3.10.53, no netfilter); Paperwhite 2 and Kindle 7th gen. 5.12.2.2, Paperwhite 3 5.16.2.1.1, Voyage 5.13.6, Oasis 1 5.16.2.1.1 (Linux 3.0.35). 9 new modules, each built from Amazon's firmware package and its own GPL source, on GitHub (`build-tun.yml`) and locally with the same bytes; a kernel build without a module of its own takes one whose imports all have the same CRC in its kernel (or, without modversions, whose own source gives the same bytes). Tested in the emulator on Amazon's firmware (see `docs/en/devices.md`): download in the app, `insmod`, TUN mode, a real login at a throwaway Headscale, ping and HTTP over `tailscale0`. Built but not listed, because the emulator cannot run their firmware: Paperwhite 4 5.10.1.2, Oasis 2 5.9.2, Kindle 8th gen. 5.8.2.1, Oasis 1 5.7.4.
- `tools/kmod/kimage.py kcrcs`: the CRC table of the kernel itself (what `insmod` checks), in the reports from firmware packages; `verify-crcs.py check` compares every import of `tun.ko` with it.
- Emulator scenario `ts_kmod` (optional; sets `kmod` and `oldkmod`): the app's module download against a local index or a published release (`KTS_KMOD_SOURCE`), then a login and traffic over `tailscale0`. `tools/headscale/headscale.sh` now has the DERP server of Headscale in its map, so two nodes in the emulator reach each other (`TS_DEBUG_USE_DERP_HTTP=1`).
- **Login without a camera.** Below the QR code the app shows the login link to type, large, its code in groups of four ("No camera? Type this address in a browser, without the gaps:"). On request (**Short link for this Wi-Fi …**, then "Create a short link?" and **Create link**) it makes a short link for a computer or phone in the same Wi-Fi, for example `http://192.168.1.23:8765/k7m4q`: 5 characters without `0 o 1 l i`, case does not matter, once, 5 minutes, it names its target ("Leads to login.tailscale.com") and only redirects (302) to the current login link. A listener on the Wi-Fi address only and one firewall rule for the own subnet exist only while the link does; they end at its first use, after 5 minutes, after 10 wrong codes, at the login, when the Wi-Fi changes, when the app closes, with **Close link**, **Disconnect** and sign-out, and a killed controller is cleaned up by the next status or request. A Kindle without netfilter (Kindle 8) has no firewall; the listener checks the subnet itself. In the app and in step 4 of the setup assistant. See "Login without a camera" in the user guide and "Short link" in `docs/en/security.md`.
- **"Is this your Tailscale account?"** The short link is plain `http`, so someone else in the Wi-Fi could log the Kindle into their account with it. After a login through the short link the Kindle refuses incoming connections (`--shields-up`), notes account and tailnet, disconnects at once and uses no tailnet DNS; Connect, the autostart and the quick action do not connect. **Yes, connect** connects, **No, sign out** signs out.
- **Own login servers.** The app shows the login link of the `--login-server` in `extra_up_args` (Headscale, for example), as QR code, address and short link. Before, such links were refused ("No login link"). Other links are still never shown.
- **Emulator scenario `ts_shortlink`** (optional, needs podman): the whole short link login with Headscale, a browser on the host through the emulated Wi-Fi, Close link, a killed controller, expiry, the app closing, **Yes** and **No**, and the states during Disconnect.

### Fixed

- **Disconnect showed "Starting …" (German: the QR code of the last login) for a moment** (finger test 2026-12-14). `launch.sh stop` runs `tailscaled -cleanup` after the daemon ended, and the app's status took that process for the daemon: it answered nothing, so the state was "Starting", and the login link of the last login, still on USB storage after a login in the browser, came back. Now the cleanup is never the daemon, the status says "Disconnecting …" while `stop` runs, it has a login link only while a login is needed, and a connected Kindle deletes the link of its last login. Seen in the emulator in the frames of Disconnect (Paperwhite 4, 5.18.1), checked in `tests/run.sh`, the page tests and `ts_shortlink`.
- **"No connection to the app" after leaving the app open for a while.** The app's server stopped 30 minutes after the opening even while the app stayed on the screen. After that, **Neu laden** (in the settings) loaded a page without a server: it said "No connection to the app" in English, above empty rows and button frames (finger test of 0.11.0 on a Paperwhite 4, 2026-12-14). Now the server never stops while the app is in front; it stops when the app leaves the screen, as before. A server that ends while the app is open is started again within seconds on the same port, and the log says so. A page without a server shows only the status card with the error and **Reload**, in the app's language, and **Reload** (also **Neu laden** in the settings, when the session is gone) opens the app again through its library entry, which brings the server back. Checked in the emulator with kindle-devkit's scenario `dk_session` (Paperwhite 4, 5.18.1).

### Changed

- **Moving dots while something runs.** "Updating to X" in the banner and in **App updates**, and "Checking" after **Check now**, end in three dots that appear one after the other, like the loading screen; they stop as soon as the state changes.
- **App updates no longer says "The app is up to date" without a check.** It says **Not checked yet.** before the first check, **The app is up to date.** only after a check that worked (with its time), and **The check on TIME did not work.** after a failed one, with the reason and the last successful check.
- **App updates checks when it opens.** "The app is up to date." only said what the last check found, which could be days old, and invited closing the dialog without a check. Now, with Wi-Fi, opening **App updates** starts a check at once (**Checking** with the moving dots, then the result with its time); it installs nothing, is left out when a check that worked ended less than a minute ago, and a check that already runs is followed, not started twice. Without Wi-Fi it starts no check and says **At the last check on TIME the app was up to date.** with **No Wi-Fi. Switch Wi-Fi on to check.** (German: **Beim letzten Prüfen am ZEIT war die App aktuell.**, **Kein WLAN. Zum Prüfen WLAN einschalten.**). The banner and the library tile never claimed the app was up to date; "Tailscale X is up to date." of **Versions** comes from a fresh look at pkgs.tailscale.com, so it stays.

### Changed (tools)

- `tools/kmod/report-from-firmware.sh` reads the `uImage` of the older packages (Paperwhite 2 and 3, Kindle 7 and 8, Voyage, Oasis 1) and leaves modules over 2 MB out of the report.
- `tools/kmod/build-tun.sh` builds Linux 3.0.35 and 3.10.53 (GCC 4.9, `modules_prepare` without modversions, `oldnoconfig`, `linux-rex.tar.gz`); the Paperwhite 4 module is still rebuilt byte for byte.
- `tools/kmod/make-index.sh` takes several folders (`package/kmod kmod`) and folders with a file `module` (another kernel build, the same asset).

## [0.11.0] - 2026-12-14

<!-- update-action: none -->

App updates that are easier to see and say what to do afterwards (app kit 3.1 of kindle-devkit 0.8.0).

### Added

- **Update banner at the top of the page**: an offered, running, failed or finished app update shows as one line with a state icon and its buttons at the very top of the app.
- **"Update started"**: a tap on **Install** shows a short message at the bottom at once; it blocks nothing and goes away by itself.
- **Actions after an update**: a release can say that the Kindle or the app must be restarted after it (a marker in `CHANGELOG.md`, see "Actions after an update" in `docs/en/development.md`; `tools/build.sh` writes it as a header of `changes-VERSION.txt`). The app then says so before the install and asks, shows **Restart the Kindle to finish the update to X.** with a **Restart** button afterwards, and puts a warning sign on the library tile until the Kindle was restarted (or the app opened again). Releases without the marker, like this one, need nothing.

### Changed

- **The buttons of App updates have icons and centred text**: **What is new**, **Check now**, **Install now**, **Try again**, **OK**, **Close**.

### Fixed (tools)

- `tools/kindle-tap.sh` (development tool, not in the package): **a tap could corrupt the X server's memory and crash the user interface later.** It sent the multitouch tracking ID 4242; Amazon's X input driver (`multitouch.so`) indexes arrays of 16 entries with it, without a range check, so each tap wrote its position and time into the X server's heap (the fault behind the X crashes of a Paperwhite 4 on 2026-12-13 and 2026-12-14, found in the crash cores; the main cause there was the same bug in kindle-devkit 0.7.0). It now uses the ID 9, as kindle-devkit 0.7.1 does. It also appends (`>>`) instead of truncating, so a plain file can stand in for the device in a test, and stops if there is no touch device. Test: `tests/run.sh` reads the bytes it writes and checks every tracking ID. The package itself writes no touch events: after "Application Error" the app kit asks an installed kindle-devkit (`dismiss app-error`), whose 0.7.1 has the fix.

## [0.10.0] - 2026-12-14

Updates of the app itself, and Tailscale stays connected during them.

### Added

- **App updates** (app kit 3 of kindle-devkit). The app compares its version with the newest release of kindle-tailscale (the KPM repository of the GitHub release; another source with `update_url`, `file://` for USB storage and tests) and shows **Update available: X** at the top, with the first lines of what is new, **What is new** and **Install now**. Only with Wi-Fi. A new row **App updates** opens the dialog: installed version, last check, **Automatic update** (`update_auto`: Off, Check only, Install; default Check only), **How often** (`update_check`: daily, weekly, monthly; default weekly), **Check now**. This is separate from the Tailscale programs (`auto_update`).
- **Mark on the library tile** at the bottom right: an arrow while a version is offered, three dots during the update, an exclamation mark after a failed one, a check mark after an update until the app is opened (a day at most).
- **Self-update through KPM** in the background, with the way back: a `.kpkg` of the installed version is saved first, then `kpm update` and `kpm -y install kindle-tailscale`, then a check of the new version (its version, its app server answers, tailscaled runs as before in the same mode and is Running again if it was). If it fails, the saved version is installed again by itself. The page of an open app loads again when it is done. Automatic installs (`update_auto=install`) only when no action of the app runs (Taildrop, an update of the Tailscale programs), the battery has at least 20 % or the charger is connected, the app is not open, and no firmware update or restart runs. Log: `/mnt/us/kindle-tailscale/update/update.log`.
- **Release files**: `tools/build.sh` also writes `changes-VERSION.txt` and `SHA256SUMS` into `dist/repo/`; the release uploads the files of `dist/repo/` as single assets (docs/en/development.md, "Release").

### Changed

- **English first:** `README.md` is the English README, the German one is `README.de.md`. The info dialog links the README in the language of the app. The READMEs show screenshots from the emulator (`docs/images/`). The internal planning notes (`docs/plan.md`) are no longer in the repository.
- **A restart of the user interface no longer interrupts Tailscale.** The autostart job starts on `framework_ready`, which the Kindle emits again whenever the user interface restarts (kindle-devkit's UI watchdog after a white screen, `kdev ui-restart`, Power > Restart user interface). `autostart-run` began with `start_daemon`, whose first step kills tailscaled, so each such restart gave tailscaled a new PID and about 20 s without the tailnet (seen on a Paperwhite 4). Now `autostart-run` keeps a tailscaled that runs with BackendState Running or Starting, starts the DNS keeper again in TUN mode if it is gone, and logs it (`autostart: tailscaled already runs (Running, pid N); kept`); any other state, or no answer within 20 s, starts it as before. Tests with stubs (Running, Starting, NeedsLogin, no answer, none running, DNS keeper with busybox ash) and the emulator scenario `ts_uirestart` (`initctl restart lab126_gui`: with NeedsLogin the job starts tailscaled again, with Running the PID stays).
- **An update of the app no longer interrupts Tailscale.** Up to 0.9.1 `uninstall.sh upgrade` stopped tailscaled and `install.sh upgrade` started it again: about 25 s without the tailnet on every app update. Now tailscaled keeps running (it runs from its copy in `/var/local`), and `install.sh upgrade` starts it again only when the Tailscale programs or the start logic changed (a checksum of both, written at the start: `tsd.stamp`). The DNS keeper and the page of an open app start again from the new package. The mode (TUN, userspace, proxy) stays. The first update from 0.9.1 or older still restarts Tailscale once, because the old `uninstall.sh` stops it.

### Fixed

- **A helper of Tailscale SSH could be taken for the daemon.** With SSH on, tailscaled runs `tailscaled be-child ssh-monitor` processes of the same program, and `pidof tailscaled` lists them too (seen on a Paperwhite 4 as two PIDs; it was one daemon and its helper, not a second daemon). `daemon_pid` took the first PID of `pidof` when the PID file was stale; it now skips children of a tailscaled (also the plain fork before a `be-child` starts), `be-child` processes and PIDs that ended meanwhile. Tests with such a helper, a fork and a vanished PID.
- App kit 3 (kindle-devkit 295def7): **KPM's colour codes in `update.log`** are gone (busybox sed knows no `\x1b`; awk now), and **the tile keeps its mark during the whole update** (KPM's `install.sh` wrote the plain tile for about 2 s before the "running" mark came back; the app entry is now written with the mark at once while an update runs).

## [0.9.1] - 2026-12-13 (not released separately; part of 0.10.0)

Fixes after the finger test of 0.9.0 on a Paperwhite 4.

### Fixed

- **The root file system stayed writable after Autostart on or off on firmware 5.14 and older** (Paperwhite 5 with 5.14.1.1 in the emulator). Amazon's `mntroot` there takes `/` for read-only when "ro" is anywhere in its options, and the kernel shows `errors=remount-ro`, so `mntroot ro` did nothing. App kit from kindle-devkit: if `/` was read-only before and is still writable after `mntroot ro`, the kit runs `mount -o remount,ro /` and logs it ("root file system still writable after mntroot ro: remounted read-only"); a `/` that was writable before stays as it was. Test with such a stand-in `mntroot`; emulator scenario `ts_rootfs` (sets `device` and `full`).
- **Opened again, the app showed its old page and "No connection to the app" at the top until the first answer** (finger test of 2026-12-13 evening, Paperwhite 4), and the loading screen did not show first. App kit 2.1 from kindle-devkit (0.6.1, see its changelog): a closed app stays paused; its server stops, so the requests of the paused page failed and the page drew the connection error in the background. The kit now covers the page with the loading screen when the app is paused (`kindle.appmgr.onpause`), keeps requests until the app is back, and on reopening shows the loading screen until the first answer. The error shows only when the connection really failed: after 10 s without any answer (up to 30 s while an answer is on the way), or at once when the server stops answering later. Tests in `tests/app-web.js` (closed and reopened, really lost after 10 s, waiting request); they fail on the code before.
- **The arrow of "One level up" stayed black** when the button was grey at the top folder of the folder picker (finger test). App kit 2.1: the icon of an inactive button is grey (`opacity`), also the pencil of **Rename**.
- App kit 2.1: a second opening while one runs (quick close and reopen, a second tap on the tile) waits and changes nothing; every step of an opening is logged with its time.
- **"No connection to the app", also after closing and opening it again, and the gear did nothing** (finger test on a Paperwhite 4, 2026-12-13 evening). App kit 2.1 (kindle-devkit 650b5d9) looked for the paused page with `ps`, which on the Kindle (run as root by the library tile) does not list mesquite (user `framework`). So each opening wrote a new `session.js` and started a new server, but brought back the paused page with the port and token of its first opening: on the device the page asked port 46367 with the old token while the server listened on 40919. The settings need the status, so the gear did nothing either. Now the kit finds the page through `/proc` and keeps it with its session (or stops it before the start), and the page itself reads `session.js` again when a request gets no answer and reloads once if the session changed (at most once in 30 s). Tests in the kit's `tests/kit-web.js` and `tests/run.sh` (a `ps` that lists only root's processes, five reopenings), and in `tests/app-web.js` (the page reloads by itself after reopening, without connection the gear and the Reload button work); emulator scenario `ts_reopen` (six openings, each time new connections on the port of `session.js`).
- **The status took about 4 seconds** on a Paperwhite 4: it started the tailscale program six times (about 0.25 s each). Now one `tailscale status --json --peers=false` gives state, address, tag and key expiry, and the version is read once per program file (`$RUN_DIR/tsver`, by inode, size and time). Tests: one start per status, the IPv4 address also when the IPv6 address comes first, a new program file is read again.
- **× on the Taildrop note took about 5 seconds** (finger test): the note waited for the answer, which carries the whole status. Now × hides it at once and stores the choice afterwards; if storing fails, the note comes back. The note about the key expiry works the same way. Tests in `tests/app-web.js`: hidden before the answer, an older status does not bring it back, back on an error, a new expiry date shows it again.
- **"Application Error" when the app was opened again quickly** (seen on a Paperwhite 4 on 2026-12-13 at 16:15: mesquite did not register within 12 s right after the earlier instance was stopped). App kit 2.1 (kindle-devkit): opening keeps a paused page instead of unloading it, otherwise waits until the earlier instance ended (at most 15 s), and if the start still fails, closes "Application Error" once (with kindle-devkit's `dismiss app-error`, if kindle-devkit is installed) and starts once more; both are logged. Checked in the emulator with the kit app of kindle-devkit: 10 quick close-and-open cycles, no error.
- **The settings (gear) could not be scrolled** (finger test): they are longer than the screen. App kit 2.1 (kindle-devkit): every dialog of the kit scrolls with the finger now, like the page; a redraw (a chosen option) keeps the place. Test in `tests/app-web.js`: a swipe over the settings scrolls them and presses nothing.
- **New folder and Rename in the folder picker said "This name is not allowed"** for every name (for example `test` in `/mnt/us`). The page sent its cache buster as `n`, the same name as the folder name, and the server took the last one. Fixed in the app kit 2.1 (kindle-devkit 0.6.1): the cache buster is `_`, and the server refuses a parameter given twice. A test sends the URLs that the page builds for `test`, `Testordner` and a rename to `Neue Bücher 2` through this app's server.
- **Tailscale Start on a running Tailscale** said "Starting Tailscale …" and started tailscaled again. Now it changes nothing and says "Tailscale is already running. Mode: tun" (or `userspace`); still only one tailscaled runs. The app's **Connect** does the same. After a changed setting (device name, SSH, mode, tun module) the app uses the new action `restart`, which starts tailscaled again as before. **Tailscale Stop** on a stopped Tailscale says "Tailscale is already off."
- `launch.sh allow-old-kernel` on Linux 2.6 said "This Kindle has Linux 3.2 or newer and needs no permission". It now says that Tailscale does not run on this Kindle and that allowing it changes nothing (exit code 1); 2.6 stays refused.
- `tests/run.sh` left stub `tailscaled` processes running (62 were found after earlier runs). The stubs end when their test folder is gone, the suite cleans up on every exit (trap), and a last check makes sure that no process of the suite is left over.

### Changed

- **Taildrop folders with spaces and umlauts** (decision after the finger test): `taildrop_dir` follows the rules of the kit's folder names per part, for example `/mnt/us/Hörbücher/Kinder 2`. Not allowed: control characters, `\ : * ? " < > |`, a part that starts or ends with a dot or a space (so no `.`, `..` or hidden folders), `//`, more than 512 bytes; the folder must stay in `/mnt/us` on disk, also through links (checked at every use). Before, only `A-Z a-z 0-9 . _ - /` passed, so folders made with **New folder** could not be chosen. The path is quoted at every use; `set_setting` of the app kit 2.1 writes it to `settings.txt` exactly (it used sed, where `&` broke the value). If the folder cannot be created, Taildrop says so instead of waiting. Tests: valid and refused paths, the hex transport, a round trip through a settings file with BOM and CRLF, a link out of `/mnt/us`, and a received file in a new folder with a space and umlauts (stub).
- **Settings > Advanced**: the tun.ko choices are in the order Automatic, Do not use tun.ko, Own tun.ko, then **Choose a tun.ko file …**.
- **Choose a folder …** (in the Taildrop folder dialog and in the Taildrop note) has a folder icon and is marked as the next step: a black button. In the folder dialog **Save** becomes the black button once a folder was chosen. **One level up** in the folder picker has an arrow (app kit 2.1).

### Added

- **Links in the info dialog** (user request): the source code on GitHub, the README, the user guide, troubleshooting and the device list, in the language of the app (`docs/en/` or `docs/de/`). A link asks first, then opens the page in the Kindle's browser (app kit 2.1 `AK.openUrl`: `app://com.lab126.browser?view=URL`, checked in the emulator); it needs Wi-Fi. The documents are not copied into the package: the GitHub pages are always current and need no Markdown renderer in the Kindle's old WebKit.
- **Links in the words of the info dialog** (finger test of the info dialogs 2026-12-13, user request): **MIT license**, **Changes**, **Third-party parts**, and in the lines about `tun.ko` and the full texts **LICENSE**, **NOTICE.md** and **THIRD_PARTY.md** open `LICENSE`, `CHANGELOG.md`, `NOTICE.md` and `THIRD_PARTY.md` on GitHub (German: **MIT-Lizenz**, **Änderungen**, **Teile von Dritten**), after the same question as the link buttons. App kit 2.1 from kindle-devkit 0b24451 (`AK.linkText`, `AK.repoLinks`, `AK.repoFile`); the words are bold and underlined, run on mouseup like every button and are never `disabled`. `tests/check-i18n.sh` checks that every language has the same links; tests in `tests/app-web.js` (each word opens its file, Cancel, the link buttons still work, German).
- **WireGuard notice** (user request): "Tailscale uses the WireGuard® protocol. WireGuard is a registered trademark of Jason A. Donenfeld." in `NOTICE.md` (trademarks, English and German), `THIRD_PARTY.md` (Tailscale programs) and the trademark text of the info dialog.
- **Reload** (app kit 2.1): with "No connection to the app" the page shows **Reload** instead of **Connect**; the settings have **Reload** at the end and open also without a connection (the reason and **Reload**). It loads the page again without closing the app. `launch.sh app-reload` (and `kdev app reload kindle-tailscale` of kindle-devkit) asks the open page to reload.
- **Show hints again** in the settings (section **Notes**) and `launch.sh hints-reset`: closed notes show again, also the note about the Taildrop folder, now for every folder (`taildrop_note=again`: the folder and whether the library shows its files), and the key expiry note (`expiry_note=show`).
- `launch.sh restart` and the app action `restart`.
- **Development tools in one place.** `tools/dev-requirements.tsv` lists every tool of the checks (lowest version, version in CI, required or optional, what is skipped without it, Arch and Debian packages). `tools/dev-check.sh` shows which are there and which tests are skipped without the others; it exits with 1 if a required tool is missing. `tools/check-all.sh` runs all checks (`--fast`: lint, texts, docs, vendored kit, shared files; `--full`: also `tests/run.sh` with the busybox 1.28.3 and 1.34.1 of the Kindles; `--emu`: also the emulator) and ends with a summary with the number of skipped tests; `--strict` makes every skip a failure. `tools/dev/Containerfile` (Ubuntu 24.04, fixed versions, both busybox versions built from source) runs `check-all.sh --strict` with nothing skipped; `.github/workflows/check.yml` does it on every push and pull request (not run on GitHub yet). The files come from kindle-devkit and are the same there; `tools/sync-devtools.sh` copies and checks them.
- `tests/run.sh` prints `skip - GROUP: needs TOOL` for each block of tests that cannot run (before, most were left out without a word), and its last line counts them.

## [0.9.0] - 2026-12-10 (not released separately; part of 0.10.0)

### Fixed

- **Library tiles that did not finish (DNS keeper).** In TUN mode, `launch.sh start` started the DNS keeper with `sys setsid sh launch.sh dns-keeper … &`. `sys` is a shell function, so busybox ash forked a shell for it that waited for the keeper and still held a copy of the caller's output. The library launcher reads the output of **Tailscale Start** to the end, so the tile did not finish while Tailscale ran (seen with the real launcher in the emulator). The keeper, the weekly update after a connect, and the session watcher of the app now start with `ak_spawn` of the app kit 2.1 (no shell stays behind, and no descriptor of the caller reaches the program, also on busybox 1.28); `tailscale up` for the login link starts as a program, not through a function. Tests: `launch.sh start` in TUN mode through a pipe with busybox ash ends while the keeper runs (failed with the code of 0.8.0), and no package script starts a shell function in the background.
- **Taildrop note: "Choose a folder …" did nothing visible.** The button of the note for installs before 0.8.0 ("Use own folder") switched to `/mnt/us/taildrop` without a dialog; in the finger test it looked as if it did nothing. It is now **Choose a folder …** (with the pencil) and opens the same dialog as **Change** at "Target folder", with `/mnt/us/taildrop` filled in. A test taps it and checks that the folder dialog and its folder picker open; the code of 0.8.0 fails it.
- `tools/build.sh` packed the members as `./manifest.json` etc. KPM 0.2.2, which jb.sh 2.2.1 installs, refuses that. The members are now named without `./`, and the build stops if one starts with `./` or `/`. `DIST=<folder>` builds elsewhere. Checked: KPM 0.2.2 installs the 0.9.0 package in the emulator.
- The "kernel too old" message showed `{1}` on busybox 1.28 (firmware 5.12 and 5.13, the devices it is for): fixed in the app kit 2.1 (`msg`).

### Added

- **System TUN first.** Before it loads or downloads anything, `tun_ready` checks: TUN in the kernel (`/proc/misc`, `CONFIG_TUN=y` in `/proc/config.gz`), a tun module that is loaded already, and a `tun.ko` of the system below `/lib/modules/<uname -r>/` (Amazon may ship one, or the user patched the firmware), which it loads with `modprobe` or `insmod`. New TUN reasons `system_module`, `compatible`, `custom`, `off` and `custom_missing`; the settings show each in plain words. **Look for a module** downloads nothing when the system has TUN ("This Kindle has TUN itself").
- **Module matching by vermagic and CRCs.** A module of the package fits if its `proc_version` is exactly `/proc/version` (fast path) or if its vermagic and the CRCs of the kernel functions it imports match the running kernel. The Kindle has no list of its CRCs (`/proc/kallsyms` of 4.1.15 has no `__crc_` symbols, checked in the emulator), so the package reads them from the `__versions` sections of the system's modules (`ko_versions`, `kernel_modinfo`, busybox `od`/`awk`, kept per `/proc/version` in `/var/local/kindle-tailscale/kmod/kernel/`). `module_layout` must be among the compared symbols. The kernel checks all of them again at `insmod`; in the emulator it refused copies of the module with one changed CRC (`printk`, `module_layout`, and `register_netdevice`, which no system module imports) and with another vermagic, without harm. Result: on a Paperwhite 4 with 5.18.1.1.1 (only the build time in `/proc/version` differs) the bundled 5.18.1 module loads without a download (emulator: reason `compatible`, `tailscale0` up).
- **Module index format 2** (`tools/kmod/make-index.sh`): each module also has `vermagic` and `imports` (`name:crc,…`, from `verify-crcs.py imports`). `kmod-fetch` takes the entry for exactly this `/proc/version`, else one whose vermagic and imports fit, and checks the downloaded file again. Format 1 is still read.
- **Settings page** with a gear (SVG) top right of the status card, section **Advanced**: **TUN module (tun.ko)** with **Automatic**, **Own tun.ko** and **Do not use tun.ko** (new setting `tun_module=auto|custom|off`). **Choose a tun.ko file …** picks a folder with the kit's picker, lists its `.ko` files with the result of the check (server action `kofiles`), shows the vermagic of the file and of this Kindle, and takes only a file that fits (`kouse`: copy to `/var/local/kindle-tailscale/kmod/custom/` with SHA-256, `/proc/version`, vermagic and path). A text file, another vermagic or other CRCs are refused with a plain message. A module of the package that the setting no longer allows is removed with `rmmod` at the next connect. A running Tailscale connects again after a change.
- **Device rule**: supported is KPM platform `kindlepw2` or `kindlehf` and Linux 3.2 or newer. **Linux 3.0 and 3.1 are experimental** (Paperwhite 2 and 3, Kindle 7th gen., Voyage, Oasis 1): `install.sh` installs with the warning "Experimental: this Kindle has Linux 3.0. Tailscale is released for Linux 3.2 and newer only. It may run, but it is not tested.", and Tailscale starts only after the user allowed it once (new setting `old_kernel=ask|allow`; app note **Use anyway …** with a two-step confirmation; `launch.sh allow-old-kernel`). Older kernels stay refused: "This Kindle has Linux 2.6 – Tailscale needs at least 3.2." (with the kernel release; `install.sh` installs no programs and keeps the package so the app can explain).
- Kernels without netfilter (Kindle 8th gen., Linux 3.10): TUN mode sets no `iptables` rules and writes a line to the log.
- **App kit 2** (kindle-devkit, kit 2.1): the loading screen is in the HTML, so the page never shows unloaded; the kit's dialogs report **Cancel** (`onCancel`), the app no longer polls `AK.dialogOpen()`; the Taildrop folder picker has **New folder** and **Rename** (server actions `mkdir`, `rename`).
- **Quick action tiles** with their own symbol (`tools/icons/qa-*.svg`) and the small app symbol at the bottom right, made by `tools/icons.sh` with `make-icon.py --badge`.
- README and `docs/*/compatibility.md`: device list in four groups (TUN built in, module of the package, maybe or later, not supported), each entry marked as tested on the device, in the emulator, or from the firmware.
- Emulator tests in `tests/emulator/`: the package built from the working tree runs on emulated Kindles (eink-emulator, Amazon's firmware, jb.sh with KPM 0.2.2 and a newer KPM) through install, userspace and TUN mode, the library tiles through the jailbreak's launcher, app, autostart, upgrade and uninstall, and on Linux 3.0 the experimental path (install with the warning, start refused until `launch.sh allow-old-kernel`, then `NeedsLogin`); `matrix.py` runs the scenarios over the pinned firmware rows of `firmware.tsv`. The emulator and the firmware are fetched into `~/.cache/kindle-emu`, not into the repository.
- Tests: 586 (447 in 0.8.0).

## [0.8.0] - 2026-12-10 (not released separately; part of 0.10.0)

### Changed

- The app is built on the app kit of kindle-devkit (`package/appkit/`, copied unchanged from kindle-devkit commit c04b4a2 by `tools/sync-appkit.sh`; `tools/appkit.sha256` and a test keep the copy unchanged). Touch handling, buttons, loading screen, dialogs, the language and quick action dialogs, the app server and its checks, the session, settings, texts, the registry entry, autostart and quick actions now come from the kit. kindle-tailscale and kindle-devkit share one touch and server code, so a fix is made in one place. `app/server.sh` became `app/api.sh` with only the actions of the app. About 860 lines less of own code in `lib.sh`, `launch.sh`, the app server, `app.js` and `app.css`.
- Loading screen: the kit's normal block instead of the fixed overlay. WebKit 534 on the Kindle did not paint the overlay while the page loaded, and the page showed through. The screen also shows the name "Tailscale".
- The app server takes a parameter only if all its characters are allowed (before: cut at the first other one); `probe` decodes the address as UTF-8 hex with the kit's checks.
- Library entry **Tailscale**: a portrait tile with the symbol and the name "Tailscale", like the entry of Jobman, made by `tools/make-icon.py` from `tools/icons/tailscale.svg`. The symbol (three connected nodes) stays; it is not the Tailscale logo. The loading screen uses the same symbol as a square `app.png`.
- Test hooks: `KTS_AUTOTEST` is now `AK_AUTOTEST` (a comma list of element ids, or `scroll-N`), `KTS_WATCH_WAIT` is `AK_WATCH_WAIT`. The page reads `AK_SESSION` and `AK_I18N`.
- The module folder of the Paperwhite 4 is now `package/kmod/4.1.15-lab126_a45d9def/`, named like `build-tun.sh` names new folders: kernel release and the first 8 hex digits of the SHA-256 of `proc_version`. It also has a file `firmware`. The package finds modules by `proc_version` and `sha256`, not by folder name.
- `build-tun.sh` accepts the report file `version` (first line of `/etc/version.txt`). With `firmware` and `version` in the report, it refuses a source key of another build.
- `build-tun.sh` takes a key from `sources.tsv` instead of URL and MD5, refuses reports with unexpected files or links, runs docker with the user ID of the caller, and builds the module in `/tunext` in the container. With this, it builds the shipped Paperwhite 4 module byte-identically from the device report.

### Added

- Taildrop target folder: the row "Target folder" shows the folder and whether the library shows its files. **Change** (with a pencil) opens a dialog with a text field and the kit's folder picker. The server takes `set?k=taildrop_dir` with a hex path and checks it like `settings.txt`. New installs receive into `/mnt/us/taildrop`. Installs before 0.8.0 keep `/mnt/us/documents` (`install.sh` writes it if the line is missing) and see a note once with **Use own folder**. The library is read again after Taildrop only if the folder is in `documents/`.
- New setting `taildrop_note`; the status has the fields `taildrop_dir` and `taildrop_note`; new server action `dirs` for the folder picker.
- Pencil icon (kit `edit.svg`) at the device name on the main page and on **Change device name** in the setup assistant.
- TUN reason: the loader records why TUN works or not (`ok`, `builtin`, `no_match`, `checksum`, `insmod_failed`, `not_tried`) in `/tmp/kindle-tailscale/tun_reason`; the status has the field `tun_reason`. Before, a Kindle without a matching module fell back to proxy mode silently.
- TUN note in the app, when the mode is `auto` or `tun` and TUN could not start: "No matching TUN module for this firmware. Proxy mode is active", with **Write device report** (server action `report`; text on sending it as a GitHub issue, no serial number) and **Look for a module** (action `kmod-fetch`).
- Module index: after the tap, the app loads `kmod-index.json` (format 1 of `tools/kmod/make-index.sh`) from the release of the installed version, or from the new setting `kmod_url` (`https://` or `file:///`), takes the entry for the SHA-256 of `/proc/version`, downloads the module, checks size and SHA-256, and stores it in `/var/local/kindle-tailscale/kmod/<name>/`, where the normal loader finds it. A wrong module is deleted, nothing is stored. A failed download (for example HTTP 404 while the project is not public) shows the address and changes nothing.
- The device report has a new file `version` (first line of `/etc/version.txt`, the firmware build number that names Amazon's source archive).
- Tests: the autostart job is byte for byte the job of 0.7 (`tests/fixtures/kts-autostart.conf`), an upgrade from 0.7.1 keeps settings, job and quick actions byte for byte, Taildrop folder rules and server actions, `tests/kit-web.js` (the kit's tests of `appkit.js`) and `tests/app-web.js` (the Tailscale page on the kit in a stand-in page), TUN reasons, the module index with a fake `/proc/version`, a `file://` index, a good and a bad module, and the index that `tools/kmod/make-index.sh` writes from `package/kmod/`, read by `kmod-fetch`. 447 tests.
- GitHub workflow `build-tun.yml`: builds `tun.ko` from a device report on `ubuntu-latest`, checks the symbol versions against the device, and uploads the module folder as an artifact. A maintainer starts it by hand with the report from the branch `kmod-reports` and a key from `tools/kmod/sources.tsv`.
- `tools/kmod/sources.tsv`: Amazon GPL source archives with direct URL, MD5, and size. First line: firmware 5.18.1, build 4417610025 (Paperwhite 4).
- `tools/kmod/make-index.sh`: writes `kmod-index.json` and the release assets `tun-<folder>.ko`, sorted and without time stamps. The format is in `docs/en/development.md`, "Module index".
- `verify-crcs.py vermagic MODULE` prints the vermagic of a module.
- `tools/kmod/report-from-firmware.sh` and `tools/kmod/kimage.py`: make the device report from Amazon's firmware update package `update_kindle_*.bin`, so a module can be built before anybody sends a report. KindleTool unpacks the package; `tools/kmod/build-kindletool.sh` builds it at a fixed commit (external program, GPL-3.0, not part of the repository). For the Paperwhite 4 with 5.18.1 the report equals the device report, and the built `tun.ko` is byte-identical to the shipped one.
- `tools/kmod/firmware.tsv`: firmware packages with URL, SHA-256, size, and the key of the GPL source. Lines: Paperwhite 4 with 5.18.1 and 5.18.1.1.1.
- `sources.tsv`: firmware 5.18.1.1.1, build 4769680023 (Paperwhite 4).
- `build-tun.yml` takes the report from a firmware package as well (`from=firmware`, `firmware=<key>`).

## [0.7.1] - 2026-12-09

### Fixed

- Tailscale stopped when a USB cable was plugged in. The Kindle takes the USB storage away then, and tailscaled, which ran from that storage, crashed with SIGBUS (seen on a Paperwhite 4). tailscaled now runs from a copy in `/var/local/kindle-tailscale-bin` (about 38 MB), refreshed when the program changes. Without enough space it runs from USB storage as before.

### Added

- The kernel configuration that `tun.ko` was built with (`package/kmod/<kernel>/config.gz`), so the GPL source for the module is complete with Amazon's archive and the build script.

## [0.7.0] - 2026-12-09

### Added

- Network mode in the app: the row "Network mode" shows the setting and the mode in use ("In use now: TUN (all programs)"). Its dialog offers Automatic (recommended), TUN (all programs), and Proxy only (userspace), each with one line of explanation. A change while Tailscale runs connects again.
- Setup assistant step 5 "Network mode", after "Log in": the setting, the mode in use, an explanation of the automatic mode, and the dialog. The assistant now has 9 steps.
- App server: `set` accepts `k=mode` (`auto`, `tun`, `userspace`). The status has the new field `mode_setting`.
- Button **Info** at the foot of the app: unofficial app, trademarks, license (MIT), short list of third-party parts, version.
- `NOTICE.md` (unofficial app, trademarks; English and German) and `THIRD_PARTY.md` (every third-party part with author, license, and source; for `tun.ko` the corresponding source, the rebuild, and a written offer).
- `package/kmod/LICENSE-GPL-2.0`: the full GPL-2.0 text ships with `tun.ko`. `tools/build.sh` adds `LICENSE`, `NOTICE.md`, and `THIRD_PARTY.md` to the package and stops if a legal file is missing.
- Tests for `set` with `mode`, for the loading logic (`viewState`), and for the app page and the legal files. 225 tests.

### Changed

- Loading screen at the start: the app icon and 3 dots that appear one after another (a step every 600 ms, no smooth animation, for e-ink). Before, the app showed "No connection to the app" until the first status arrived. Now this message comes only when the app server has not answered for about 10 seconds, or when it stops answering later.
- While loading, the app asks for the status every 2 seconds.
- READMEs start with the note that this is an unofficial app, with links to `NOTICE.md` and `THIRD_PARTY.md`.
- The test hook `KTS_AUTOTEST` also accepts `b-mode` and `b-info`.

## [0.6.0] - 2026-12-09

### Added

- TUN for every program, also on Kindles whose kernel has no TUN driver. The package ships `tun.ko` for known Kindle kernel builds (`package/kmod/`) and loads it with `insmod` into memory only, if `/proc/version` matches exactly and the SHA-256 is right. First module: Kindle Paperwhite 4, firmware 5.18.1 (Linux 4.1.15-lab126), built from Amazon's GPL source and checked against the symbol versions of the device.
- New default `mode=auto`: TUN if possible, else userspace. The proxy on 127.0.0.1:1055 stays in both modes.
- Tailnet names for every program in TUN mode (`tun_dns=on`): Tailscale's resolver 100.100.100.100 goes first into `/var/run/resolv.conf` (tmpfs), the Wi-Fi DNS stays as fallback, with the tailnet search domain; a keeper re-applies it after Wi-Fi reconnects, Stop restores the Wi-Fi file.
- `kpm launch kindle-tailscale report`: device report for new kernels (no serial number).
- `tools/kmod/`: reproducible build of `tun.ko` from Amazon's source in a container, and `verify-crcs.py` to compare symbol versions with the device.

### Fixed

- Scrolling the app with a finger was very slow. The Kindle touch driver sends a swipe as one tick of the mouse wheel, and WebKit scrolled only 40 px for it, however far the finger moved. The page now follows the finger.
- A swipe that started on a button also pressed the button. A button now runs when the finger lifts, and only if the finger did not move.
- The app showed "Off" while Tailscale ran, when the PID file was stale after two starts at the same time. The running tailscaled is now found and the file repaired. A missing mode file is derived from tailscaled.

### Changed

- Test hook `KTS_AUTOTEST` sends `mousedown` and `mouseup`.

### Notes

- Existing installations keep their `mode` setting. Set `mode=auto` to use TUN.

## [0.5.2] - 2026-12-09

### Changed

- The status card shows the key expiry: "Login expires on …", "Login does not expire" or "… (ACL tag)".
- The key expiry note names the way in the admin console: Machines → search for the device name → menu with three dots → "Disable key expiry". (The Kindle font has no ⋮ character.) It has a close button; it comes back when the expiry date changes (setting `expiry_note`).

## [0.5.1] - 2026-12-09

### Fixed

- After **Sign out**, the main button showed **Disconnect**. tailscaled still runs then, but without a login. The button now shows **Connect**, which leads to the login with the QR code.

## [0.5.0] - 2026-12-09

### Added

- Sign out of the tailnet from the app, with a confirmation dialog that names the consequences (new login, new owner, tags removed). This is also the way to remove an ACL tag.
- Key expiry note: without an ACL tag, the app and the setup assistant show the expiry date of the login and how to turn key expiry off.

### Fixed

- The hint "The QR code is being made" showed on every connect; now only when a login is needed.
- The device name button is inactive while an action runs.
- The app showed English texts until the first status arrived; the session now carries the language.

### Changed

- American spelling "canceled" in English texts; an unused text key is removed.
- Documentation: the 30-minute limit applies to the app server only, Tailscale stays connected; a PC or laptop webcam with QR software (for example CoBang) can scan the login code.

## [0.4.0] - 2026-12-09

### Added

- Status icons: a check mark for connected, an X for off, dots while starting, an exclamation mark when a login is needed. In the app and in the setup assistant.
- While the login link is fetched, the app shows "The QR code is being made".
- Device name: change the name of the Kindle in the tailnet from the app (row "Device name") and in the assistant (step "Log in"). Letters, digits and "-", up to 63 characters.
- Taildrop waits up to 5 minutes for files, and the button changes to "Cancel" while it waits.

### Changed

- Taildrop is not possible on a Kindle with an ACL tag: Tailscale only sends files between devices of the same user. The app says so and does not offer the button.

## [0.3.1] - 2026-12-09

### Fixed

- **Turn on autostart** in the setup assistant now asks for a second tap, like the main screen.
- Uninstall puts the old KOReader proxy values back (if KOReader is closed), so KOReader does not point to a proxy that no longer exists.
- The versions dialog offers the newest version from pkgs.tailscale.com and says so when it cannot reach it.
- Messages point to the button **Versions**, not to a button **Update** that the main screen no longer has.
- `onboarding` is in `settings.default`.

### Changed

- Step 6 of the setup assistant is called "Test a book server (optional)".
- The version list is called "Choose another version", because it can also hold newer kept versions.
- Documentation for 0.3.0 and 0.3.1 in German and English.

## [0.3.0] - 2026-12-09

### Added

- Setup assistant in the app: language, checks, Tailscale programs, login with QR code, KOReader proxy, test of a book server through Tailscale, quick actions, autostart. It opens on the first start and from the button at the foot of the app.
- Automatic update of the Tailscale programs (`auto_update=weekly`, default), with a health check: if the new version does not reach "Running" within 45 seconds, the version before comes back without asking.
- Version dialog: update, switch the automatic update, go back to one of 2 kept versions or download an older one with checksum. A manual rollback pauses the automatic update.
- Quick actions one by one: `quick_actions` takes `on`, `off` or a list such as `start,stop`; the app has a dialog with one checkbox each.
- Language files in `package/i18n/` for the scripts and the app. A new language is one file and a flag image. `lang=auto` (default) follows the Kindle system language. Language dialog with flags. `tests/check-i18n.sh` checks that every language is complete.
- KOReader proxy: the app enters `http://127.0.0.1:1055` in KOReader with KOReader's own serializer, after a time-stamped backup, and Undo puts the old values back.

### Fixed

- A real finger tap crashed the app on a Paperwhite 4. The app config no longer turns on Kindle gestures.
- Reopening the app quickly could end the new session.

## [0.2.3] - 2026-12-09

### Fixed

- The app crashed with "Softwarefehler" / "Application Error" after a tap on Disconnect. Kindle WebKit 534 crashed (SIGSEGV) when the page disabled a focused button. Buttons now react on mousedown without focus and are never disabled; inactive buttons are dashed and ignore taps.

### Added

- `tools/kindle-tap.sh`: development tool for on-device tests.
- Test hook `KTS_AUTOTEST` for `launch.sh app`: presses one control after 4 seconds.

## [0.2.2] - 2026-12-09

Versions 0.2.0 and 0.2.1 were test builds. Tested on a Kindle Paperwhite 4 with firmware 5.18.1: the app opens in approximately 4 seconds; a request without a token or with an `Origin` header gets 403; `zbarimg` decodes the QR code on the e-ink screen to the login link; the app server does not run after the app was left.

### Added

- App "Tailscale": one library entry (`kts-app.sh`, with an icon) opens a Kindle web app (WAF) from `package/app/waf/`. The app shows the state, address, device, mode, and proxy, and has a Connect/Disconnect button, Taildrop "Receive", Tailscale programs "Update", and switches for autostart, quick actions, Tailscale SSH, and language.
- Login with a QR code: when a login is necessary, the app shows a QR code of the login link and the link as text. The QR code is made on the Kindle with `qrcode.js` by Kazuhiko Arase (MIT).
- App server `app/server.sh`: busybox `tcpsvd` on `127.0.0.1` with a random port (40000-49999) and a random token of 32 hex digits in `session.js`. It accepts only `GET`, the right `Host`, no `Origin` header, the token, and a fixed list of 9 actions. Answers have no CORS header. Long actions run as background jobs, one at a time (409 otherwise).
- A watcher stops the app server and deletes `session.js` when the app leaves the screen, after 30 minutes at the latest.
- The app page is registered in `/var/local/appreg.db` and copied to `/var/local/mesquite/kindle-tailscale/`. Neither is in the root file system.
- Autostart in the app needs a second tap on On within 10 seconds.
- Setting `quick_actions` (default `off`), the app switch, and `launch.sh quick-on` / `quick-off`.
- Tests for settings, quick actions, the app server, and the app launch. 111 tests in total.

### Changed

- By default, the library shows only the entry "Tailscale". The 7 single scriptlets (Start, Stop, Status, Taildrop, Update, Autostart on, Autostart off) are now "quick actions" and are hidden by default. The library needs 1 to 2 minutes to show a change.
- The setting `lang` also sets the language of the app.
- Screen messages point to the app, for example "Open the app Tailscale and tap Update".
- Uninstall also removes the app page and its registration.
- The documentation describes the app as the main way and the quick actions as the alternative.

### Fixed

- After the app opens again, it does not show the output of an old job anymore.
- An upgrade now starts Tailscale again if it was running before the upgrade.

## [0.1.2] - 2026-12-09

First release. Versions 0.1.0 and 0.1.1 were test builds on a Kindle Paperwhite 4.

### Added

- KPM package for `kindlehf` and `kindlepw2`, with a kernel check at run time (Linux 3.2 or newer).
- Scriptlets: Start, Stop, Status, Taildrop, Update, Autostart on, Autostart off.
- Userspace mode with SOCKS5 and HTTP proxy on `127.0.0.1:1055`. Optional TUN mode with fallback.
- Login with a link on screen or with an auth key file. The key leaves USB storage at the next start.
- Node state in `/var/local/tailscale`, logs in tmpfs.
- Tailscale programs: adopted from older setups, from a USB archive or downloaded, always checked with SHA-256.
- Optional autostart with a kill switch file.
- Settings file with validation.
- Documentation in German and English for 8 groups of readers.

### Fixed during device tests

- busybox `pgrep -x` and `pkill -x` do not find tailscaled on the Kindle. Start and stop now use `pidof`.
- Start waits until a stopping tailscaled frees the proxy port.
