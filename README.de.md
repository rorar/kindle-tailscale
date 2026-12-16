# kindle-tailscale

[English](README.md)

> **Inoffizielle App.** kindle-tailscale stammt nicht von Tailscale Inc. oder Amazon und wird von ihnen weder empfohlen noch unterstützt. „Tailscale“ ist eine Marke von Tailscale Inc., „Kindle“ und „Amazon“ sind Marken von Amazon.com, Inc. oder verbundenen Unternehmen. Siehe [NOTICE.md](NOTICE.md) und [THIRD_PARTY.md](THIRD_PARTY.md).

kindle-tailscale verbindet einen Kindle mit Jailbreak mit deinem [Tailscale](https://tailscale.com)-Netz. Danach erreicht KOReader deine Bücher-Server über eine feste, verschlüsselte Verbindung, zu Hause und unterwegs. Das Paket installierst du mit KPM, dem Paketmanager moderner Kindle-Jailbreaks. Du bedienst es über die App „Tailscale“ in der Bibliothek.

Die Tailscale-Programme lädt das Paket von pkgs.tailscale.com und prüft sie. Es enthält sie nicht.

<sub>Bildschirmfotos aus dem Emulator (Paperwhite 4, Firmware 5.18.1, ohne Netz, nicht angemeldet). Der Gerätename ist der voreingestellte, kindle. Animation und Bibliothek auf Englisch.</sub>

## Vorschau

<img src="docs/images/app/start.gif" width="300" alt="Animation (Englisch): die App öffnet mit dem Ladebildschirm, zeigt den Zustand, dann öffnet Ändern die Ordnerauswahl für Taildrop">
<img src="docs/images/connect/connect.de.gif" width="300" alt="Animation: Verbinden, die App zeigt einen QR-Code, den Anmeldelink in Vierergruppen und den Knopf Kurzlink für dieses WLAN; Kurzlink erstellen? mit Link erstellen; der Kurzlink http://10.0.2.15:8765/tslogin; der Link wurde im Browser geöffnet; Ist das dein Tailscale-Konto? demo, Ja, verbinden; Verbunden mit Adresse 100.64.0.3; Trennen, Trenne, Aus">
<img src="docs/images/onboarding/assistant.de.gif" width="300" alt="Animation: der Einrichtungs-Assistent von Schritt 1 bis 9: Sprache, Kindle prüfen, Tailscale-Programme, Anmelden mit QR-Code, Verbunden, Netzwerkmodus, KOReader, Bücher-Server testen, Quick Actions, Autostart; am Ende ist die App verbunden">
<img src="docs/images/app/scroll.de.gif" width="300" alt="Animation: die Seite der App von oben bis unten: Zustand, Trennen, Taildrop, Zielordner, Tailscale-Programme, App-Updates, Proxy in KOReader, Autostart, Quick Actions, Gerätename, Netzwerkmodus, Tailscale-SSH, Vom Tailnet abmelden, Sprache, Einrichtungs-Assistent, Über">

<sub>Verbinden mit dem Kurzlink und die ganze Seite, aufgenommen im Emulator mit einem lokalen Test-Steuerserver (Headscale) statt eines Tailscale-Kontos: Anmeldelink, Konto demo und Adresse stammen von diesem Server; ein Browser am PC hat den Kurzlink über das emulierte WLAN geöffnet.</sub>

<details>
<summary>Bildschirmfotos</summary>

<img src="docs/images/app/main.de.png" width="260" alt="Die App Tailscale: Zustand Aus, Gerätename kindle, Verbinden, Taildrop, Zielordner, Tailscale-Programme, App-Updates, Autostart, Quick Actions">
<img src="docs/images/library/tiles.png" width="390" alt="Kacheln von Tailscale und Kindle Devkit in der Bibliothek; die runde Marke unten rechts zeigt ein App-Update (Pfeil: verfügbar, Haken: aktualisiert)">
<img src="docs/images/settings/advanced.de.png" width="260" alt="Einstellungen, Erweitert: TUN-Modul Automatisch, tun.ko nicht verwenden, Eigenes tun.ko verwenden">
<img src="docs/images/settings/taildrop-folder.de.png" width="260" alt="Ordner für Taildrop: Ordnerauswahl mit Eine Ebene nach oben, Neuer Ordner, Umbenennen, Diesen Ordner wählen">

</details>

## 1. Onboarding

kindle-tailscale verbindet einen Kindle mit Jailbreak mit deinem [Tailscale](https://tailscale.com)-Netz. Danach erreicht KOReader deine Bücher-Server über eine feste, verschlüsselte Verbindung, zu Hause und unterwegs.

### Einrichtungs-Assistent

Der Einrichtungs-Assistent hat 9 Schritte, von der Sprache bis zum Autostart:

1. Sprache
2. Diesen Kindle prüfen (Kernel neu genug, Tailscale-Programme vorhanden, KOReader nicht installiert — optional)
3. Tailscale-Programme
4. Anmelden (QR-Code und Anmeldelink)
5. Verbunden
6. Netzwerkmodus
7. KOReader
8. Bücher-Server testen
9. Quick Actions und Autostart

Am Ende ist die App verbunden.

<details>
<summary>Bildschirmfotos des Einrichtungs-Assistenten</summary>

<img src="docs/images/onboarding/check.de.png" width="200" alt="Einrichtungs-Assistent, Schritt 2 von 9, Diesen Kindle prüfen: Kernel neu genug, Tailscale-Programme vorhanden, KOReader nicht installiert (optional, gestricheltes Kästchen)">
<img src="docs/images/onboarding/login.de.png" width="200" alt="Einrichtungs-Assistent, Schritt 4 von 9, Anmelden: Anmeldung nötig, Gerätename kindle, QR-Code und Anmeldelink">
<img src="docs/images/onboarding/connected.de.png" width="200" alt="Einrichtungs-Assistent, Schritt 4 von 9, Anmelden: Verbunden, Gerätename kindle, die Anmeldung läuft nicht ab">

</details>

### Anmeldung

Scanne den QR-Code mit dem Handy. Keine Kamera? Den Anmeldelink abtippen, groß und in Vierergruppen angezeigt, oder einen **Kurzlink** für dieses WLAN anfordern (`http://<Kindle>:8765/tslogin`, einmal, 5 Minuten; danach zeigt der Kindle das Konto und verbindet sich erst, wenn du es bestätigst). Oder per Auth-Key-Datei. Ein eigener Steuerserver (Headscale) geht auch.

### Gerätename

Gib dem Kindle einen eigenen Namen in deinem Tailnet, zum Beispiel kindle-anna, in der App und im Einrichtungs-Assistenten.

### Erste Verbindung

Danach sollte Tailscale den Kindle auf deiner [Machines](https://login.tailscale.com/admin/machines)-Seite in der Tailscale Admin Console hinzufügen. Du siehst nun die von Tailscale zugewiesene IP-Adresse des Kindle und kannst per `ssh root@<kindle-ip>` zugreifen!

**Empfohlen:** Suche in der [Tailscale Admin Console](https://login.tailscale.com/admin/machines) deinen Kindle, klicke auf das Drei-Punkte-Menü und wähle **Disable key expiry**. Nach diesem einmaligen Schritt verbindet sich der Kindle bei jedem Neustart automatisch mit deinem Tailnet, ohne dass die `auth.key`-Datei erneut benötigt wird. Der Auth-Key ist nur für die erste Registrierung nötig.

**Hinweis:** Der Bildschirm des Kindle muss eingeschaltet sein, sonst schläft das WLAN ein. Du kannst den Kindle auch nicht per SSH erreichen, wenn er per Kabel mit einem PC verbunden ist.

## 2. App Connect & Settings

### Verbinden und trennen

Die App „Tailscale“ ist ein einziger Eintrag in der Bibliothek, mit dem Zustand auf einen Blick (Status-Symbol) und einem Knopf zum Verbinden und Trennen. Klicke auf **Check Tailscale status**, um zu sehen, ob der Client `Running` oder `Stopped` ist. Bei `Stopped` klicke auf **Start Tailscale** und prüfe erneut.

Hinweis: Dies prüft nur über das `tailscale`-Binary. Es gibt keine Ausgabe, wenn `tailscaled` gestoppt ist.

### Quick Actions

Bis zu 7 einzelne Einträge in der Bibliothek, einzeln wählbar in der App.

### Einstellungen

- **TUN für jedes Programm**, auch auf dem Paperwhite 4 (mitgeliefertes Kernel-Modul). Die App nutzt zuerst das eigene TUN des Kindle und lädt dann nichts herunter; unter **Einstellungen > Erweitert** lädt sie dein eigenes `tun.ko` oder gar kein Modul. Jedes Programm auf dem Kindle erreicht das Tailnet und seine Namen, ohne Proxy-Einstellung. Den **Netzwerkmodus** (Automatisch, TUN, Nur Proxy) wählst du in der App.
- **Proxy für KOReader** auf `127.0.0.1:1055`, SOCKS5 und HTTP. Die App trägt ihn in KOReader ein, mit Sicherung und Rückgängig.
- **Autostart** auf Wunsch, mit Bestätigung und Notschalter.
- **Sprachen:** Deutsch und Englisch, automatisch wie der Kindle. Eine neue Sprache ist eine Datei und ein Flaggenbild.
- **Kein dauerhafter Dienst** mit root-Rechten: Der App-Server läuft nur, solange die App offen ist. Keine Änderung am Systembereich ohne deine Zustimmung.
- Geräteschlüssel **außerhalb des USB-Speichers**.

### Taildrop-Zielordner

Wähle den Ordner, in den Taildrop-Dateien empfangen werden, in der App (Standard `/mnt/us/taildrop`). Du kannst ihn jederzeit in den Einstellungen ändern.

### Geräte

**Regel:** Unterstützt ist jeder Kindle mit Jailbreak und KPM (Plattform `kindlepw2` oder `kindlehf`) und Linux 3.2 oder neuer (Tailscale ist in Go geschrieben, und Go nennt 3.2 als Minimum). Auf so einem Kindle geht der Proxy-Modus immer: KOReader und andere Programme mit Proxy-Einstellung erreichen das Tailnet. Der TUN-Modus (jedes Programm) hängt vom Kernel ab. Linux 3.0 ist experimentell (Gruppe 5). Ein älterer Kernel wird mit Grund abgelehnt.

Wie jeder Eintrag geprüft wurde:

- **Gerät**: auf einem echten Kindle getestet. Nur der Paperwhite 4 mit Firmware 5.18.1.
- **Emulator**: in einem Emulator mit Amazons Original-Firmware und Jailbreak getestet (Installation, Proxy-Modus, TUN-Modus, App-Server), nicht auf einem echten Gerät dieses Modells.
- **Firmware**: aus Amazons Update-Paket gelesen (Kernel-Version und -Konfiguration), nicht ausgeführt.

Fünf Gruppen und der abgelehnte Rest:

**1. TUN im Kernel eingebaut** (MediaTek, ab 2021): kein Modul, TUN geht sofort.

| Modell | Linux | Geprüft |
| --- | --- | --- |
| Kindle Paperwhite 5 (11. Gen., 2021), Firmware 5.19.2 | 4.9.77 | Emulator |
| Kindle 11. Gen. (2022), 5.19.2.0.1 | 4.9.77 | Emulator |
| Kindle Scribe (2022), 5.20.3 | 4.9.77 | Emulator |
| Kindle 11. Gen. (2024), 5.20.3 | 4.9.77 | Emulator |
| Kindle Paperwhite 6 (12. Gen., 2024), 5.20.3 | 5.15.41 | Emulator |
| Kindle Colorsoft (2024), 5.20.3 | 5.15.41 | Emulator |
| Kindle Scribe (2024), 5.20.3 | 4.9.77 | Emulator |

**2. TUN mit einem Modul** (i.MX, Linux 4.1.15, kein TUN im Kernel): Das Paket lädt ein `tun.ko`, das für den Kernel gebaut ist, nur in den Arbeitsspeicher. Das Modul des Paperwhite 4 ist im Paket; für die anderen Builds bietet die App **Modul suchen** an: Sie lädt die Modul-Liste des Releases, prüft Größe und SHA-256 und verbindet neu im TUN-Modus. Jedes Modul ist aus Amazons Firmware und GPL-Quelle gebaut und passt zu den Symbol-CRCs des Kernels selbst.

| Modell | Linux | Geprüft |
| --- | --- | --- |
| Kindle Paperwhite 4 (10. Gen., 2018), Firmware 5.18.1 | 4.1.15 | **Gerät**: Modul im Paket, TUN-Modus getestet |
| Kindle Paperwhite 4, 5.18.1.1.1; Kindle 10. Gen. (2019), 5.18.1.1.1 | 4.1.15 | Emulator: dasselbe Modul passt nach vermagic und CRCs und lädt ohne Download |
| Kindle Paperwhite 4, 5.13.7 bis 5.17.1.0.3; Kindle 10. Gen. 5.11.1 | 4.1.15 | Emulator: Modul geladen, TUN-Modus mit echter Anmeldung |
| Kindle Paperwhite 4, 5.10.2, 5.10.3 | 4.1.15 | Firmware: das Modul des Kindle 10. Gen. 5.11.1 passt nach CRCs (der Emulator startet diese Versionen nicht) |
| Kindle Oasis 2 (2017), 5.16.2.1.1 | 4.1.15 | Emulator: Modul geladen, TUN-Modus mit echter Anmeldung |
| Kindle Oasis 3 (2019), 5.12.1.1, 5.18.2.1.1 | 4.1.15 | Emulator: Modul geladen, TUN-Modus mit echter Anmeldung |

**3. Experimentell: TUN auf dem Kindle 8 und auf Linux 3.0** (Download in der App, wie Gruppe 2)

| Modell | Linux | Geprüft |
| --- | --- | --- |
| Kindle 8. Gen. (2016), 5.16.2.1.1 | 3.10.53 | Emulator: Modul geladen, TUN-Modus mit echter Anmeldung. Der Kernel hat kein Netfilter, das Paket setzt darum keine Firewall-Regeln. Nicht auf einem Gerät getestet |
| Kindle Paperwhite 2, Kindle 7. Gen. (5.12.2.2), Paperwhite 3 (5.16.2.1.1), Voyage (5.13.6), Oasis 1 (5.16.2.1.1) | 3.0.35 | Emulator: Modul geladen, TUN-Modus mit echter Anmeldung, nachdem der alte Kernel erlaubt ist (Gruppe 5). Nicht auf einem Gerät getestet |

**4. Vielleicht, oder später**

| Modell | Warum | Geprüft |
| --- | --- | --- |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | Linux 5.15 mit eingebautem TUN, aber noch kein Jailbreak | Firmware |
| Kindle Scribe 3, Scribe Colorsoft (2025) | 64-Bit-Kernel 6.6 ohne TUN; noch kein Jailbreak | Firmware |
| Andere Firmware-Versionen der Modelle aus Gruppe 2 und 3 | Ein 4.1.15-Build mit denselben Symbol-CRCs nimmt ein Modul der Liste auch ohne eigenen Eintrag; andere Builds brauchen einen Geräte-Bericht | – |

**5. Experimentell: Linux 3.0** (unter dem Minimum von Go): Das Paket installiert sich mit einer Warnung („Experimentell: Dieser Kindle hat Linux 3.0. Tailscale ist offiziell erst ab 3.2 freigegeben. Es kann laufen, ist aber nicht geprüft.“), und Tailscale startet erst, wenn du es einmal erlaubst: in der App (zwei Schritte) oder mit `launch.sh allow-old-kernel`. Proxy-Modus, und TUN-Modus mit dem geladenen Modul (Gruppe 3).

| Modell | Linux | Geprüft |
| --- | --- | --- |
| Kindle Paperwhite 2, 3, Kindle 7. Gen., Voyage, Oasis 1 | 3.0.35 | Emulator: mit echter Anmeldung getestet (PW3, Firmware 5.16.2.1.1): Verbindung, Bücher-Server über den Proxy, 12 Minuten stabil inkl. WLAN-Unterbrechung. Nicht getestet: echtes Gerät, Standby, mehrstündiger Betrieb |

**6. Nicht unterstützt**

| Modell | Warum | Geprüft |
| --- | --- | --- |
| Kindle Touch, Paperwhite 1 | Linux 2.6.31, kein KPM | Firmware |
| Kindle 4, Kindle Keyboard, Kindle 1 | kein KPM; Kernel nicht bekannt | – |
| Kindle 2, Kindle DX | kein WLAN, Linux 2.6.22 | Firmware |

Alle Einzelheiten, die Belege und wie du deinen eigenen Kindle prüfst: [docs/de/devices.md](docs/de/devices.md) und [docs/de/compatibility.md](docs/de/compatibility.md).

## 3. Taildrop

[Taildrop](https://tailscale.com/docs/features/taildrop?tab=linux) lässt dich Dateien von deinem Handy an den Kindle schicken.

- Die App wartet bis zu 5 Minuten auf eingehende Dateien, und du kannst das Warten abbrechen.
- Du wählst den Zielordner in der App (Standard `/mnt/us/taildrop`).
- Nicht möglich auf einem Kindle mit ACL-Tag.

**So empfängst du Dateien:**

1. Konfiguriere den Ordner für eingehende Taildrop-Dateien in den App-Einstellungen. Standardmäßig `/mnt/us/taildrop`.
2. Sende Dateien von deinem Quellgerät an deinen Kindle.
3. Klicke auf **Receive Taildrop Files**, um die Dateien zu empfangen.

HINWEIS: Wenn du eine Datei erneut sendest, verweigert Taildrop das Überschreiben. Das führt zu einem Exit-Code ungleich 0. Prüfe bitte immer deine Bibliothek (oder den konfigurierten Ordner), bevor du in die Logs unter `/mnt/us/extensions/tailscale/bin/taildrop_receive_files_log.txt` schaust.

## 4. Sneak Preview v1.0.0

Das nächste Hauptrelease v1.0.0 ist in Vorbereitung. Geplante Highlights:

- **Exit-Node:** leite den Datenverkehr deines Kindle über einen gewählten Tailnet-Knoten um
- **Geräte & Ping:** Tailnet-Geräte anzeigen und sie aus der App anpingen
- **Einstellungen:** erweitertes Einstellungs-Panel
- **Split-Tunneling:** wähle, welche Apps oder Ziele über Tailscale laufen

v1.0.0 wird vorbereitet (noch kein Release). Eine Vollständigkeitsprüfung folgt.

## Welches Dokument passt zu dir?

| Du bist … | Lies … |
| --- | --- |
| neu und willst einfach loslegen | [Schnellstart](docs/de/quickstart.md) |
| Nutzer und willst alle Funktionen kennen | [Benutzerhandbuch](docs/de/user-guide.md) |
| auf ein Problem gestoßen | [Fehlerbehebung](docs/de/troubleshooting.md) |
| Verwalter deines Tailnets | [Für Tailnet-Verwalter](docs/de/tailnet-admins.md) |
| vorsichtig mit Daten und Rechten | [Sicherheit](docs/de/security.md) |
| Besitzer eines anderen Kindle-Modells | [Geräte](docs/de/devices.md) und [Kompatibilität](docs/de/compatibility.md) |
| Nutzer einer anderen Tailscale-Lösung | [Umstieg](docs/de/migration.md) |
| Entwickler oder Mitwirkender | [Architektur](docs/de/architecture.md) und [Entwicklung](docs/de/development.md) |

## Lizenz

MIT, siehe [LICENSE](LICENSE). Teile der Startlogik stammen aus [tailscale_kual](https://github.com/mitanshu7/tailscale_kual) (MIT). Der QR-Code-Generator `package/app/waf/qrcode.js` stammt von Kazuhiko Arase (MIT). Das mitgelieferte Kernel-Modul `tun.ko` steht unter der GPL-2.0; wo sein Quellcode liegt, steht in [THIRD_PARTY.md](THIRD_PARTY.md). Alle Teile von Dritten: [THIRD_PARTY.md](THIRD_PARTY.md). Marken und Hinweise: [NOTICE.md](NOTICE.md). Die App zeigt eine Kurzfassung unter **Über**.
