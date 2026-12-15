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
| optional: Python `Pillow`, `rsvg-convert`, DejaVu Serif | Draw the app icon and the quick action tiles with `sh tools/icons.sh` (calls `tools/make-icon.py`; symbols in `tools/icons/`: `tailscale.svg` and `qa-*.svg`), and the test that the icons are made from their symbols |
| optional: a kindle-devkit checkout | Update the app kit with `tools/sync-appkit.sh` |
| optional: a Kindle with SSH | Test on real hardware |

`tools/dev-requirements.tsv` lists every tool of the checks with its lowest version, the version of the development container, what is skipped without it, and the Arch and Debian packages. `sh tools/dev-check.sh` shows which of them this computer has (see "All checks in one run" below).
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

### All checks in one run

```sh
sh tools/dev-check.sh            # which tools are there, which tests are skipped without the others
sh tools/check-all.sh --fast     # static checks, about 15 s
sh tools/check-all.sh            # --full: also tests/run.sh twice, about 6 min
sh tools/check-all.sh --strict   # a skipped test counts as a failure (CI)
```

`tools/dev-check.sh` reads `tools/dev-requirements.tsv` and prints each tool with its version, or what is missing and which tests are skipped without it. It exits with 1 if a required tool is missing.

`tools/check-all.sh` runs every check and ends with a summary: each step with its time, the tests passed, failed and skipped, and the reason of each skip. The profiles:

- `--fast`: `tools/dev-check.sh`, `shellcheck` (the command above, and the other scripts at severity warning), `ruff` with `tools/dev/ruff.toml`, `actionlint` for `.github/workflows/`, the versions of the Containerfile, `tests/check-i18n.sh`, `tests/check-docs.sh`, the vendored app kit, the shared files (below), `tests/emulator/selftest.py`.
- `--full` (default): `--fast` and `tests/run.sh`, once with busybox 1.28.3 and once with busybox 1.34.1 as `BUSYBOX`. Kindles with firmware 5.11 to 5.15 have busybox 1.28.3, firmware 5.16 to 5.19 has 1.34.1 (read in the emulator). `sh tools/dev/build-busybox.sh 1.28.3 ~/.local/opt/busybox-1.28.3` builds one (static, from busybox.net, checked by SHA-256); `tools/check-all.sh` finds it there, in `/opt` or in `KINDLE_BUSYBOX_DIR`.
- `--emu`: `--full` and `tests/emulator/run.sh` (after `tests/emulator/setup.sh`). Not part of `--strict` in CI: it needs 15 to 30 min and a few GB of RAM; the nightly timer in `tests/emulator/ci/` runs it. `--emu` adds the optional scenarios `ts_headscale` and `ts_shortlink` (`run.sh --with-optional`; skipped without podman), the nightly matrix does not.

Each block of tests that cannot run prints `skip - GROUP: needs TOOL`, and the last line of `tests/run.sh` counts them ("666 passed, 0 failed, 0 skipped"). `--strict` turns every skip into a failure, also a missing busybox or a missing kindle-devkit checkout. Without `ruff` or `actionlint` on `PATH`, `tools/check-all.sh` uses the pinned version through `uvx`, if it is installed.

The icon tests compare the PNG files byte for byte. The committed PNGs were made on Arch Linux: Pillow 13, compressed by zlib-ng-compat 2.3.3, the names drawn with the DejaVu Serif Bold of `ttf-dejavu` 2.37+18+g9b5d1b2f. Another zlib gives the same pixels in other bytes, Pillow 10.2 (Ubuntu 24.04) places text at a fractional position differently, and Debian's DejaVu 2.37 has other outlines for some letters; with them these tests fail. `tools/dev-check.sh` shows it in the lines `pillow`, `zlib-ng-compat` and `dejavu-arch-build`; the container has all three.

**Development container.** `tools/dev/Containerfile` (Ubuntu 24.04) has every tool of `--full` at a fixed version: Ubuntu packages from a dated snapshot, `shellcheck`, `ruff`, `actionlint` and `node` from their release pages, busybox 1.28.3 and 1.34.1 and zlib-ng built from source, each download checked by SHA-256. In it `tools/check-all.sh --strict` runs with nothing skipped:

```sh
podman build -t kindle-dev -f tools/dev/Containerfile tools/dev
podman run --rm --userns=keep-id -v "$PWD:/src/kindle-tailscale:Z" -v "$PWD/../kindle-devkit:/src/kindle-devkit:Z" \
    -w /src/kindle-tailscale kindle-dev sh tools/check-all.sh --strict
```

The second command also mounts the kindle-devkit checkout next to this one, for the shared files. `.github/workflows/check.yml` does the same on every push to `main` and every pull request, with the image cached between runs.

