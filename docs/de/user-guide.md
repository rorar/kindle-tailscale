# Benutzerhandbuch

**Für wen:** Du hast kindle-tailscale installiert und willst wissen, was jedes Element der App tut und was du einstellen kannst.
**Was du danach kannst:** Du bedienst alle Funktionen, änderst Einstellungen und schaltest den Autostart sicher ein und aus.

## Die App Tailscale

Tippe in der Bibliothek auf den Eintrag **Tailscale**. Nach einigen Sekunden zeigt der Kindle die App. Auf einem Kindle Paperwhite 4 dauert das etwa 4 Sekunden.

Die App fragt den Zustand alle 10 Sekunden ab. Während einer Aktion oder einer Anmeldung fragt sie alle 2,5 Sekunden. Du musst nichts neu laden.

Zum Schließen tippst du auf den Schließen-Knopf in der Titelleiste oder wechselst zur Startseite.

| Element | Was es zeigt oder tut |
| --- | --- |
| Zustand mit Punkt | Ein gefüllter Punkt mit „Verbunden“: Der Kindle ist im Tailnet. Ein leerer Punkt mit „Aus“, „Startet …“, „Anmeldung nötig“, „Wartet auf Freigabe“ oder „Stoppt …“: Der Kindle ist nicht im Tailnet. |
| Angaben unter dem Zustand | „Adresse“: Tailscale-Adresse, zum Beispiel `100.64.0.1`. „Gerät“: der Name aus `hostname`. „Modus“ und „Proxy für KOReader“: nur, wenn Tailscale läuft. Dazu ein Hinweis, wenn der Kernel zu alt ist oder die Tailscale-Programme fehlen. |
| QR-Code und Link | Erscheint nur, wenn eine Anmeldung nötig ist. Scanne den QR-Code mit dem Handy. Darunter steht derselbe Link als Text. |
| **Verbinden** / **Trennen** | Startet Tailscale und verbindet den Kindle mit dem Tailnet, oder beendet Tailscale. Die Anmeldung bleibt beim Trennen gespeichert. Während einer Aktion steht dort „Bitte warten …“. |
| Meldungsfeld | Während einer Aktion: der Name der Aktion und die letzten 4 Zeilen ihrer Meldungen. Danach: das Ergebnis, zum Beispiel „Dateien empfangen.“ |
| Taildrop, Knopf **Abholen** | Holt Dateien ab, die du mit Taildrop an den Kindle geschickt hast. Geht nur, wenn die App „Verbunden“ zeigt. |
| Tailscale-Programme, Knopf **Aktualisieren** | Zeigt die installierte Tailscale-Version oder „Nicht installiert“. Der Knopf lädt die neueste Version und prüft sie. |
| Autostart, **Aus** / **An** | Schaltet den Start beim Einschalten des Kindle ein oder aus. **An** braucht ein zweites Tippen innerhalb von 10 Sekunden. Siehe „Autostart“ unten. |
| Quick Actions, **Aus** / **An** | Blendet die 7 einzelnen Einträge in der Bibliothek ein oder aus. Siehe „Quick Actions“ unten. |
| Tailscale-SSH, **Aus** / **An** | Setzt `ssh`. Läuft Tailscale, verbindet die App neu, damit die Einstellung wirkt. |
| Sprache, **Deutsch** / **English** | Setzt `lang`. Gilt sofort für die App und für die Meldungen am Bildschirm. |
| Fußzeile | Version des Pakets, zum Beispiel „kindle-tailscale 0.2.2“. |

Ein gestrichelter Knopf reagiert nicht. Das passiert, wenn eine Aktion noch läuft, wenn Tailscale nicht verbunden ist (**Abholen**) oder wenn die Programme fehlen (**Verbinden**). Es läuft immer nur eine Aktion. Tippst du währenddessen eine zweite an, meldet die App „Eine andere Aktion läuft noch.“

## Quick Actions

Quick Actions sind 7 einzelne Einträge in der Bibliothek. Jeder Eintrag tut dasselbe wie ein Knopf der App, ohne dass du die App öffnest. Ein Tippen führt ihn aus. Die Meldungen erscheinen am oberen Bildschirmrand.

Standardmäßig sind die Quick Actions aus. Dann steht in der Bibliothek nur der Eintrag **Tailscale**.

