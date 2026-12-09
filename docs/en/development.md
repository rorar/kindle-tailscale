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
| optional: `node` | Test that `i18n.js` is valid JavaScript |
| optional: a Kindle with SSH | Test on real hardware |

## Style rules

- Only POSIX sh. The scripts run in busybox ash. No Bash extensions such as `[[ ]]`, `local`, arrays, or `$'…'`.
- All output for the screen goes through `msg KEY ARG …`. Each key needs a line in `package/i18n/en.txt` and in each other language file.
- All absolute paths start with `$KT_ROOT`. The tests set this variable to a test folder.
- The scripts never read `settings.txt` with `.`, only through `setting` and `get`.
- `install.sh` and `uninstall.sh` always end with 0.
- The app page in `package/app/waf/` uses only ES5. The Kindle shows it with WebKit 534. Its texts are in the language files, with the prefix `app.`. `app.js` reads them with `t("key")`.
- The app reacts on `mousedown` and never disables a button. `config.xml` has no `kindle:gestures` block. See [architecture.md](architecture.md).
- The app server `app/server.sh` accepts only actions from its fixed list. A new action needs an entry there and a test.

## Check and test

```sh
shellcheck -s sh -x package/*.sh package/app/server.sh package/scriptlets/*.sh tools/build.sh
sh tests/run.sh
sh tests/check-i18n.sh
sh tests/check-docs.sh
```

For each test, `tests/run.sh` builds a fake Kindle in a temporary folder. Placeholder programs replace `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `ps`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd`, and `setsid`. For the KOReader proxy, the tests build a fake KOReader folder. Its `luajit` calls the `luajit` of the computer, and a small stand-in replaces `frontend/dump.lua`. No test changes the real system.

The tests are sorted in groups:

| Group | Checks |
| --- | --- |
| lib | Reading settings, checks, kernel check |
| install | Installation, app entry, registration of the app page, download and checksum |
| start | Start, stop, status, login link, auth key, mode selection |
| autostart | Autostart job and emergency stop |
| uninstall | Uninstallation, upgrade, restart of Tailscale after the upgrade |
| taildrop and device name | Taildrop waits with `--wait`, refusal with an ACL tag, accepted and refused device names |
| settings | `set_setting` and `json_str` |
| updates | Update, health check, automatic return after a failed version, rollback without download, pause of the automatic update, 2 kept versions, automatic update once a week and with `auto_update=off` |
| KOReader proxy | Refusal while KOReader runs, set and restore of the proxy, other settings stay, backup with time stamp, 5 backups, damaged settings file, OPDS addresses without passwords, KOReader not installed |
| languages | `lang=auto` with and without a matching language file, placeholders, fallback to the key, `write_i18n_js`, `tests/check-i18n.sh` |
| quick actions | `quick-on`, `quick-off`, lists such as `start,status`, refused lists, upgrade with hidden quick actions |
| app server | `app/server.sh`: token, `Host`, `Origin`, method, fixed actions, jobs and 409, quick action lists, `probe`, `done`, `catalogs`, `set` with `hostname`, `cancel` of a Taildrop job |
| app launch | `launch.sh app` and `app-watch`: session, port, token, start and end of the server, a newer session stays |

The group taildrop and device name is new in 0.4.0. The suite has 190 tests. Some tests need optional tools. Without them, the suite skips these tests:

- without `luajit`: the 15 tests of the KOReader proxy that need KOReader's tools
- without `python3`: the JSON check of the app server
- without `node`: the JavaScript check of `i18n.js`

The server tests send a complete HTTP request through stdin to `app/server.sh`. They need no network.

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
6. Add the flag image as `package/app/waf/flags/<flag>.svg`.
7. Run `sh tests/check-i18n.sh`.
8. Correct each line that starts with `FAIL`. Repeat step 7 until the script prints "check-i18n: 0 problem(s)".

After the next installation, the language dialog of the app shows the new language. With `lang=auto`, the package uses it on each Kindle whose system language matches the code.

**What `tests/check-i18n.sh` checks:**

- Each language file has `_name` and `_flag`, and the flag image exists.
- Each key of `en.txt` exists in each other language file, with the same placeholders.
- No other language file has a key that is not in `en.txt`.
- Each key in `msg KEY` in the scripts and in `t("KEY")` in `app.js` exists in `en.txt`.

A missing translation is an error in the check. On the Kindle, a missing text falls back to English.

**Add a text:** Add the key to `en.txt` and to each other language file. Then run `sh tests/check-i18n.sh`.

## Build

```sh
sh tools/build.sh
```

The result is in `dist/`:

- `kindle-tailscale_<version>.kpkg`: the package, packed with owner 0/0, so that it contains no user name of the build computer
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

## Release

1. Increase the version in `package/manifest.json`.
2. Add to `CHANGELOG.md`.
3. Check, test, build.
4. Search the files in `dist/` and the unpacked package for personal data: email addresses, home paths, real IP addresses, tailnet names.
5. Commit, tag `v<version>`, release with `dist/kindle-tailscale_<version>.kpkg`, `dist/kts-install.sh`, and the folder `dist/repo` as ZIP.
