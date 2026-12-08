# Benutzerhandbuch

**Für wen:** Du hast kindle-tailscale installiert und willst wissen, was jeder Eintrag tut und was du einstellen kannst.
**Was du danach kannst:** Du bedienst alle Funktionen, änderst Einstellungen und schaltest den Autostart sicher ein und aus.

## Die Einträge in der Bibliothek

Jeder Eintrag ist ein „Scriptlet“, also ein kleines Programm, das der Kindle wie ein Buch anzeigt. Ein Tippen führt es aus. Die Meldungen erscheinen am oberen Bildschirmrand.

| Eintrag | Was er tut | Typische Meldung |
| --- | --- | --- |
| **Tailscale Start** | Startet Tailscale und verbindet den Kindle mit dem Tailnet. Ohne Anmeldung zeigt er einen Anmelde-Link. | „Tailscale: Running“ |
| **Tailscale Stop** | Beendet Tailscale. Die Anmeldung bleibt gespeichert. | „Tailscale gestoppt.“ |
| **Tailscale Status** | Zeigt Zustand, Tailscale-Adresse, Modus, Proxy, Version und Autostart. | „Tailscale: Running / Adresse: 100.64.0.1“ |
| **Tailscale Taildrop** | Holt Dateien ab, die du mit Taildrop an den Kindle geschickt hast. | „Dateien empfangen.“ |
| **Tailscale Update** | Lädt die neueste Tailscale-Version und prüft sie. | „Installiert: 1.x.y“ |
| **Tailscale Autostart on** | Schaltet den Start beim Einschalten des Kindle ein. Siehe unten. | „Autostart ist an.“ |
| **Tailscale Autostart off** | Schaltet den Autostart wieder aus. | „Autostart ist aus.“ |

## Einstellungen

Die Einstellungen stehen in der Datei `kindle-tailscale/settings.txt` im USB-Speicher. Bearbeite sie am Computer mit einem Texteditor. Jede Zeile hat die Form `name=wert`. Zeilen mit `#` am Anfang sind Kommentare. Änderungen wirken beim nächsten **Tailscale Start**.

| Name | Bedeutung | Standard | Erlaubte Werte |
| --- | --- | --- | --- |
| `hostname` | Name des Kindle im Tailnet | `kindle` | Buchstaben, Ziffern, `-` |
| `mode` | Netzwerkmodus. `userspace` läuft auf jedem Kindle. `tun` braucht TUN im Kernel und fällt sonst auf `userspace` zurück. | `userspace` | `userspace`, `tun` |
| `proxy` | Adresse des lokalen Proxys. SOCKS5 und HTTP teilen sich den Port. | `127.0.0.1:1055` | `127.0.0.1:<port>` |
| `ssh` | Tailscale-SSH: Geräte im Tailnet dürfen eine root-Shell auf dem Kindle öffnen, wenn deine Tailnet-Regeln das erlauben. | `off` | `on`, `off` |
| `taildrop_dir` | Ordner für Taildrop-Dateien | `/mnt/us/documents` | Pfad unter `/mnt/us` |
| `no_logs` | `on`: tailscaled schickt keine Logs an Tailscale. Der Tailscale-Support kann dann nicht helfen. | `off` | `on`, `off` |
| `lang` | Sprache der Meldungen | `en` | `en`, `de` |
| `extra_up_args` | Weitere Schalter für `tailscale up`, zum Beispiel `--accept-routes` | leer | Buchstaben, Ziffern, `= . _ , : / -` und Leerzeichen |

Ein ungültiger Wert wird nicht benutzt. **Tailscale Start** meldet ihn und nimmt den Standard.

## KOReader und andere Programme

Im Modus `userspace` erreichen Programme das Tailnet nur über den Proxy. Stelle in KOReader unter **Einstellungen → Netzwerk → HTTP-Proxy** die Adresse `http://127.0.0.1:1055` ein.

