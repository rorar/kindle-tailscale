# kindle-tailscale

[Deutsch](README.md)

kindle-tailscale connects a jailbroken Kindle to your [Tailscale](https://tailscale.com) network. KOReader can then reach your book servers over a fixed, encrypted connection, at home and on the road. You install the package with KPM, the package manager of modern Kindle jailbreaks. You operate it through the app "Tailscale" in the library.

This project is not made by Tailscale Inc. or by Amazon. The package downloads the Tailscale programs from pkgs.tailscale.com and checks them.

## Features

- **App "Tailscale":** one single entry in the library, the state at a glance, and one button to connect and disconnect
- **Login with a QR code:** scan it with your phone, or use an auth key file
- **Quick actions** if you want them: 7 single entries in the library, with a switch in the app
- **Proxy for KOReader** on `127.0.0.1:1055`, SOCKS5 and HTTP
- **Taildrop:** send files from your phone to the Kindle
- **Update** of the Tailscale programs, with checksum, also offline
- **Autostart** if you want it, with confirmation and a kill switch
- **No continuous service** with root rights: the app server runs only while the app is open. No change to the root file system without your consent
- Node key **outside USB storage**

## Compatibility in short

Tested on the Kindle Paperwhite 4. Expected to work on all Kindles of the `kindlehf` platform with Linux 3.2 or newer. Older devices with Linux 3.0 probably do not work. Details: [docs/en/compatibility.md](docs/en/compatibility.md).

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

MIT, see [LICENSE](LICENSE). Parts of the start logic come from [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT). The QR code generator `package/app/waf/qrcode.js` is by Kazuhiko Arase (MIT).