**Shared files.** `tools/dev-check.sh`, `tools/check-all.sh`, `tools/dev-requirements.tsv`, `tools/sync-devtools.sh`, `tools/dev/` and `.github/workflows/check.yml` are the same in kindle-tailscale and kindle-devkit. Change them in kindle-devkit, run `sh tools/sync-devtools.sh --write` there, commit, and copy them here with `sh tools/sync-devtools.sh <kindle-devkit checkout> [commit]`. `sh tools/sync-devtools.sh --check [<kindle-devkit checkout>]` (part of `--fast`) fails if a file was changed in one repository only.

For each test, `tests/run.sh` builds a fake Kindle in a temporary folder. Placeholder programs replace `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `ps`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd`, `setsid`, `insmod`, `rmmod`, `modprobe`, `mknod`, and `pidof`. For the KOReader proxy, the tests build a fake KOReader folder. Its `luajit` calls the `luajit` of the computer, and a small stand-in replaces `frontend/dump.lua`. No test changes the real system.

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
| TUN module and DNS | The order of `tun_ready`: TUN in the kernel (`/proc/misc`, `CONFIG_TUN=y`), a tun module of the system (loaded, or `tun.ko` below `/lib/modules` with `modprobe`), only then a module of the package; `tun_module` `auto`, `custom`, `off` (also `rmmod` of a module of the package that the setting no longer allows); `kmod-fetch` downloads nothing when the system has TUN or with `off`; `ko_is_elf`, `ko_vermagic` and `ko_versions` on the real PW4 `tun.ko` (110 imports, the same list as a Python ELF reader), `kernel_modinfo` and `ko_fits` with copies of it as "system modules" and with changed copies (`tests/ko-variant.py`: one other CRC, another vermagic); the PW4 module loads on a `/proc/version` of 5.18.1.1.1 without a download (reason `compatible`) and not with one other CRC; `kmod_custom_store` refuses a text file, another vermagic and other CRCs and takes a module that fits; index format 2 with `vermagic` and `imports`: `kmod-fetch` takes the 5.18.1 module for 5.18.1.1.1, not with another `module_layout`; a module of this exact build loads with the right SHA-256, the shipped Paperwhite 4 module matches its `sha256` file, `dns_apply` puts `100.100.100.100` first and keeps the Wi-Fi server, `dns_restore` puts the Wi-Fi file back, `mode=auto` is the default; the TUN reasons `ok`, `builtin`, `no_match`, `checksum`, `insmod_failed`, `not_tried`; `kmod-fetch` with a fake `/proc/version` and a `file://` module index made by `tools/kmod/make-index.sh`: a good module is stored and then loaded, a module with a wrong checksum, an asset name with a path, another index format and a missing index store nothing; the default index URL; `kmod_url` values; the index that `tools/kmod/make-index.sh` writes from `package/kmod/`, read by `kmod-fetch` on a fake Kindle with the Paperwhite 4 `/proc/version`; the file `version` in the device report; the build tools: shipped folder names `<uname -r>_<id>`, the lines of `sources.tsv` and `firmware.tsv`, `tools/kmod/make-index.sh` (content, same bytes twice, stops on a wrong checksum or folder name), `tools/kmod/build-tun.sh` refuses reports with other files, links, or a source key of another build, `kimage.py` and `tools/kmod/report-from-firmware.sh` on a small fake firmware package |
| TUN start and the library tile | `launch.sh start` in TUN mode (with `/dev/net/tun` as a link to `/dev/null`) through a pipe ends while the DNS keeper runs, with busybox ash if the computer has it (`BUSYBOX`, `busybox` on `PATH`, or `/usr/lib/initcpio/busybox`); no package script starts a shell function in the background; stop ends the keeper; without netfilter no `iptables` rule and a line in the log |
| taildrop and device name | Taildrop waits with `--wait`, reads the library again only for a folder in `documents/`, refusal with an ACL tag, accepted and refused device names |
| settings | `set_setting` and `json_str` |
| updates | Update, health check, automatic return after a failed version, rollback without download, pause of the automatic update, 2 kept versions, automatic update once a week and with `auto_update=off` |
| KOReader proxy | Refusal while KOReader runs, set and restore of the proxy, other settings stay, backup with time stamp, 5 backups, damaged settings file, OPDS addresses without passwords, KOReader not installed |
| languages | `lang=auto` with and without a matching language file, placeholders, fallback to the key, `write_i18n_js`, `tests/check-i18n.sh` |
| quick actions | `quick-on`, `quick-off`, lists such as `start,status`, refused lists, upgrade with hidden quick actions |
| app server | `appkit/server.sh` with `app/api.sh`: token, `Host`, `Origin`, method, fixed actions, jobs and 409, quick action lists, `probe`, `done`, `catalogs`, `set` with `hostname`, `mode` and `taildrop_note`, `set` of `taildrop_dir` with a hex path, `dirs`, `mkdir` and `rename` (kit 2), `set` of `tun_module`, the status fields of TUN and kernel, `kofiles` and `kouse`, `cancel` of a Taildrop job |
| app launch | `launch.sh app` and `app-watch`: session, port, token, start and end of the server, a newer session stays |
| app page | `app.js` is valid JavaScript; `tests/kit-web.js` (the kit's tests of `appkit.js`: taps, swipes, wheel tick, text fields, dialogs, loading screen, folder picker); `tests/app-web.js` (the Tailscale page on top of the kit in a stand-in page: loading screen, pencil at the device name and the Taildrop folder, Taildrop folder dialog with text field and folder picker, the note for old installs, setup assistant with **Change device name**, quick actions, mode, language, sign out, versions, login card, "no connection" after 10 s; the loading screen of the HTML; the note's **Choose a folder …** opens the folder dialog of **Change** (the bug of the finger test of 0.8.0); New folder and Rename in the picker; Cancel comes back at once (onCancel); the settings with the gear: TUN reason in words, `tun_module`, own `tun.ko` with file list, vermagic and refusal; the note for a missing own module; the device rule text); the vendored kit matches `tools/appkit.sha256`; no own event handlers in `app.js`; step `mode` in the setup assistant; library tile 477 × 729 and app icon 240 × 240, made from `tools/icons/tailscale.svg`; the 7 quick action tiles, made by `tools/icons.sh` from `tools/icons/qa-*.svg` with the app symbol as badge, each its own, the places of the library's marks white; the package archive (no member with `./` or `/` in front, owner 0/0, the same bytes twice); GPL text next to `tun.ko`; legal files in the build; no `kindle:gestures`; no `disabled` |

