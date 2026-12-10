# kindle-tailscale

[English](README.en.md)

> **Inoffizielle App.** kindle-tailscale stammt nicht von Tailscale Inc. oder Amazon und wird von ihnen weder empfohlen noch unterstützt. „Tailscale“ ist eine Marke von Tailscale Inc., „Kindle“ und „Amazon“ sind Marken von Amazon.com, Inc. oder verbundenen Unternehmen. Siehe [NOTICE.md](NOTICE.md) und [THIRD_PARTY.md](THIRD_PARTY.md).

kindle-tailscale verbindet einen Kindle mit Jailbreak mit deinem [Tailscale](https://tailscale.com)-Netz. Danach erreicht KOReader deine Bücher-Server über eine feste, verschlüsselte Verbindung, zu Hause und unterwegs. Das Paket installierst du mit KPM, dem Paketmanager moderner Kindle-Jailbreaks. Du bedienst es über die App „Tailscale“ in der Bibliothek.

Die Tailscale-Programme lädt das Paket von pkgs.tailscale.com und prüft sie. Es enthält sie nicht.

## Funktionen

- **App „Tailscale“:** ein einziger Eintrag in der Bibliothek, der Zustand auf einen Blick mit Status-Symbol und ein Knopf zum Verbinden und Trennen
- **Einrichtungs-Assistent:** 9 Schritte von der Sprache bis zum Autostart, mit Anmeldung, Netzwerkmodus, KOReader-Proxy und einem Test deines Bücher-Servers über Tailscale
- **Anmeldung per QR-Code:** mit dem Handy scannen, oder per Auth-Key-Datei
- **Gerätename:** gib dem Kindle einen eigenen Namen in deinem Tailnet, zum Beispiel kindle-anna, in der App und im Einrichtungs-Assistenten
- **Quick Actions** auf Wunsch: bis zu 7 einzelne Einträge in der Bibliothek, einzeln wählbar in der App
- **TUN für jedes Programm**, auch auf dem Paperwhite 4 (mitgeliefertes Kernel-Modul). Jedes Programm auf dem Kindle erreicht das Tailnet und seine Namen, ohne Proxy-Einstellung. Den **Netzwerkmodus** (Automatisch, TUN, Nur Proxy) wählst du in der App.
- **Proxy für KOReader** auf `127.0.0.1:1055`, SOCKS5 und HTTP. Die App trägt ihn in KOReader ein, mit Sicherung und Rückgängig.
- **Taildrop:** Dateien vom Handy an den Kindle schicken. Die App wartet bis zu 5 Minuten, und du kannst das Warten abbrechen. Den Zielordner wählst du in der App (Standard `/mnt/us/taildrop`). Nicht möglich auf einem Kindle mit ACL-Tag.
- **Update** der Tailscale-Programme, mit Prüfsumme, auch offline
- **Automatisches Update** einmal pro Woche, mit Prüfung: Läuft die neue Version nicht, kommt die alte zurück. Rückkehr zu einer von 2 gespeicherten Versionen oder Download einer älteren.
- **Sprachen:** Deutsch und Englisch, automatisch wie der Kindle. Eine neue Sprache ist eine Datei und ein Flaggenbild.
- **Autostart** auf Wunsch, mit Bestätigung und Notschalter
- **Kein dauerhafter Dienst** mit root-Rechten: Der App-Server läuft nur, solange die App offen ist. Keine Änderung am Systembereich ohne deine Zustimmung
- Geräteschlüssel **außerhalb des USB-Speichers**

## Kompatibilität in Kürze

Getestet auf dem Kindle Paperwhite 4. Erwartet auf allen Kindles der Plattform `kindlehf` mit Linux 3.2 oder neuer. Ältere Geräte mit Linux 3.0 laufen wahrscheinlich nicht. TUN für jedes Programm ist auf dem Paperwhite 4 mit Firmware 5.18.1 getestet. Details: [docs/de/compatibility.md](docs/de/compatibility.md).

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

MIT, siehe [LICENSE](LICENSE). Teile der Startlogik stammen aus [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT). Der QR-Code-Generator `package/app/waf/qrcode.js` stammt von Kazuhiko Arase (MIT). Das mitgelieferte Kernel-Modul `tun.ko` steht unter der GPL-2.0; wo sein Quellcode liegt, steht in [THIRD_PARTY.md](THIRD_PARTY.md). Alle Teile von Dritten: [THIRD_PARTY.md](THIRD_PARTY.md). Marken und Hinweise: [NOTICE.md](NOTICE.md). Die App zeigt eine Kurzfassung unter **Über**.