Über den Proxy funktionieren Adressen mit `http://`. Ob `https://` durch den Proxy geht, hängt von der KOReader-Version ab.

## Taildrop

Mit Taildrop schickst du Dateien von anderen Geräten im Tailnet an den Kindle.

1. Schicke die Datei am Handy oder Computer per Taildrop an den Kindle.
2. Tippe am Kindle auf **Tailscale Taildrop**.
3. Die Datei liegt danach im Ordner aus `taildrop_dir`. Die Bibliothek aktualisiert sich nach kurzer Zeit.

Gibt es schon eine Datei mit demselben Namen, bekommt die neue Datei einen geänderten Namen.

## Tailscale aktualisieren

**Mit WLAN:** Tippe auf **Tailscale Update**. Das Paket fragt pkgs.tailscale.com nach der neuesten Version, lädt sie und prüft die SHA-256-Prüfsumme. Erst nach bestandener Prüfung ersetzt es die alten Programme. Die alten bleiben als `.bak`-Dateien. Lief Tailscale vorher, startet es danach neu.

**Ohne WLAN:**

1. Lade am Computer die Datei `tailscale_<version>_arm.tgz` von pkgs.tailscale.com. Die Version muss in `tailscale.version` im Paket stehen.
2. Kopiere die Datei in den Ordner `kindle-tailscale` im USB-Speicher.
3. Tippe auf **Tailscale Update**. Das Paket prüft die Datei gegen die gespeicherte Prüfsumme.

Das Update braucht etwa 170 MB freien Speicher.

## Autostart

Standardmäßig startet Tailscale nur, wenn du **Tailscale Start** antippst.

> **Achtung:** Der Autostart schreibt eine Datei in den Systembereich des Kindle: `/etc/upstart/kindle-tailscale.conf`. KindleModding rät Paketen davon ab, weil ein Fehler dort den Start des Kindle stören kann. Das Paket hält die Datei deshalb minimal und baut einen Notschalter ein. Schalte den Autostart nur ein, wenn du die Rettungswege unten kennst.

**Einschalten:** Tippe auf **Tailscale Autostart on**. Nach dem nächsten Neustart startet Tailscale von selbst und verbindet sich, sobald WLAN da ist.

**Ausschalten:** Tippe auf **Tailscale Autostart off**. Die Datei im Systembereich wird gelöscht.

**Notschalter:** Lege im USB-Speicher im Ordner `kindle-tailscale` eine leere Datei namens `NO_AUTOSTART` an. Dann startet Tailscale beim Booten nicht, auch wenn der Autostart an ist. Weitere Rettungswege stehen in [troubleshooting.md](troubleshooting.md).

**Akku:** Mit Autostart läuft tailscaled dauerhaft im Hintergrund. Wenn der Bildschirm aus ist, schaltet der Kindle das WLAN ab. tailscaled verbindet sich danach von selbst neu. Der Mehrverbrauch ist klein, aber messbar.

## Nach einem Firmware-Update oder Werksreset

- **Firmware-Update:** Ein Update kann den Jailbreak entfernen. Dann laufen keine Scriptlets mehr. Die Anmeldung in `/var/local/tailscale` bleibt meist erhalten.
- **Werksreset:** Ein Reset löscht `/var/local` und damit die Anmeldung. Danach meldet sich der Kindle als neues Gerät an. Entferne das alte Gerät in der Tailscale-Verwaltung.

## Entfernen

Tippe `;kpm uninstall kindle-tailscale` in die Suchleiste der Startseite.

- **Danach weg:** Scriptlets, Tailscale-Programme, Autostart-Datei.
- **Danach noch da:** `settings.txt` und die Anmeldung in `/var/local/tailscale`. Eine neue Installation braucht deshalb keine neue Anmeldung.

Die Anmeldung löschst du so: Lösche per SSH den Ordner `/var/local/tailscale` und entferne den Kindle in der Tailscale-Verwaltung.
