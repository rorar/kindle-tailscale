# kindle-tailscale

[English](README.en.md)

kindle-tailscale verbindet einen Kindle mit Jailbreak mit deinem [Tailscale](https://tailscale.com)-Netz. Danach erreicht KOReader deine Bücher-Server über eine feste, verschlüsselte Verbindung, zu Hause und unterwegs. Das Paket installierst du mit KPM, dem Paketmanager moderner Kindle-Jailbreaks. Du bedienst es über die App „Tailscale“ in der Bibliothek.

Dieses Projekt stammt nicht von Tailscale Inc. und nicht von Amazon. Die Tailscale-Programme lädt das Paket von pkgs.tailscale.com und prüft sie.

## Funktionen

- **App „Tailscale“:** ein einziger Eintrag in der Bibliothek, der Zustand auf einen Blick und ein Knopf zum Verbinden und Trennen
- **Anmeldung per QR-Code:** mit dem Handy scannen, oder per Auth-Key-Datei
- **Quick Actions** auf Wunsch: 7 einzelne Einträge in der Bibliothek, mit einem Schalter in der App
- **Proxy für KOReader** auf `127.0.0.1:1055`, SOCKS5 und HTTP
- **Taildrop:** Dateien vom Handy an den Kindle schicken
- **Update** der Tailscale-Programme, mit Prüfsumme, auch offline
- **Autostart** auf Wunsch, mit Bestätigung und Notschalter
- **Kein dauerhafter Dienst** mit root-Rechten: Der App-Server läuft nur, solange die App offen ist. Keine Änderung am Systembereich ohne deine Zustimmung
- Geräteschlüssel **außerhalb des USB-Speichers**

## Kompatibilität in Kürze

Getestet auf dem Kindle Paperwhite 4. Erwartet auf allen Kindles der Plattform `kindlehf` mit Linux 3.2 oder neuer. Ältere Geräte mit Linux 3.0 laufen wahrscheinlich nicht. Details: [docs/de/compatibility.md](docs/de/compatibility.md).

## Welches Dokument passt zu dir?

| Du bist … | Lies … |
| --- | --- |
| neu und willst einfach loslegen | [Schnellstart](docs/de/quickstart.md) |
| Nutzer und willst alle Funktionen kennen | [Benutzerhandbuch](docs/de/user-guide.md) |
| auf ein Problem gestoßen | [Fehlerbehebung](docs/de/troubleshooting.md) |
| Verwalter deines Tailnets | [Für Tailnet-Verwalter](docs/de/tailnet-admins.md) |
| vorsichtig mit Daten und Rechten | [Sicherheit](docs/de/security.md) |
| Besitzer eines anderen Kindle-Modells | [Kompatibilität](docs/de/compatibility.md) |
| Nutzer einer anderen Tailscale-Lösung | [Umstieg](docs/de/migration.md) |
| Entwickler oder Mitwirkender | [Architektur](docs/de/architecture.md) und [Entwicklung](docs/de/development.md) |

## Lizenz

MIT, siehe [LICENSE](LICENSE). Teile der Startlogik stammen aus [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT). Der QR-Code-Generator `package/app/waf/qrcode.js` stammt von Kazuhiko Arase (MIT).
