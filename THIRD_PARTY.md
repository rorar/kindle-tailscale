# Third-party components

kindle-tailscale itself is published under the MIT license, see [LICENSE](LICENSE). This file lists every part of third parties that the package contains, downloads, or uses. For the trademarks, see [NOTICE.md](NOTICE.md).

| Component | Author / copyright | License | In the package? |
| --- | --- | --- | --- |
| Tailscale programs `tailscale`, `tailscaled` | Tailscale Inc & contributors | BSD-3-Clause | No. Downloaded at runtime. |
| `tun.ko` (Linux kernel module) | Maxim Krasnyansky and the Linux kernel authors | GPL-2.0 | Yes, binary in `package/kmod/` |
| qrcode-generator (`qrcode.js`) | Kazuhiko Arase | MIT | Yes, `package/app/waf/qrcode.js` |
| tailscale_kual (parts of `launch.sh`) | Mitanshu Sukhwani | MIT | Yes, changed, in `package/launch.sh` |
| App kit of kindle-devkit (`package/appkit/`), `tools/make-icon.py`, `tests/kit-web.js` | rorar | MIT | Yes, unchanged, in `package/appkit/` |
| BusyBox, KPM, KOReader | see below | see below | No. Interfaces on the Kindle only. |
| KindleTool | NiLuJe and contributors | GPL-3.0 | No. Build-time tool of the maintainers only. |
| Flag and icon images | rorar | MIT (own work) | Yes |
| DejaVu Serif font (used by `tools/make-icon.py`) | Bitstream, Inc.; DejaVu changes public domain | Bitstream Vera license | No. Read from the build machine; only the drawn name "Tailscale" is in the library tile, as a picture. |
| Pillow, librsvg (used by `tools/make-icon.py`) | see below | see below | No. Tools on the build machine. |

## Tailscale programs

- **What:** the official programs `tailscale` and `tailscaled` for ARM.
- **Author:** Tailscale Inc & contributors.
- **License:** BSD-3-Clause.
- **Source:** <https://github.com/tailscale/tailscale>
- **How the package uses them:** The package does not contain and does not redistribute the programs. At the installation or on **Versions** in the app, it downloads the archive from <https://pkgs.tailscale.com/stable/> to the Kindle and checks its SHA-256. The pinned version and its checksum are in `package/tailscale.version`. The archive from Tailscale contains its own license files.
- **WireGuard:** Tailscale uses the WireGuard® protocol. WireGuard is a registered trademark of Jason A. Donenfeld.

## tun.ko

- **What:** the TUN/TAP driver of the Linux kernel (`drivers/net/tun.c`), built as a loadable module for one Kindle kernel build: Kindle Paperwhite 4, firmware 5.18.1, Linux 4.1.15-lab126.
- **Author:** Copyright (C) 1999-2002 Maxim Krasnyansky, and the authors of the Linux kernel.
- **License:** GPL-2.0. `tun.c` itself permits version 2 or any later version; the module is built against the kernel headers and is distributed under the GPL-2.0. The full license text is in the package: `package/kmod/LICENSE-GPL-2.0`.
- **In the package:** `package/kmod/4.1.15-lab126_a45d9def/tun.ko`, with `SOURCE.txt`, `proc_version`, and `sha256` next to it. The package distributes this binary.

### Corresponding source

The module is built without changes to the source code, from Amazon's GPL source release for this firmware:

- **Archive:** `Kindle_src_5.18.1_4417610025.tar.gz`, file `gplrelease/linux-4.1.15.tar.gz` in it. MD5 of the archive: `cb8b18f2e43472792610a248905ad726`.
- **Download page:** Amazon "Kindle Source Code", <https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720>
- **Configuration:** the configuration of the device (`/proc/config.gz` of a Kindle Paperwhite 4 with firmware 5.18.1), with `CONFIG_TUN=m` as the only change. It ships next to the module as `package/kmod/4.1.15-lab126_a45d9def/config.gz`.
- **Build scripts:** `tools/kmod/build-tun.sh`, `tools/kmod/Dockerfile`, and `tools/kmod/verify-crcs.py` in this repository. Compiler: `arm-linux-gnueabihf-gcc` 5.4.0 (Ubuntu 16.04), then `strip --strip-debug`.

**Rebuild:**

1. Make a device report on a Kindle Paperwhite 4 with firmware 5.18.1: `kpm launch kindle-tailscale report`. Copy `kindle-tailscale/device-report.tar.gz` from the USB storage.
2. The direct download address of `Kindle_src_5.18.1_4417610025.tar.gz` on Amazon's server is in `tools/kmod/sources.tsv` (key `5.18.1_4417610025`), together with the MD5 `cb8b18f2e43472792610a248905ad726`.
3. Run `sh tools/kmod/build-tun.sh device-report.tar.gz 5.18.1_4417610025`. The script needs Docker or Podman. It writes `package/kmod/4.1.15-lab126_a45d9def/` with a `tun.ko` that is byte-identical to the shipped one.

For more details, see [docs/en/development.md](docs/en/development.md).

### Written offer

