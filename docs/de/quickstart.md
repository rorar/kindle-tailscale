# Schnellstart

**Für wen:** Du hast einen Kindle mit Jailbreak und hast noch nie ein Terminal benutzt.
**Was du danach kannst:** Dein Kindle ist in deinem Tailscale-Netz. KOReader erreicht darüber deine Bücher-Server, auch unterwegs.

Tailscale verbindet deine Geräte zu einem privaten Netz, dem „Tailnet“. Jedes Gerät bekommt eine feste Adresse, egal in welchem WLAN es gerade ist.

Die Anleitung hat 4 Teile und dauert etwa 20 Minuten.

## Voraussetzungen

Prüfe vor dem Start diese Punkte:

- [ ] Der Kindle hat einen modernen Jailbreak mit KPM, zum Beispiel nach der Anleitung von kindlemodding.org. In der Bibliothek gibt es dann Einträge, die auf `.sh` enden, etwa „Jobman“.
- [ ] Der Kindle ist mit dem WLAN verbunden.
- [ ] Du hast ein Tailscale-Konto. Ein kostenloses Konto reicht.
- [ ] Du hast einen Computer mit USB-Kabel für den Kindle.
- [ ] Du hast ein Handy mit Kamera. Ohne Kamera geht es auch, siehe Weg A.

Welche Kindle-Modelle funktionieren, steht in [compatibility.md](compatibility.md).

## Paket holen

Lade das neueste Release herunter. Du brauchst 2 Teile:

- den Ordner `kindle-tailscale-repo` mit den Dateien `manifest.v2.json` und `kindle-tailscale_<version>.kpkg`
- die Datei `kts-install.sh`

## Installieren

1. Verbinde den Kindle per USB mit dem Computer.
2. Kopiere den Ordner `kindle-tailscale-repo` in den Ordner `documents` auf dem Kindle.
3. Kopiere die Datei `kts-install.sh` ebenfalls in den Ordner `documents`.
4. Wirf den Kindle am Computer aus und zieh das Kabel ab.
5. Öffne die Bibliothek. Tippe auf **Tailscale Install**.
   Der Kindle zeigt Text am oberen Rand. Am Ende steht „Tailscale … ist bereit. Öffne die App: Tailscale“ oder „Tailscale-Programme fehlen noch“.
6. Öffne in der Bibliothek den neuen Eintrag **Tailscale**.
   Nach einigen Sekunden zeigt der Kindle die App Tailscale. Oben steht der Zustand, darunter der große Knopf **Verbinden**.
7. Wenn in der Zeile „Tailscale-Programme“ der Text „Nicht installiert“ steht: Tippe in dieser Zeile auf **Aktualisieren**. Der Kindle lädt dann etwa 33 MB. Warte, bis statt „Nicht installiert“ eine Versionsnummer steht.

Wenn der Eintrag **Tailscale** fehlt: Wechsle einmal zur Startseite und zurück.

In der Bibliothek steht nur dieser eine Eintrag. Willst du die Aktionen lieber als einzelne Einträge, etwa **Tailscale Start**: Stelle in der App die Zeile „Quick Actions“ auf **An**. Die Bibliothek zeigt sie nach 1 bis 2 Minuten. Mehr dazu in [user-guide.md](user-guide.md).

## Anmelden

Du hast 2 Wege. Der Weg mit dem QR-Code ist einfacher.

**Weg A, mit QR-Code:**

1. Tippe in der App auf **Verbinden**.
2. Warte einige Sekunden. Die App zeigt „Anmeldung nötig“, einen QR-Code und darunter einen Link, der mit `https://login.tailscale.com/` beginnt.
3. Scanne den QR-Code mit der Kamera deines Handys. Das Handy öffnet die Anmeldeseite von Tailscale.
4. Melde dich auf dieser Seite bei Tailscale an.
5. Schau auf den Kindle. Die App aktualisiert sich von selbst und zeigt „Verbunden“.

Ohne Handy-Kamera: Tippe den Link unter dem QR-Code am Computer ab. Der Link steht auch in der Datei `kindle-tailscale/login-url.txt` im USB-Speicher.

**Weg B, mit Auth-Key:**

1. Erzeuge in der Tailscale-Verwaltung unter *Settings → Keys* einen Auth-Key. Wähle „One-off“, also nur einmal nutzbar.
2. Speichere den Key als Datei `auth.key` im Ordner `kindle-tailscale` im USB-Speicher. Die Datei enthält nur den Key, zum Beispiel `tskey-auth-XXXX`.
3. Öffne die App **Tailscale** und tippe auf **Verbinden**. Das Paket verschiebt den Key aus dem USB-Speicher und löscht ihn nach der Anmeldung.
4. Warte, bis die App „Verbunden“ zeigt.

## KOReader verbinden

1. Öffne KOReader. Wähle das Menü **Einstellungen → Netzwerk** und tippe lange auf **HTTP-Proxy**. Trage `http://127.0.0.1:1055` ein und schalte den Proxy ein.
2. Lege in KOReader einen OPDS-Katalog an. Nimm als Adresse die Tailscale-Adresse deines Servers, zum Beispiel `http://bookserver.example.ts.net:25600/opds/v1.2/catalog`.

## Woran du siehst, dass es läuft

- Die App zeigt „Verbunden“, einen gefüllten Punkt und eine Adresse, die mit `100.` beginnt, zum Beispiel `100.64.0.1`.
- In der Tailscale-Verwaltung steht der Kindle unter *Machines*.
- KOReader lädt den Katalog auch dann, wenn der Kindle in einem fremden WLAN ist.

## Nach einem Neustart

Tailscale startet nicht von selbst. Öffne nach jedem Neustart des Kindle die App **Tailscale** und tippe auf **Verbinden**. Wenn du das automatisch willst, lies den Abschnitt „Autostart“ in [user-guide.md](user-guide.md).

## Entfernen

1. Tippe in die Suchleiste der Startseite `;kpm uninstall kindle-tailscale` und drück Enter.
2. Entferne den Kindle in der Tailscale-Verwaltung unter *Machines*.

Mehr Hilfe: [troubleshooting.md](troubleshooting.md).