New in 0.9.0: the TUN order of the system, the module checks by vermagic and CRCs, the own module, index format 2, the group TUN start and the library tile, the settings page, the quick action tiles and the package archive. The suite has 586 tests, 200 of them from `tests/kit-web.js` and `tests/app-web.js`. Some tests need optional tools. Without them, the suite skips these tests:

- without `luajit`: the 15 tests of the KOReader proxy that need KOReader's tools
- without `python3`: the JSON check of the app server
- without `node`: the JavaScript check of `i18n.js`, `tests/kit-web.js`, `tests/app-web.js`, and the JavaScript check of `app.js`
- without `bash` or GNU `tar`: the tests of `tools/kmod/make-index.sh` and of the report check of `tools/kmod/build-tun.sh`; without `python3` also those of `kimage.py`; without `lzop`, `debugfs`, or `mke2fs` those of `tools/kmod/report-from-firmware.sh`
- without Pillow: the size check of the icons; without `rsvg-convert` or DejaVu Serif: the check that the icons are made from the symbol
- without `python3`: the module checks with changed copies (`tests/ko-variant.py`); without GNU `tar`: the checks of the package archive
- without busybox: the pipe test of `launch.sh start` runs with the shell of the computer (bash keeps no copy of the output and would not show the old error)

`tools/check-all.sh` lists these skips; `tools/dev-check.sh` shows beforehand which tools are missing.

The server tests send a complete HTTP request through stdin to `appkit/server.sh`. They need no network.

`tests/check-i18n.sh` checks the language files, see "Languages" below. `tests/check-docs.sh` checks that all scriptlet names, settings, and package files in the documentation exist.

The tests also run on the Kindle:

```sh
scp -r package tests kindle:/tmp/kts/
ssh kindle 'cd /tmp/kts && sh tests/run.sh'
```

On the Kindle, the KOReader tests use `/mnt/us/koreader/luajit` if no other `luajit` exists.

### Emulator tests

`tests/emulator/` runs the package on emulated Kindles with Amazon's firmware and a real jailbreak (eink-emulator, a QEMU fork): KPM install, userspace and TUN mode, the library tiles through the jailbreak's launcher, the app in the firmware's browser, autostart after a reboot, upgrade, uninstall. The emulator and the firmware are not part of this repository; `tests/emulator/setup.sh` fetches them at pinned versions into `~/.cache/kindle-emu`.

```sh
tests/emulator/setup.sh       # once, about 20 min
tests/emulator/run.sh         # about 30 min, exit 0 = all passed
```

Requirements, scenarios, the firmware matrix (`tests/emulator/matrix.py`) and the run times are in `tests/emulator/README.md`.

A real login without a Tailscale account (a throwaway Headscale on 127.0.0.1, reached in the guest by a reverse SSH tunnel) and the tools for the README pictures and animations are in `tools/headscale/README.md`. Never record a real Kindle or a real tailnet.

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

- `kindle-tailscale_<version>.kpkg`: the package, packed with owner 0/0, so that it contains no user name of the build computer. Member names have no `./` in front (`manifest.json`, not `./manifest.json`): KPM 0.2.2, which jb.sh 2.2.1 installs, refuses `./manifest.json`; the build stops if a member starts with `./` or `/`. `DIST=<folder>` builds into another folder. `tools/build.sh` adds `LICENSE`, `NOTICE.md`, and `THIRD_PARTY.md` from the repository to the top folder of the package, and it stops if one of them or `kmod/LICENSE-GPL-2.0` is missing.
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

