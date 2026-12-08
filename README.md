# kindle-tailscale

[English](README.en.md)

kindle-tailscale verbindet einen Kindle mit Jailbreak mit deinem [Tailscale](https://tailscale.com)-Netz. Danach erreicht KOReader deine Bücher-Server über eine feste, verschlüsselte Verbindung, zu Hause und unterwegs. Das Paket installierst du mit KPM, dem Paketmanager moderner Kindle-Jailbreaks. Du bedienst es über Einträge in der Bibliothek.

Dieses Projekt stammt nicht von Tailscale Inc. und nicht von Amazon. Die Tailscale-Programme lädt das Paket von pkgs.tailscale.com und prüft sie.

## Funktionen

- **Start, Stop, Status** als Einträge in der Bibliothek
- **Anmeldung** per Link am Bildschirm oder per Auth-Key-Datei
- **Proxy für KOReader** auf `127.0.0.1:1055`, SOCKS5 und HTTP
- **Taildrop:** Dateien vom Handy an den Kindle schicken
- **Update** der Tailscale-Programme, mit Prüfsumme, auch offline
- **Autostart** auf Wunsch, mit Notschalter
- **Kein Hintergrund-Dienst** mit root-Rechten, keine Änderung am Systembereich ohne deine Zustimmung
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

MIT, siehe [LICENSE](LICENSE). Teile der Startlogik stammen aus [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT).
