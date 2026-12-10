# Development

**For whom:** Developers and contributors.
**What you can do after this:** You test changes, build the package, install it on a Kindle, add a language, and publish a release.

## Tools

| Tool | Purpose |
| --- | --- |
| POSIX `sh` | Run tests |
| `shellcheck` (0.10 or newer) | Check scripts |
| `python3` | Create the repository manifest. In the tests: check the JSON of the app server. |
| GNU `tar`, `gzip` | Pack the package |
| optional: `luajit` | Tests of the KOReader proxy |
| optional: `node` | Tests of the app page (`tests/kit-web.js`, `tests/app-web.js`), and that `i18n.js` is valid JavaScript |
| optional: Python `Pillow`, `rsvg-convert`, DejaVu Serif | Draw the app icon with `tools/make-icon.py`, and the test that the icon is made from its symbol |
| optional: a kindle-devkit checkout | Update the app kit with `tools/sync-appkit.sh` |
| optional: a Kindle with SSH | Test on real hardware |
| optional: `docker` or `podman`, `curl`, `python3`, GNU `nm` | Build `tun.ko` for a new kernel, see below |

## Style rules

- Only POSIX sh. The scripts run in busybox ash. No Bash extensions such as `[[ ]]`, `local`, arrays, or `$'…'`.
- All output for the screen goes through `msg KEY ARG …`. Each key needs a line in `package/i18n/en.txt` and in each other language file.
- All absolute paths start with `$KT_ROOT`. The tests set this variable to a test folder.
- The scripts never read `settings.txt` with `.`, only through `setting` and `get`.
- `install.sh` and `uninstall.sh` always end with 0.
- The app page in `package/app/waf/` uses only ES5. The Kindle shows it with WebKit 534. Its texts are in the language files, with the prefix `app.`. `app.js` reads them with `t("key")` (`AK.t` of the kit). Use only literal keys, so `tests/check-i18n.sh` sees them.
- Touch: buttons only with `AK.bindPress` of the app kit, never own `click`, `mousedown` or `touchstart` handlers; never `disabled` (`AK.setActive`); no `kindle:gestures` block in `config.xml`. The kit scrolls the page with the finger and runs a button on `mouseup`. Characters that the Kindle font lacks (for example the pencil U+270E) are SVG images. See [architecture.md](architecture.md).
- The app server `appkit/server.sh` accepts only the actions that `app_route` in `app/api.sh` knows. A new action needs an entry there and a test. Paths and other text come hex-encoded (`AK.hex` in the page, `param_hex` on the server).
- The app kit in `package/appkit/` is not changed here. A fix belongs in kindle-devkit; then copy the kit with `sh tools/sync-appkit.sh <kindle-devkit checkout> [commit]`. The script also copies `tools/make-icon.py` and `tests/kit-web.js` and writes `tools/appkit.sha256`; `tests/run.sh` checks the copy against it (`sh tools/sync-appkit.sh --check`).

## Check and test

```sh
shellcheck -s sh -x package/*.sh package/app/api.sh package/appkit/*.sh package/scriptlets/*.sh tools/build.sh tools/sync-appkit.sh
sh tests/run.sh
sh tests/check-i18n.sh
sh tests/check-docs.sh
```

For each test, `tests/run.sh` builds a fake Kindle in a temporary folder. Placeholder programs replace `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `ps`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd`, `setsid`, `insmod`, `mknod`, and `pidof`. For the KOReader proxy, the tests build a fake KOReader folder. Its `luajit` calls the `luajit` of the computer, and a small stand-in replaces `frontend/dump.lua`. No test changes the real system.

The tests are sorted in groups:

