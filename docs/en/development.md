# Development

**For whom:** Developers and contributors.
**What you can do after this:** You test changes, build the package, install it on a Kindle, and publish a release.

## Tools

| Tool | Purpose |
| --- | --- |
| POSIX `sh` | Run tests |
| `shellcheck` (0.10 or newer) | Check scripts |
| `python3` | Create the repository manifest |
| GNU `tar`, `gzip` | Pack the package |
| optional: a Kindle with SSH | Test on real hardware |

## Style rules

- Only POSIX sh. The scripts run in busybox ash. No Bash extensions such as `[[ ]]`, `local`, arrays, or `$'…'`.
- All output for the screen goes through `say "english" "german"`.
- All absolute paths start with `$KT_ROOT`. The tests set this variable to a test folder.
- The scripts never read `settings.txt` with `.`, only through `setting` and `get`.
- `install.sh` and `uninstall.sh` always end with 0.
- The app page in `package/app/waf/` uses only ES5. The Kindle shows it with WebKit 534. Its texts are in `app.js` in the tables `en` and `de`.
- The app server `app/server.sh` accepts only actions from its fixed list. A new action needs an entry there and a test.

## Check and test

```sh
shellcheck -s sh -x package/*.sh package/app/server.sh package/scriptlets/*.sh tools/build.sh
sh tests/run.sh
```

For each test, `tests/run.sh` builds a fake Kindle in a temporary folder. Placeholder programs replace `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd`, and `setsid`. No test changes the real system.

The tests are sorted in groups:

| Group | Checks |
| --- | --- |
| lib | Reading settings, checks, kernel check |
| install | Installation, app entry, registration of the app page, download and checksum |
| start | Start, stop, status, login link, auth key, mode selection |
| autostart | Autostart job and emergency stop |
| uninstall | Uninstallation, upgrade, restart of Tailscale after the upgrade |
| settings | `set_setting` and `json_str` |
| quick actions | `quick-on`, `quick-off`, and upgrade with hidden quick actions |
| app server | `app/server.sh`: token, `Host`, `Origin`, method, fixed actions, jobs and 409 |
| app launch | `launch.sh app` and `app-watch`: session, port, token, start and end of the server |

The groups settings, quick actions, app server, and app launch are new in 0.2.2. The suite has 111 tests. One test checks the JSON of the app server with `python3`. Without `python3`, the suite skips this test. The server tests send a complete HTTP request through stdin to `app/server.sh`. They need no network.

`tests/check-docs.sh` checks that all scriptlet names, settings, and package files in the documentation exist.

The tests also run on the Kindle:

```sh
scp -r package tests kindle:/tmp/kts/
ssh kindle 'cd /tmp/kts && sh tests/run.sh'
```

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
