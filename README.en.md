# kindle-tailscale

[Deutsch](README.md)

> **Unofficial app.** kindle-tailscale is not made, endorsed, or supported by Tailscale Inc. or by Amazon. "Tailscale" is a trademark of Tailscale Inc. "Kindle" and "Amazon" are trademarks of Amazon.com, Inc. or its affiliates. See [NOTICE.md](NOTICE.md) and [THIRD_PARTY.md](THIRD_PARTY.md).

kindle-tailscale connects a jailbroken Kindle to your [Tailscale](https://tailscale.com) network. KOReader can then reach your book servers over a fixed, encrypted connection, at home and on the road. You install the package with KPM, the package manager of modern Kindle jailbreaks. You operate it through the app "Tailscale" in the library.

The package downloads the Tailscale programs from pkgs.tailscale.com and checks them. It does not contain them.

## Features

- **App "Tailscale":** one single entry in the library, the state at a glance with a status icon, and one button to connect and disconnect
- **Setup assistant:** 9 steps from the language to the autostart, with login, network mode, KOReader proxy, and a test of your book server through Tailscale
- **Login with a QR code:** scan it with your phone, or use an auth key file
- **Device name:** give the Kindle its own name in your tailnet, for example kindle-anna, in the app and in the setup assistant
- **Quick actions** if you want them: up to 7 single entries in the library, each one selectable in the app
- **TUN for every program**, also on the Paperwhite 4 (bundled kernel module). Every program on the Kindle reaches the tailnet and its names, without a proxy setting. You choose the **network mode** (Automatic, TUN, Proxy only) in the app.
- **Proxy for KOReader** on `127.0.0.1:1055`, SOCKS5 and HTTP. The app enters it in KOReader, with backup and undo.
- **Taildrop:** send files from your phone to the Kindle. The app waits up to 5 minutes, and you can cancel the wait. You choose the target folder in the app (default `/mnt/us/taildrop`). Not possible on a Kindle with an ACL tag.
- **Update** of the Tailscale programs, with checksum, also offline
- **Automatic update** once a week, with a check: if the new version does not work, the old one comes back. Go back to one of 2 kept versions, or download an older one.
- **Languages:** German and English, automatically like the Kindle. A new language is one file and a flag image.
- **Autostart** if you want it, with confirmation and a kill switch
- **No continuous service** with root rights: the app server runs only while the app is open. No change to the root file system without your consent
- Node key **outside USB storage**

## Compatibility in short

Tested on the Kindle Paperwhite 4. Expected to work on all Kindles of the `kindlehf` platform with Linux 3.2 or newer. Older devices with Linux 3.0 probably do not work. TUN for every program is tested on the Paperwhite 4 with firmware 5.18.1. Details: [docs/en/compatibility.md](docs/en/compatibility.md).

## Which document fits you?

| You are … | Read … |
| --- | --- |
| new and want to start | [Quick start](docs/en/quickstart.md) |
| a user who wants to know all features | [User guide](docs/en/user-guide.md) |
| stuck with a problem | [Troubleshooting](docs/en/troubleshooting.md) |
| the admin of your tailnet | [For tailnet admins](docs/en/tailnet-admins.md) |
| careful about data and rights | [Security](docs/en/security.md) |
| the owner of another Kindle model | [Compatibility](docs/en/compatibility.md) |
| a user of another Tailscale solution | [Migration](docs/en/migration.md) |
| a developer or contributor | [Architecture](docs/en/architecture.md) and [Development](docs/en/development.md) |

## License

MIT, see [LICENSE](LICENSE). Parts of the start logic come from [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT). The QR code generator `package/app/waf/qrcode.js` is by Kazuhiko Arase (MIT). The bundled kernel module `tun.ko` is under the GPL-2.0; [THIRD_PARTY.md](THIRD_PARTY.md) says where its source is. All third-party parts: [THIRD_PARTY.md](THIRD_PARTY.md). Trademarks and notices: [NOTICE.md](NOTICE.md). The app shows a short version under **Info**.