| Eintrag | Was er tut | In der App | Typische Meldung |
| --- | --- | --- | --- |
| **Tailscale Start** | Startet Tailscale und verbindet den Kindle mit dem Tailnet. Ohne Anmeldung zeigt er einen Anmelde-Link. | **Verbinden** | „Tailscale: Running“ |
| **Tailscale Stop** | Beendet Tailscale. Die Anmeldung bleibt gespeichert. | **Trennen** | „Tailscale gestoppt.“ |
| **Tailscale Status** | Zeigt Zustand, Tailscale-Adresse, Modus, Proxy, Version und Autostart. | Zustand und Angaben | „Tailscale: Running / Adresse: 100.64.0.1“ |
| **Tailscale Taildrop** | Holt Dateien ab, die du mit Taildrop an den Kindle geschickt hast. | **Abholen** | „Dateien empfangen.“ |
| **Tailscale Update** | Lädt die neueste Tailscale-Version und prüft sie. | **Aktualisieren** | „Installiert: 1.x.y“ |
| **Tailscale Autostart on** | Schaltet den Start beim Einschalten des Kindle ein. Fragt nicht nach. | Autostart **An** | „Autostart ist an.“ |
| **Tailscale Autostart off** | Schaltet den Autostart wieder aus. | Autostart **Aus** | „Autostart ist aus.“ |

**Einblenden:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Quick Actions“ auf **An**.
3. Warte 1 bis 2 Minuten. Der Kindle liest den Ordner `documents` in dieser Zeit neu ein. Danach stehen die 7 Einträge in der Bibliothek.

**Ausblenden:** Tippe in der Zeile „Quick Actions“ auf **Aus**. Nach 1 bis 2 Minuten sind die 7 Einträge aus der Bibliothek verschwunden.

Auf einem Kindle Paperwhite 4 dauerte das Einblenden etwa 100 Sekunden und das Ausblenden 40 bis 60 Sekunden.

Der Schalter speichert die Einstellung `quick_actions` in `settings.txt`. Per SSH schaltest du mit `/var/local/kmc/bin/kpm launch kindle-tailscale quick-on` oder `quick-off`. Änderst du `quick_actions` von Hand in `settings.txt`, wirkt das erst beim nächsten Upgrade des Pakets.

## Einstellungen

Die Einstellungen stehen in der Datei `kindle-tailscale/settings.txt` im USB-Speicher. 3 davon änderst du direkt in der App: `lang`, `ssh` und `quick_actions`. Die anderen bearbeitest du am Computer mit einem Texteditor. Jede Zeile hat die Form `name=wert`. Zeilen mit `#` am Anfang sind Kommentare. Änderungen in der Datei wirken beim nächsten Verbinden.

| Name | Bedeutung | Standard | Erlaubte Werte |
| --- | --- | --- | --- |
| `hostname` | Name des Kindle im Tailnet | `kindle` | Buchstaben, Ziffern, `-` |
| `mode` | Netzwerkmodus. `userspace` läuft auf jedem Kindle. `tun` braucht TUN im Kernel und fällt sonst auf `userspace` zurück. | `userspace` | `userspace`, `tun` |
| `proxy` | Adresse des lokalen Proxys. SOCKS5 und HTTP teilen sich den Port. | `127.0.0.1:1055` | `127.0.0.1:<port>` |
| `ssh` | Tailscale-SSH: Geräte im Tailnet dürfen eine root-Shell auf dem Kindle öffnen, wenn deine Tailnet-Regeln das erlauben. Schalter in der App. | `off` | `on`, `off` |
| `taildrop_dir` | Ordner für Taildrop-Dateien | `/mnt/us/documents` | Pfad unter `/mnt/us` |
| `no_logs` | `on`: tailscaled schickt keine Logs an Tailscale. Der Tailscale-Support kann dann nicht helfen. | `off` | `on`, `off` |
| `lang` | Sprache der App und der Meldungen. Schalter in der App. | `en` | `en`, `de` |
| `quick_actions` | `on`: Die 7 einzelnen Einträge stehen in der Bibliothek. `off`: Nur der Eintrag **Tailscale** steht dort. Schalter in der App. | `off` | `on`, `off` |
| `extra_up_args` | Weitere Schalter für `tailscale up`, zum Beispiel `--accept-routes` | leer | Buchstaben, Ziffern, `= . _ , : / -` und Leerzeichen |

Ein ungültiger Wert wird nicht benutzt. Das Paket nimmt den Standard und schreibt eine Zeile ins Log. **Tailscale Start** meldet den Wert zusätzlich am Bildschirm.

## KOReader und andere Programme

Im Modus `userspace` erreichen Programme das Tailnet nur über den Proxy. Stelle in KOReader unter **Einstellungen → Netzwerk → HTTP-Proxy** die Adresse `http://127.0.0.1:1055` ein.

Über den Proxy funktionieren Adressen mit `http://`. Ob `https://` durch den Proxy geht, hängt von der KOReader-Version ab.

## Taildrop

Mit Taildrop schickst du Dateien von anderen Geräten im Tailnet an den Kindle.