For at least three years after the last distribution of a package version that contains `tun.ko`, the maintainer of kindle-tailscale (rorar) gives any third party, on request, a complete machine-readable copy of the corresponding source code of `tun.ko`, including the kernel configuration and the build scripts. The charge is no more than the cost of physically performing the distribution. Ask through an issue at <https://github.com/rorar/kindle-tailscale/issues>.

## qrcode-generator

- **What:** QR code generator for JavaScript. The app draws the login QR code with it.
- **Author:** Copyright (c) 2009 Kazuhiko Arase.
- **License:** MIT. The license note is at the top of the file.
- **Source:** <https://github.com/kazuhikoarase/qrcode-generator>
- **In the package:** `package/app/waf/qrcode.js`, unchanged.

## tailscale_kual

- **What:** a KUAL extension that runs Tailscale on a Kindle.
- **Author:** Copyright (c) 2026 Mitanshu Sukhwani.
- **License:** MIT. The full text is in [LICENSE](LICENSE), below the license of kindle-tailscale.
- **Source:** <https://github.com/mitanshu7/tailscale_kual>
- **In the package:** parts of `package/launch.sh` (start of tailscaled in proxy mode, login with an auth key), changed.

## App kit of kindle-devkit

- **What:** the shared part of a Kindle app: touch handling, loading screen, dialogs, folder picker and styles of the page (`web/appkit.js`, `web/appkit.css`), the app server and its request checks (`server.sh`), the session, settings, texts, registry entry, autostart and quick actions (`appkit.sh`), its texts (`i18n/`), and the flag, status and action icons (`web/flags/`, `web/icons/`). It grew out of the app of kindle-tailscale.
- **Author:** Copyright (c) 2026 rorar, the same author as kindle-tailscale.
- **License:** MIT.
- **Source:** <https://github.com/rorar/kindle-devkit>, folder `package/appkit/`. The commit is in `tools/appkit.sha256`.
- **In the package:** `package/appkit/`, unchanged. In the repository also `tools/make-icon.py` (icon generator) and `tests/kit-web.js` (tests), unchanged; `tools/sync-appkit.sh` copies them.

## Fonts and tools of the icon generator (not in the package)

`tools/make-icon.py` runs on the build machine. It sets the name "Tailscale" on the library tile in a font of that machine. The font file is not part of the repository or the package; the tile in `package/scriptlets/kts-app.sh` contains only the drawn letters of the name, as a picture.

| Component | What the tool uses | Author | License | Source |
| --- | --- | --- | --- | --- |
| DejaVu Serif Bold (`DejaVuSerif-Bold.ttf`, default) | the letters of the app name on the tile | Bitstream, Inc. (Bitstream Vera); DejaVu changes are in the public domain | Bitstream Vera Fonts license (permissive; allows use, change and redistribution; the font may not be sold by itself) | <https://dejavu-fonts.github.io/> |
| Liberation Serif Bold (fallback) | the same, if DejaVu Serif is missing | Google Corporation, Red Hat, Inc. | SIL Open Font License 1.1 | <https://github.com/liberationfonts/liberation-fonts> |
| Pillow | draws and saves the PNG files | Jeffrey A. Clark and contributors; PIL by Secret Labs AB and Fredrik Lundh | MIT-CMU (HPND) | <https://python-pillow.org/> |
| librsvg (`rsvg-convert`) | draws the SVG symbol at the final size | GNOME project | LGPL-2.1-or-later | <https://gitlab.gnome.org/GNOME/librsvg> |

## KindleTool (build-time tool, not in the package)

- **What:** a program that unpacks Amazon's Kindle update packages. `tools/kmod/report-from-firmware.sh` runs it to read the kernel and the modules of a firmware version, for building `tun.ko`.
- **Author:** NiLuJe and contributors.
- **License:** GPL-3.0.
- **Source:** <https://github.com/NiLuJe/KindleTool>
- **How the repository uses it:** only as an external program. `tools/kmod/build-kindletool.sh` clones a fixed commit from GitHub and builds it in `tools/kmod/work/`, locally or in the workflow `build-tun.yml`. The repository and the package contain no code and no program of KindleTool.

## Interfaces on the Kindle (not in the package)

The package calls these programs on the Kindle. It does not contain them and does not distribute them.

| Program | What the package uses | License | Source |
| --- | --- | --- | --- |
| BusyBox | `sh`, `tcpsvd`, `sed`, `awk`, and other tools of the Kindle firmware | GPL-2.0 | <https://busybox.net/> |
| KPM (Kindle Package Manager) | installs, upgrades, and removes the package, runs `launch.sh` | GPL-3.0 | <https://github.com/KindleModding/KPM> |
| KOReader | the app enters the proxy in its settings, with KOReader's own `luajit` and `frontend/dump.lua` | AGPL-3.0 | <https://github.com/koreader/koreader> |

## Own work

The app symbol `tools/icons/tailscale.svg` (three connected nodes in a frame; it is not the Tailscale logo, see [NOTICE.md](NOTICE.md)), the app icon drawn from it (`package/app/waf/icons/app.png`) and the library tile (in `package/scriptlets/kts-app.sh`) are own work of rorar, under the MIT license of the package. The flag images, status icons and the pencil icon in `package/appkit/web/` are own work of rorar from kindle-devkit, also MIT.