A Kindle without TUN in the kernel needs a module for its exact kernel build. `tools/kmod/build-tun.sh` builds it from Amazon's GPL source in a container. The workflow `build-tun.yml` runs the same script on GitHub, see "Build on GitHub" below.

**Inputs:**

- the device report `device-report.tar.gz` from the Kindle, see [compatibility.md](compatibility.md), or a report made from Amazon's firmware package, see "Report from a firmware package" below. The script reads `proc_version`, `uname_r`, `config.gz`, and the modules in `modules/`. It refuses a report with other files, links, or more than 10 MB. If the report has `firmware` and `version`, the script reads the build from them, for example `5.18.1_4417610025`, and stops if the source key is for another build.
- the key of Amazon's GPL source archive for the firmware of the device in `tools/kmod/sources.tsv`, for example `5.18.1_4417610025`. The table holds the direct URL on Amazon's server, the MD5, and the size. Instead of a key, the script also takes the URL and the MD5 directly.

**The table `tools/kmod/sources.tsv`:** one line per firmware build, columns separated by a TAB: `key`, `firmware`, `url`, `md5`, `size`, `devices`. The key is the firmware version and the build number. The build number is in `/etc/version.txt` of the Kindle: `025-juno_1801_moonshine_rex-441761` means build `4417610025`. Amazon lists the archives at https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720; the page shows a list from the S3 bucket `fireos-eink-src`. To add a line:

1. Copy the link of the archive from Amazon's list.
2. Run `curl -sI <URL>`. The `ETag` is the MD5 and `Content-Length` is the size.
3. Add the line and run `sh tests/run.sh`. The tests check the format of every line.

**Needs:** `docker` or `podman`, `curl`, `python3`, GNU `nm`, `md5sum`, `sha256sum`. The container is Ubuntu 16.04 with `gcc-arm-linux-gnueabihf` (GCC 5.4.0) and `gcc-4.9-arm-linux-gnueabihf` (GCC 4.9.3), see `tools/kmod/Dockerfile`. Linux 4.1.15 is built with GCC 5.4.0 (the shipped Paperwhite 4 module is rebuilt byte for byte). A kernel source with `include/linux/compiler-gcc4.h` but no `compiler-gcc5.h` (Linux 3.0.35 and 3.10.53 of the Paperwhite 2 and 3, Kindle 7 and 8, Voyage, Oasis 1) does not build with GCC 5; the script takes GCC 4.9 there, the major version of Amazon's own kernels.

> **Caution:** A module that does not fit the kernel can freeze the Kindle. Before a module goes into the package, load it on a device with this kernel build and check that the app shows "Mode: tun". The Paperwhite 4 module had this test, see its `SOURCE.txt`. A module of the module index only (folder `kmod/`) needs at least the emulator test `ts_kmod` on that firmware (see "Module index" below): `insmod`, TUN mode, a real login and traffic over `tailscale0`.

1. Save the device report on the computer, for example as `device-report.tar.gz`.
2. Run the script:
   ```sh
   sh tools/kmod/build-tun.sh device-report.tar.gz 5.18.1_4417610025
   ```
3. Wait until the script prints "written:" and the new folder.
4. Read the 3 lines of `verify-crcs.py` above it. Each line with "different" must show 0.
5. Test the module on a device with this kernel build.
6. Add the result of the test to `SOURCE.txt` in the new folder.
7. Run `sh tests/run.sh`.

**What the script does:**

1. It checks the report and unpacks it into `tools/kmod/work/report/`.
2. It downloads the source archive into `tools/kmod/work/src/`, if it is not there yet, and checks the MD5. A wrong MD5 stops the script.
3. It unpacks the `linux-*.tar.*` from the archive (`linux-4.1.15.tar.gz`, `linux-3.0.35.tar.gz`; the 5.10.x archives name it `linux-rex.tar.gz`).
4. It takes `config.gz` from the report as `.config` and sets `CONFIG_TUN=m` with `scripts/config`.
5. It builds the kernel objects in the container with `make -k`. The kernel image itself does not need to link, because Amazon's archive lacks some files. With docker the container runs with the user ID of the caller. A kernel without `CONFIG_MODVERSIONS` (Linux 3.0.35 and 3.10.53) checks only the vermagic of a module and has no CRCs to collect: there the script runs `make modules_prepare` instead, a few seconds. Before Linux 3.7 `olddefconfig` is missing; the script then runs `oldnoconfig`, which does the same for a complete configuration.
6. `verify-crcs.py symvers` writes a `Module.symvers` from the `__crc_` symbols of the built objects.
7. It builds `tun.c` as an external module in the container folder `/tunext` and strips the debug data with `strip --strip-debug`. The path ends up in `tun.ko`. With `/tunext`, the same report and source give a byte-identical module.
8. `verify-crcs.py check` compares the module with the report. A difference stops the script.
9. It writes the folder `package/kmod/<uname -r>_<id>/` with `tun.ko`, `proc_version`, `sha256`, `config.gz`, `SOURCE.txt`, and with a key also `firmware`. `<id>` is the first 8 hex digits of the SHA-256 of the `/proc/version` text with its newline at the end. For the Paperwhite 4 the folder is `4.1.15-lab126_a45d9def`. The variable `KMOD_OUT` sets another target folder instead of `package/kmod/`, `KMOD_WORK` another work folder.