| Group | Checks |
| --- | --- |
| lib | Reading settings, checks, kernel check |
| install | Installation, app entry, registration of the app page, download and checksum |
| start | Start, stop, status, login link, auth key, mode selection |
| autostart | Autostart job and emergency stop; the job is byte for byte `tests/fixtures/kts-autostart.conf` (the job of 0.7), and a job that exists is not written again |
| upgrade from 0.7.1 | With `tests/fixtures/settings-0.7.1.txt`, the 0.7 job and two quick actions: settings, job and scriptlets stay byte for byte; Taildrop stays in `documents/`; a new install uses `/mnt/us/taildrop`; accepted and refused Taildrop folders |
| uninstall | Uninstallation, upgrade, restart of Tailscale after the upgrade |
| stale PID file | `daemon_pid` finds the running tailscaled and repairs the PID file |
| TUN module and DNS | A module loads only for the exact `/proc/version` and with the right SHA-256, the shipped Paperwhite 4 module matches its `sha256` file, `dns_apply` puts `100.100.100.100` first and keeps the Wi-Fi server, `dns_restore` puts the Wi-Fi file back, `mode=auto` is the default; the TUN reasons `ok`, `builtin`, `no_match`, `checksum`, `insmod_failed`, `not_tried`; `kmod-fetch` with a fake `/proc/version` and a `file://` module index (made by `tools/kmod/make-index.sh` when the repository has it): a good module is stored and then loaded, a module with a wrong checksum, an asset name with a path, another index format and a missing index store nothing; the default index URL; `kmod_url` values; the file `version` in the device report |
| taildrop and device name | Taildrop waits with `--wait`, reads the library again only for a folder in `documents/`, refusal with an ACL tag, accepted and refused device names |
| settings | `set_setting` and `json_str` |
| updates | Update, health check, automatic return after a failed version, rollback without download, pause of the automatic update, 2 kept versions, automatic update once a week and with `auto_update=off` |
| KOReader proxy | Refusal while KOReader runs, set and restore of the proxy, other settings stay, backup with time stamp, 5 backups, damaged settings file, OPDS addresses without passwords, KOReader not installed |
| languages | `lang=auto` with and without a matching language file, placeholders, fallback to the key, `write_i18n_js`, `tests/check-i18n.sh` |
| quick actions | `quick-on`, `quick-off`, lists such as `start,status`, refused lists, upgrade with hidden quick actions |
| app server | `appkit/server.sh` with `app/api.sh`: token, `Host`, `Origin`, method, fixed actions, jobs and 409, quick action lists, `probe`, `done`, `catalogs`, `set` with `hostname`, `mode` and `taildrop_note`, `set` of `taildrop_dir` with a hex path, `dirs`, `cancel` of a Taildrop job |
| app launch | `launch.sh app` and `app-watch`: session, port, token, start and end of the server, a newer session stays |
| app page | `app.js` is valid JavaScript; `tests/kit-web.js` (the kit's tests of `appkit.js`: taps, swipes, wheel tick, text fields, dialogs, loading screen, folder picker); `tests/app-web.js` (the Tailscale page on top of the kit in a stand-in page: loading screen, pencil at the device name and the Taildrop folder, Taildrop folder dialog with text field and folder picker, the note for old installs, setup assistant with **Change device name**, quick actions, mode, language, sign out, versions, login card, "no connection" after 10 s); the vendored kit matches `tools/appkit.sha256`; no own event handlers in `app.js`; step `mode` in the setup assistant; library tile 477 × 729 and app icon 240 × 240, made from `tools/icons/tailscale.svg`; GPL text next to `tun.ko`; legal files in the build; no `kindle:gestures`; no `disabled` |

The groups upgrade from 0.7.1, the tests of the Taildrop folder, of the TUN reasons and of the module index are new in 0.8.0. The suite has 421 tests, 126 of them from `tests/kit-web.js` and `tests/app-web.js`. Some tests need optional tools. Without them, the suite skips these tests:

- without `luajit`: the 15 tests of the KOReader proxy that need KOReader's tools
- without `python3`: the JSON check of the app server
- without `node`: the JavaScript check of `i18n.js`, `tests/kit-web.js`, `tests/app-web.js`, and the JavaScript check of `app.js`
- without Pillow: the size check of the icons; without `rsvg-convert` or DejaVu Serif: the check that the icons are made from the symbol

The server tests send a complete HTTP request through stdin to `appkit/server.sh`. They need no network.

`tests/check-i18n.sh` checks the language files, see "Languages" below. `tests/check-docs.sh` checks that all scriptlet names, settings, and package files in the documentation exist.

The tests also run on the Kindle:

```sh
scp -r package tests kindle:/tmp/kts/
ssh kindle 'cd /tmp/kts && sh tests/run.sh'
```

On the Kindle, the KOReader tests use `/mnt/us/koreader/luajit` if no other `luajit` exists.

## Languages

Each language is one file in `package/i18n/`. The scripts and the app use the same file. A new language needs only this file and a flag image. No code changes.

**Add a language:**

1. Copy `package/i18n/en.txt` to `package/i18n/<code>.txt`. The code is the language code with 2 lowercase letters, for example `fr`. For a regional variant, use the form `fr_CA`.
2. In the new file, translate the text after each `=`. Do not change the keys before the `=`.
3. Keep each placeholder `{1}`, `{2}` in the translated text.
4. Set `_name` to the name of the language in this language, for example `Français`.
5. Set `_flag` to the name of the flag image without `.svg`, for example `fr`.
6. The flag images are part of the app kit, in `package/appkit/web/flags/`. If the flag is missing there, add it in kindle-devkit and copy the kit again (`tools/sync-appkit.sh`). The kit also needs a file `package/appkit/i18n/<code>.txt` with its texts; without it, the kit texts stay English, and `tests/check-i18n.sh` reports it.
7. Run `sh tests/check-i18n.sh`.
8. Correct each line that starts with `FAIL`. Repeat step 7 until the script prints "check-i18n: 0 problem(s)".

After the next installation, the language dialog of the app shows the new language. With `lang=auto`, the package uses it on each Kindle whose system language matches the code.

**What `tests/check-i18n.sh` checks:**

- Each language file has `_name` and `_flag`, and the flag image exists.
- Each key of `en.txt` exists in each other language file, with the same placeholders.
- No other language file has a key that is not in `en.txt`.
- Each key in `msg KEY` in the scripts and in `t("KEY")` in `app.js` exists in `en.txt`.
- The texts of the app kit (`package/appkit/i18n/`): each kit file has each key of the kit's `en.txt` with the same placeholders, each language of the app has a kit file, and each `kt("KEY")` in `appkit.js` exists.

A missing translation is an error in the check. On the Kindle, a missing text falls back to English.

**Add a text:** Add the key to `en.txt` and to each other language file. Then run `sh tests/check-i18n.sh`.

## Build

```sh
sh tools/build.sh
```

The result is in `dist/`:

- `kindle-tailscale_<version>.kpkg`: the package, packed with owner 0/0, so that it contains no user name of the build computer. `tools/build.sh` adds `LICENSE`, `NOTICE.md`, and `THIRD_PARTY.md` from the repository to the top folder of the package, and it stops if one of them or `kmod/LICENSE-GPL-2.0` is missing.
- `repo/`: a KPM repository with `manifest.v2.json`
- `kts-install.sh`: installation scriptlet for the quick start

## Install on a Kindle

1. Copy `dist/repo` as `documents/kindle-tailscale-repo` to the Kindle.
2. Run over SSH:
   ```sh
   /var/local/kmc/bin/kpm add-repo file:///mnt/us/documents/kindle-tailscale-repo/manifest.v2.json
   /var/local/kmc/bin/kpm update
   /var/local/kmc/bin/kpm -y install kindle-tailscale
   ```

For an upgrade, increase the version in `package/manifest.json`, build again, copy `dist/repo` again, and run `kpm update` and `kpm -y install kindle-tailscale`. Do not use `kpm upgrade` for this, because it updates all packages.

## Increase the Tailscale version

1. Read the new version at `https://pkgs.tailscale.com/stable/?mode=json` (`TarballsVersion`).
2. Read the checksum at `https://pkgs.tailscale.com/stable/tailscale_<version>_arm.tgz.sha256`.
3. Enter both in `package/tailscale.version`.

## Building tun.ko for a new kernel

A Kindle without TUN in the kernel needs a module for its exact kernel build. `tools/kmod/build-tun.sh` builds it from Amazon's GPL source in a container.

**Inputs:**

- the device report `device-report.tar.gz` from the Kindle, see [compatibility.md](compatibility.md). The script reads `proc_version`, `uname_r`, `config.gz`, and the modules in `modules/`.
- the URL of Amazon's GPL source archive for the firmware of the device. Amazon lists the archives at https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720.
- the MD5 of this archive. It is the S3 ETag that Amazon's server sends for the archive.

**Needs:** `docker` or `podman`, `curl`, `python3`, GNU `nm`, `md5sum`, `sha256sum`. The container is Ubuntu 16.04 with `gcc-arm-linux-gnueabihf` (GCC 5.4.0), see `tools/kmod/Dockerfile`.

> **Caution:** A module that does not fit the kernel can freeze the Kindle. Before a release, load the module on a device with this kernel build and check that the app shows "Mode: tun". The Paperwhite 4 module had this test, see its `SOURCE.txt`.

1. Save the device report on the computer, for example as `device-report.tar.gz`.
2. Run the script:
   ```sh
   sh tools/kmod/build-tun.sh device-report.tar.gz <SOURCE_URL> <SOURCE_MD5>
   ```
3. Wait until the script prints "written:" and the new folder.
4. Read the 3 lines of `verify-crcs.py` above it. Each line with "different" must show 0.
5. Test the module on a device with this kernel build.
6. Add the result of the test to `SOURCE.txt` in the new folder.
7. Run `sh tests/run.sh`.

**What the script does:**

1. It unpacks the report into `tools/kmod/work/report/`.
2. It downloads the source archive into `tools/kmod/work/src/`, if it is not there yet, and checks the MD5. A wrong MD5 stops the script.
3. It unpacks the `linux-*.tar.*` from the archive.
4. It takes `config.gz` from the report as `.config` and sets `CONFIG_TUN=m` with `scripts/config`.
5. It builds the kernel objects in the container with `make -k`. The kernel image itself does not need to link, because Amazon's archive lacks some files.
6. `verify-crcs.py symvers` writes a `Module.symvers` from the `__crc_` symbols of the built objects.
7. It builds `tun.c` as an external module and strips the debug data with `strip --strip-debug`.
8. `verify-crcs.py check` compares the module with the report. A difference stops the script.
9. It writes the folder `package/kmod/<uname -r>_<id>/` with `tun.ko`, `proc_version`, `sha256`, and `SOURCE.txt`. `<id>` is the first 8 hex digits of the SHA-256 of the `/proc/version` text.

**What `verify-crcs.py check` checks:**

- The vermagic of `tun.ko` equals the vermagic of a module from the report.
- Each symbol version (CRC) of the build that the modules of the report also use is equal to the value on the device.
- Each import of `tun.ko` that the modules of the report also import has the same CRC as on the device.
- No import of `tun.ko` has the CRC 0.
- `module_layout` is among the imports that it checked against the device.

If one check fails, the script prints "ERROR" and the symbols and ends with exit code 1. It then writes nothing into `package/kmod/`. If the report has no modules, the check fails with "no reference modules in the report".

The script works in `tools/kmod/work/`. The downloaded source archive stays there for the next run. Do not commit this folder.

## Release

1. Increase the version in `package/manifest.json`.
2. Add to `CHANGELOG.md`.
3. Check, test, build.
4. Search the files in `dist/` and the unpacked package for personal data: email addresses, home paths, real IP addresses, tailnet names.
5. Commit, tag `v<version>`, release with `dist/kindle-tailscale_<version>.kpkg`, `dist/kts-install.sh`, and the folder `dist/repo` as ZIP.
