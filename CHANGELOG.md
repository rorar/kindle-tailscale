# Changelog

All notable changes to this project are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow
[Semantic Versioning](https://semver.org/).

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