**What `verify-crcs.py check` checks:**

- The vermagic of `tun.ko` equals the vermagic of a module from the report.
- Each symbol version (CRC) of the build that the modules of the report also use is equal to the value on the device.
- Each import of `tun.ko` that the modules of the report also import has the same CRC as on the device.
- No import of `tun.ko` has the CRC 0.
- `module_layout` is among the imports that it checked against the device.
- If the report has `kcrcs` (reports from a firmware package): every import of `tun.ko` is exported by the kernel with the same CRC. This is the check that `insmod` makes, so it covers all 110 imports, not only those the modules of the report also use.
- A kernel without `CONFIG_MODVERSIONS`: neither its modules nor `tun.ko` have CRCs; only the vermagic is checked.

If one check fails, the script prints "ERROR" and the symbols and ends with exit code 1. It then writes nothing into `package/kmod/`. If the report has no modules, the check fails with "no reference modules in the report". `verify-crcs.py vermagic <module>` prints the vermagic of one module.

The script works in `tools/kmod/work/`. The downloaded source archive stays there for the next run. Do not commit this folder.

### Report from a firmware package

Amazon offers the firmware of each Kindle as an update package `update_kindle_*.bin`. The package holds the kernel and the root file system with all modules, so the report can come from it instead of from a device. `tools/kmod/report-from-firmware.sh` makes it:

```sh
sh tools/kmod/build-kindletool.sh          # once: builds KindleTool into tools/kmod/work/
sh tools/kmod/report-from-firmware.sh update_kindle_all_new_paperwhite_v2_5.18.1.bin report.tar.gz
sh tools/kmod/build-tun.sh report.tar.gz 5.18.1_4417610025
```