1. Schicke die Datei am Handy oder Computer per Taildrop an den Kindle.
2. Öffne am Kindle die App **Tailscale**.
3. Tippe in der Zeile „Taildrop“ auf **Abholen**.
4. Die Datei liegt danach im Ordner aus `taildrop_dir`. Die Bibliothek aktualisiert sich nach kurzer Zeit.

Mit Quick Actions geht es auch ohne App: Tippe auf **Tailscale Taildrop**.

Gibt es schon eine Datei mit demselben Namen, bekommt die neue Datei einen geänderten Namen.

## Tailscale aktualisieren

**Mit WLAN:** Öffne die App **Tailscale** und tippe in der Zeile „Tailscale-Programme“ auf **Aktualisieren**. Mit Quick Actions geht auch **Tailscale Update**. Das Paket fragt pkgs.tailscale.com nach der neuesten Version, lädt sie und prüft die SHA-256-Prüfsumme. Erst nach bestandener Prüfung ersetzt es die alten Programme. Die alten bleiben als `.bak`-Dateien. Lief Tailscale vorher, startet es danach neu.

**Ohne WLAN:**

1. Lade am Computer die Datei `tailscale_<version>_arm.tgz` von pkgs.tailscale.com. Die Version muss in `tailscale.version` im Paket stehen.
2. Kopiere die Datei in den Ordner `kindle-tailscale` im USB-Speicher.
3. Öffne die App **Tailscale** und tippe auf **Aktualisieren**. Das Paket prüft die Datei gegen die gespeicherte Prüfsumme.

Das Update braucht etwa 170 MB freien Speicher.

**Upgrade des Pakets:** Ein Upgrade von kindle-tailscale mit KPM behält Programme, Einstellungen und Anmeldung. Lief Tailscale vor dem Upgrade, startet das Upgrade es danach wieder.

## Autostart

Standardmäßig startet Tailscale nur, wenn du in der App auf **Verbinden** tippst.

> **Achtung:** Der Autostart schreibt eine Datei in den Systembereich des Kindle: `/etc/upstart/kindle-tailscale.conf`. KindleModding rät Paketen davon ab, weil ein Fehler dort den Start des Kindle stören kann. Das Paket hält die Datei deshalb minimal und baut einen Notschalter ein. Schalte den Autostart nur ein, wenn du die Rettungswege unten kennst.

**Einschalten:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Autostart“ auf **An**. Der Text darunter ändert sich zu „Schreibt in den Systembereich. Zum Bestätigen noch einmal auf An tippen.“
3. Tippe innerhalb von 10 Sekunden noch einmal auf **An**.

Nach dem nächsten Neustart startet Tailscale von selbst und verbindet sich, sobald WLAN da ist. Mit Quick Actions geht auch **Tailscale Autostart on**. Dieser Eintrag fragt nicht nach.

**Ausschalten:** Tippe in der Zeile „Autostart“ auf **Aus**, oder tippe auf **Tailscale Autostart off**. Die Datei im Systembereich wird gelöscht.

**Notschalter:** Lege im USB-Speicher im Ordner `kindle-tailscale` eine leere Datei namens `NO_AUTOSTART` an. Dann startet Tailscale beim Booten nicht, auch wenn der Autostart an ist. Weitere Rettungswege stehen in [troubleshooting.md](troubleshooting.md).

**Akku:** Mit Autostart läuft tailscaled dauerhaft im Hintergrund. Wenn der Bildschirm aus ist, schaltet der Kindle das WLAN ab. tailscaled verbindet sich danach von selbst neu. Der Mehrverbrauch ist klein, aber messbar.

## Nach einem Firmware-Update oder Werksreset

- **Firmware-Update:** Ein Update kann den Jailbreak entfernen. Dann laufen keine Scriptlets mehr, also auch die App nicht. Die Anmeldung in `/var/local/tailscale` bleibt meist erhalten. Fehlt nach dem Update nur die App, tippe auf den Eintrag **Tailscale**. Er registriert die App-Seite bei jedem Öffnen neu.
- **Werksreset:** Ein Reset löscht `/var/local` und damit die Anmeldung und die App-Seite. Danach meldet sich der Kindle als neues Gerät an. Entferne das alte Gerät in der Tailscale-Verwaltung.

## Entfernen

Tippe `;kpm uninstall kindle-tailscale` in die Suchleiste der Startseite.

- **Danach weg:** der Eintrag **Tailscale**, die Quick Actions, die App-Seite und ihre Registrierung, die Tailscale-Programme, die Autostart-Datei.
- **Danach noch da:** `settings.txt` und die Anmeldung in `/var/local/tailscale`. Eine neue Installation braucht deshalb keine neue Anmeldung.

Die Anmeldung löschst du so: Lösche per SSH den Ordner `/var/local/tailscale` und entferne den Kindle in der Tailscale-Verwaltung.
