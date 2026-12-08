# Schnellstart

**Für wen:** Du hast einen Kindle mit Jailbreak und hast noch nie ein Terminal benutzt.
**Was du danach kannst:** Dein Kindle ist in deinem Tailscale-Netz. KOReader erreicht darüber deine Bücher-Server, auch unterwegs.

Tailscale verbindet deine Geräte zu einem privaten Netz, dem „Tailnet“. Jedes Gerät bekommt eine feste Adresse, egal in welchem WLAN es gerade ist.

Die Anleitung hat 12 Schritte und dauert etwa 20 Minuten.

## Voraussetzungen

Prüfe vor dem Start diese Punkte:

- [ ] Der Kindle hat einen modernen Jailbreak mit KPM, zum Beispiel nach der Anleitung von kindlemodding.org. In der Bibliothek gibt es dann Einträge, die auf `.sh` enden, etwa „Jobman“.
- [ ] Der Kindle ist mit dem WLAN verbunden.
- [ ] Du hast ein Tailscale-Konto. Ein kostenloses Konto reicht.
- [ ] Du hast einen Computer mit USB-Kabel für den Kindle.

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
   Der Kindle zeigt Text am oberen Rand. Am Ende steht „Tailscale … ist bereit“ oder ein Hinweis auf „Tailscale Update“.
6. Wenn der Hinweis auf „Tailscale Update“ erscheint: Tippe auf **Tailscale Update**. Der Kindle lädt dann etwa 33 MB.

In der Bibliothek stehen jetzt 7 neue Einträge, die mit „Tailscale“ beginnen. Wenn sie fehlen: Wechsle einmal zur Startseite und zurück.

## Anmelden

Du hast 2 Wege. Der Weg mit dem Link ist einfacher.

**Weg A, mit Link:**

7. Tippe auf **Tailscale Start**.
8. Der Kindle zeigt einen Link, der mit `https://login.tailscale.com/` beginnt. Der Link steht auch in der Datei `kindle-tailscale/login-url.txt` im USB-Speicher.
9. Öffne den Link am Handy oder Computer und melde dich bei Tailscale an.
10. Tippe auf **Tailscale Status**. Dort muss „Tailscale: Running“ stehen.

**Weg B, mit Auth-Key:**

7. Erzeuge in der Tailscale-Verwaltung unter *Settings → Keys* einen Auth-Key. Wähle „One-off“, also nur einmal nutzbar.
8. Speichere den Key als Datei `auth.key` im Ordner `kindle-tailscale` im USB-Speicher. Die Datei enthält nur den Key, zum Beispiel `tskey-auth-XXXX`.
9. Tippe auf **Tailscale Start**. Das Paket verschiebt den Key aus dem USB-Speicher und löscht ihn nach der Anmeldung.
10. Tippe auf **Tailscale Status**. Dort muss „Tailscale: Running“ stehen.

## KOReader verbinden

11. Öffne KOReader. Wähle das Menü **Einstellungen → Netzwerk** und tippe lange auf **HTTP-Proxy**. Trage `http://127.0.0.1:1055` ein und schalte den Proxy ein.
12. Lege in KOReader einen OPDS-Katalog an. Nimm als Adresse die Tailscale-Adresse deines Servers, zum Beispiel `http://server.example.ts.net:25600/opds/v1.2/catalog`.

## Woran du siehst, dass es läuft

- **Tailscale Status** zeigt „Tailscale: Running“ und eine Adresse, die mit `100.` beginnt.
- In der Tailscale-Verwaltung steht der Kindle unter *Machines*.
- KOReader lädt den Katalog auch dann, wenn der Kindle in einem fremden WLAN ist.

## Nach einem Neustart

Tailscale startet nicht von selbst. Tippe nach jedem Neustart des Kindle auf **Tailscale Start**. Wenn du das automatisch willst, lies den Abschnitt „Autostart“ in [user-guide.md](user-guide.md).

## Entfernen

1. Tippe in die Suchleiste der Startseite `;kpm uninstall kindle-tailscale` und drück Enter.
2. Entferne den Kindle in der Tailscale-Verwaltung unter *Machines*.

Mehr Hilfe: [troubleshooting.md](troubleshooting.md).