**Needs:** `python3`, `lzop`, `debugfs` (e2fsprogs), GNU `tar`, and KindleTool. `tools/kmod/build-kindletool.sh` clones KindleTool (<https://github.com/NiLuJe/KindleTool>, GPL-3.0) at a fixed commit and builds it; it needs `git`, `make`, `gcc`, `pkg-config`, and on Debian or Ubuntu `libarchive-dev nettle-dev zlib1g-dev`. The repository uses KindleTool only as an external program and contains none of its code. The built program contains `user@host` of the build machine: do not commit or publish it.

**What the script does:**

1. KindleTool unpacks the package: the signing envelope `SP01` around the recovery package `FB03`, whose payload holds `boot.img` and `rootfs.img.gz`.
2. `tools/kmod/kimage.py` splits the Android `boot.img` (or takes the U-Boot `uImage` of the older packages), unpacks the compressed kernel (gzip, xz, or LZO with `lzop`), and reads the banner (`proc_version`) and the embedded configuration (`config.gz`, as `/proc/config.gz`). With `CONFIG_MODVERSIONS=y`, `kimage.py kcrcs` also reads the kernel's own export tables (`__ksymtab`, `__kcrctab`, `__ksymtab_strings`) and writes `kcrcs`: one line `NAME 0xCRC` per exported symbol, about 8300 for Linux 4.1.15.
3. `debugfs` reads the root file system without mounting it: the modules of `/lib/modules/<uname -r>/` (without those over 2 MB: the 5.10.x packages ship `bcmdhd.ko` with debug data, 7 MB, and a report may have 10 MB), the first line of `/etc/prettyversion.txt` (`firmware`), and the first line of `/etc/version.txt` (`version`).
4. It writes the report with sorted names and a fixed time, so the same package always gives the same bytes. The last line names the build, for example `build 4417610025`.

The script handles the i.MX packages: an Android `boot.img` (Paperwhite 4, Kindle 10, Oasis 2 and 3) or a `uImage` (Paperwhite 2 and 3, Kindle 7 and 8, Voyage, Oasis 1). Other packages, for example of MediaTek devices from the Kindle 11 on, stop with an error. Peak disk use is about 2.5 times the package. For the Paperwhite 4 with 5.18.1 the report equals the device report: `proc_version`, `config.gz`, and the modules of the device report are byte-identical, and the `tun.ko` built from it is byte-identical to the shipped one.

**The table `tools/kmod/firmware.tsv`:** one line per package, columns separated by a TAB: `key`, `model`, `firmware`, `url`, `sha256`, `size`, `source`. The key is `<model>_<firmware>`, for example `pw4_5.18.1`. `source` is the key of the matching line in `sources.tsv`. `tools/kmod/firmware-of.sh <key>` prints the line. To add a firmware version:

1. Download the package once, into an empty folder. Note `sha256sum` and `stat -c %s` of the file.
2. Run `tools/kmod/report-from-firmware.sh` on it. The last line names the build, for example `build 4769680023`; with the firmware version it gives the source key `5.18.1.1.1_4769680023`.
3. If `sources.tsv` has no line for this key yet, add it first, see above.
4. Add the line to `firmware.tsv` and run `sh tests/run.sh`. The tests check that every line is well-formed and names a line of `sources.tsv`.
5. Compare the report with that of the previous version, see the example below. Only if `proc_version` differs is a new entry needed; a new module only if the kernel's CRCs of the imports of `tun.ko` differ (see "Which kernels share a module" below).

**Example 5.18.1.1.1:** the Paperwhite 4 package 5.18.1.1.1 has the same kernel configuration and the same 61 modules, byte for byte, as 5.18.1. Only the build time in the banner differs: `#1 SMP PREEMPT Thu May 21 05:14:34 UTC 2026` instead of `Fri Mar 14 08:45:24 UTC 2025`. `/proc/version` thus has another SHA-256, and the app finds the 5.18.1 module no longer: 5.18.1.1.1 needs its own folder in `package/kmod/` or its own entry in the module index, after an `insmod` test on a device with 5.18.1.1.1. The workflow built the module for 5.18.1.1.1 from its own source archive: folder `4.1.15-lab126_3e4c7426`, all CRCs equal to the modules of the package, and the `tun.ko` is byte-identical to the 5.18.1 module.

### Build on GitHub

The workflow `.github/workflows/build-tun.yml` builds the module on `ubuntu-latest` without a privileged container. The input `from` chooses the source of the report: `kmod-reports` (a device report) or `firmware` (a package from `firmware.tsv`).

**From a firmware package:** start the workflow with the key of `firmware.tsv`; the source key comes from the table:

```sh
gh workflow run build-tun.yml --ref <branch> -f from=firmware -f firmware=pw4_5.18.1
```

The workflow builds KindleTool with `tools/kmod/build-kindletool.sh` (in the Actions cache after the first run), downloads the package, checks size and SHA-256, makes the report with `tools/kmod/report-from-firmware.sh`, and deletes the package. Then it builds as with a device report. The summary lists the SHA-256 of the package and of the report, and the `version` line.

**From a device report:** a user sends the device report as an attachment to an issue. The workflow cannot read this attachment: GitHub serves attachments of a private repository only to a logged-in browser, not to the `GITHUB_TOKEN` of a workflow. That is why a maintainer puts the report into the branch `kmod-reports`:

1. Download the report from the issue and look into it: `tar -tzvf device-report.tar.gz`. It may only hold `proc_version`, `uname_r`, `uname_m`, `config.gz`, `firmware`, `version`, `tun_state`, and `modules/*.ko`.
2. Name it after the module folder, `<uname -r>_<id>.tar.gz`, for example `4.1.15-lab126_a45d9def.tar.gz`. `<id>`: `tar -xzOf device-report.tar.gz ./proc_version | sha256sum | cut -c1-8`.
3. Commit it to the branch `kmod-reports` in the folder `reports/` and push the branch. The first time, create the branch without history: `git switch --orphan kmod-reports`.
4. Look up the key of the firmware in `tools/kmod/sources.tsv`. If it is missing, add the line first, see above.
5. Start the workflow: in GitHub under "Actions", "build-tun", "Run workflow", or with
   ```sh
   gh workflow run build-tun.yml --ref <branch> -f from=kmod-reports -f report=reports/4.1.15-lab126_a45d9def.tar.gz -f source=5.18.1_4417610025
   ```

The workflow checks the inputs, takes the report from `kmod-reports` (or makes it from the firmware package), downloads the source archive and checks size and MD5, runs `tools/kmod/build-tun.sh`, and runs `verify-crcs.py check` again. The source archive stays in the Actions cache under its MD5. If the repository already has a module for this kernel, the workflow compares both: the vermagic must be equal, and the summary says whether the bytes are equal. The artifact `tun-<folder>` holds `tun.ko`, `sha256`, `proc_version`, `config.gz`, `firmware`, `SOURCE.txt`, and `verify-crcs.txt`. It stays 30 days.

A maintainer tests the module and takes it over with a pull request: into `package/kmod/<folder>/` (in the package) after an `insmod` test on a real device, or into `kmod/<folder>/` (module index only) after at least the emulator test `ts_kmod`. The workflow compares its module with the one in `package/kmod/` or `kmod/`: "byte-identical" is the check that the committed module is the one Amazon's source gives.

**All firmware keys at once** (each run builds one module; the source archives stay in the Actions cache):

```sh
for k in $(grep -v '^#' tools/kmod/firmware.tsv | cut -f1); do
    gh workflow run build-tun.yml --ref <branch> -f from=firmware -f firmware="$k"
done
gh run list --workflow build-tun.yml --branch <branch>
gh run download <run-id> -D <folder>     # the artifact tun-<folder>
```

**Cost:** For a public repository the Actions minutes are free; for a private one they count against the free minutes. The first Paperwhite 4 build on GitHub took 14 minutes, 12 of them for the kernel objects. The source archive takes 394 MB in the cache. A build from a firmware package takes about as long: KindleTool 9 seconds, download and report about 20 seconds.

### Module index

Each release has a file `kmod-index.json` and one asset `tun-<folder>.ko` per module. The app uses it on a Kindle that has no TUN of its own and no module in the package that fits. `tools/kmod/make-index.sh` writes both:

```sh
bash tools/kmod/make-index.sh -o dist/kmod package/kmod kmod   # the release
bash tools/kmod/make-index.sh -o dist/kmod path/to/modules     # from unpacked artifacts
```

`package/kmod/` holds the modules in the package, `kmod/` those of the module index only. The script takes every subfolder with `tun.ko`, `proc_version`, and `sha256`, and every subfolder with `proc_version` and a file `module`: the name of a module folder in one of the folders given. Such a folder is another kernel build that takes the same `tun.ko`; it gets its own entry (so the app finds it by the exact `/proc/version`) with the asset of that module. It stops if `sha256` does not match `tun.ko`, if the folder name is not `<uname -r>_<id>`, or if two folders are for the same `/proc/version`. Without `-o` it prints the index. With `-u <URL>` every entry also gets `url`. The output has no time stamp, and the entries are sorted by `proc_version_sha256`, so the same modules always give the same file. For `vermagic` and `imports` it runs `tools/kmod/verify-crcs.py` (`python3`).

Format, version 2 (since 0.9.0):

```json
{
  "format": 2,
  "modules": [
    {
      "proc_version_sha256": "a45d9defef358fe9501a6b0060345e0d48f8901f888efab8467c429dad3f119a",
      "uname_r": "4.1.15-lab126",
      "firmware": "5.18.1",
      "vermagic": "4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8",
      "imports": "module_layout:d6000be0,register_netdevice:1736da79,...",
      "asset": "tun-4.1.15-lab126_a45d9def.ko",
      "sha256": "00bd15d1b314ad428d0f8bc68f637ccafea817190d9de8878c3fb67a5da5b75a",
      "size": 36044
    }
  ]
}
```

| Field | Meaning |
| --- | --- |
| `format` | Version of the format. 0.9.0 reads 1 and 2 and stops at another value; 0.8.0 reads only 1. |
| `proc_version_sha256` | SHA-256 of the bytes of `/proc/version`, with the newline at the end, 64 hex digits. The key for the exact search. |
| `uname_r` | Kernel release, as `uname -r`. Only for display. |
| `firmware` | Firmware version, from `sources.tsv`. May be empty. Only for display. |
| `vermagic` | Format 2: the vermagic of `tun.ko` (`verify-crcs.py vermagic`), without the space at the end. |
| `imports` | Format 2: the symbols `tun.ko` imports with the CRCs of the kernel it was built for, from its section `__versions`, in that order: `name:crc` with 8 lowercase hex digits, separated by commas (`verify-crcs.py imports`). Empty for a file that is no ELF file. |
| `asset` | File name of the module. The file is in the same release as `kmod-index.json`. |
| `url` | Only with `-u`: full URL of the module. Without it, the app takes `asset` relative to the URL of the index. |
| `sha256` | SHA-256 of the module, 64 hex digits. |
| `size` | Size of the module in bytes. |

What the app does with it, only after the user taps a button:

1. If the system has TUN itself, or `tun_module=off`: stop, nothing is downloaded.
2. Copy `/proc/version` to a file and compute `sha256_of` of it. Reading `/proc/version` gives exactly the bytes from which `proc_version_sha256` comes.
3. Download `kmod-index.json` with `fetch` and search the entry with this `proc_version_sha256`. Without one, and with format 2: the first entry whose `vermagic` is the one of the system's modules and whose `imports` fit the CRCs of the system's modules (`module_layout` among them), see "Which module fits" in [architecture.md](architecture.md). No entry: no module for this kernel.
4. Download the module, check the size and `sha256_of`. On a difference, delete the file and stop; nothing is loaded. A module found by `vermagic` and `imports` must also pass `ko_fits` itself.
5. Put the module into `/var/local/kindle-tailscale/kmod/`, and only then run `insmod`.

The JSON has one key and one value per line, so the app can read it with `sed` or `awk`. The order of the keys in an entry is fixed as in the example above.

### Which kernels share a module

Amazon builds the kernel again for every firmware, so every firmware has its own `/proc/version`. A module still fits several of them:

- **Linux 4.1.15** (`CONFIG_MODVERSIONS=y`): `insmod` compares the CRC of every symbol the module imports with the kernel's own table. Two kernels with the same vermagic and the same CRCs for all imports of `tun.ko` take the same module. Check it with the report of the other firmware: `python3 -I tools/kmod/verify-crcs.py check kmod/<folder>/tun.ko <unpacked report> /nonexistent` must end without "ERROR" and say "different: 0, not exported: 0". The Paperwhite 4 builds 5.13.7 to 5.17.1.0.3, for example, all take the module of 5.17.1.0.3.
- **Linux 3.0.35 and 3.10.53** (no modversions): only the vermagic is checked, which says nothing about the layout of the kernel's structures. Each build gets a module from its own source; a folder with `module` only if its own source gives the same `tun.ko` byte for byte (Paperwhite 3 5.16.2.1.1 and Paperwhite 2 5.12.2.2).

For a shared kernel build, write `kmod/<uname -r>_<id>/` with `proc_version` (the banner from the report), `firmware`, `module` (the name of the module folder) and a `SOURCE.txt` that names the check.

### Test in the emulator: ts_kmod

`tests/emulator/run.sh -m <row> ts_install ts_kmod` (optional scenario, needs podman) tests a module of the index on Amazon's firmware: it copies the index and its modules into the guest (`kmod_url=file:///...`), opens the app, checks `tun_reason` `no_match`, taps **Look for a module** (`/api/kmod-fetch`), and checks that the module is stored for this `/proc/version`, that `insmod` worked (`tun_reason` `ok`) and that tailscaled runs in TUN mode. Then it logs in at a throwaway Headscale (`tools/headscale/headscale.sh`) and sends `tailscale ping`, ICMP and HTTP over `tailscale0` to a second node in the guest, relayed by the DERP server of Headscale through the SSH tunnel. On Linux 3.0 it allows the old kernel first.

The index comes from `KTS_KMOD_SOURCE`: by default `dist/kmod` of the checkout (`make-index.sh -o dist/kmod package/kmod kmod`), without one the release of the package version (what the app reads); for another published release, its download folder, for example `KTS_KMOD_SOURCE=https://github.com/rorar/kindle-tailscale/releases/download/v0.11.0`. The host downloads the index and the modules (the guest has no Internet). The scenario sets `kmod` and `oldkmod` of `run.sh` contain it, for rows of `firmware.tsv` that test the download every night.

## Release

1. Increase the version in `package/manifest.json`.
2. Add to `CHANGELOG.md`. If the user must restart the Kindle or the app after this update, put the marker into the section of the version (HTML comments; see "Actions after an update" below).
3. Check, test, build.
4. Search the files in `dist/` and the unpacked package for personal data: email addresses, home paths, real IP addresses, tailnet names.
5. Write the module index: `bash tools/kmod/make-index.sh -o dist/kmod package/kmod kmod`.
6. Check the release files: `cd dist/repo && sha256sum -c SHA256SUMS`. `tools/build.sh` writes there what KPM and the app's update check read: `manifest.v2.json`, `kindle-tailscale_<version>.kpkg`, `changes-<version>.txt` (the section of the version in `CHANGELOG.md` as plain text, "What is new" in the app) and `SHA256SUMS`.
7. Commit, tag `v<version>`, create the GitHub release for the tag and upload as single assets: every file of `dist/repo/` (not as a ZIP: the app reads `releases/latest/download/manifest.v2.json`, and KPM finds the `.kpkg` next to it because the URL in the manifest is relative), `dist/kts-install.sh`, and all files in `dist/kmod/` (`kmod-index.json` and `tun-*.ko`). Mark it as the latest release.
8. Check: `curl -fsSL https://github.com/rorar/kindle-tailscale/releases/latest/download/manifest.v2.json` shows the new version; on a Kindle with the version before, **Check now** in **App updates** offers it.

For a test without a release, copy `dist/repo/` to the Kindle and set `update_url=file:///mnt/us/FOLDER/manifest.v2.json`; a `file://` source needs no Wi-Fi. The emulator scenario `ts_selfupdate` does this (see `tests/emulator/README.md`).

### Actions after an update

A release can tell the app what the user must do after the update (app kit 3.1 of kindle-devkit, details in its `docs/appkit.md`, "Actions after an update"). In the section of the version in `CHANGELOG.md`:

```markdown
## [0.12.0] - 2027-01-10

<!-- update-action: restart-device -->
<!-- update-reason: The new tun.ko is loaded only at the start. -->
<!-- update-reason-de: Das neue tun.ko wird erst beim Start geladen. -->
```

- `update-action`: `restart-device` (restart the Kindle), `restart-app` (close and open the app again) or `none` (the same as no marker). Anything else stops `tools/build.sh`.
- `update-reason` (English) and `update-reason-de` (German): one short line each, optional; a reason without an action stops the build. Only released sections (`## [X.Y.Z]`) count.

`tools/build.sh` writes a header in front of `changes-VERSION.txt` (`Action: restart-device 0.12.0`, `Reason: …`, `Reason-de: …`, an empty line), one `Action:` line per released version with an action, the newest first; without a marker there is none. The app takes the strongest action of the versions it skips. Before the install it shows a black notice ("After this update, restart the Kindle.") and asks; after it the banner at the top says **Restart the Kindle to finish the update to X.** with **Restart**, and the library tile has a warning sign until the Kindle restarted (another boot id) or, for `restart-app`, the app was opened again. Use it only when the update does not work fully without it: Tailscale itself is restarted by `install.sh` when needed.
