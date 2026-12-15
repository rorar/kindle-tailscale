# Schnellstart

**Für wen:** Du hast einen Kindle mit Jailbreak und hast noch nie ein Terminal benutzt.
**Was du danach kannst:** Dein Kindle ist in deinem Tailscale-Netz. KOReader erreicht darüber deine Bücher-Server, auch unterwegs.

Tailscale verbindet deine Geräte zu einem privaten Netz, dem „Tailnet“. Jedes Gerät bekommt eine feste Adresse, egal in welchem WLAN es gerade ist.

Die Anleitung dauert etwa 20 Minuten. Nach der Installation führt dich ein Einrichtungs-Assistent in der App. Willst du den Assistenten nicht nutzen, nimm den Weg von Hand weiter unten.

## Voraussetzungen

Prüfe vor dem Start diese Punkte:

- [ ] Der Kindle hat einen modernen Jailbreak mit KPM, zum Beispiel nach der Anleitung von kindlemodding.org. In der Bibliothek gibt es dann Einträge, die auf `.sh` enden, etwa „Jobman“.
- [ ] Der Kindle ist mit dem WLAN verbunden.
- [ ] Du hast ein Tailscale-Konto. Ein kostenloses Konto reicht.
- [ ] Du hast einen Computer mit USB-Kabel für den Kindle.
- [ ] Du hast ein Handy mit Kamera, oder einen PC oder Laptop mit Webcam und einer Software, die QR-Codes liest (zum Beispiel CoBang unter Linux). Ohne Kamera geht es auch, siehe Weg A.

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
   Nach einigen Sekunden zeigt der Kindle die App Tailscale. Danach öffnet sich der Einrichtungs-Assistent von selbst.

Wenn der Eintrag **Tailscale** fehlt: Wechsle einmal zur Startseite und zurück.

## Mit dem Assistenten einrichten

Der Assistent hat 9 Schritte. Oben steht „Schritt 1 von 9“. Der rechte Knopf unten zeigt **Weiter**, wenn ein Schritt erledigt ist, und **Überspringen**, wenn er nicht erledigt ist. Du kannst jeden Schritt überspringen.

**Sprache und Prüfung:**

1. Tippe in Schritt 1 „Sprache“ auf **Weiter**. Für eine andere Sprache tippst du vorher auf **Sprache wählen** und dann auf die Sprache.
2. Tippe in Schritt 2 „Diesen Kindle prüfen“ auf **Weiter**. Hat „Kernel ist neu genug“ kein Häkchen, läuft Tailscale auf diesem Kindle nicht. Siehe [compatibility.md](compatibility.md).

**Tailscale-Programme:**

3. Suche in Schritt 3 „Tailscale-Programme“ den Knopf **Aktualisieren**. Zeigt der Schritt schon „Installiert“ mit einer Version, mach mit Punkt 6 dieser Liste weiter.
4. Tippe auf **Aktualisieren**. Der Kindle lädt etwa 33 MB.
5. Warte, bis „Installiert“ mit einer Versionsnummer erscheint.
6. Tippe auf **Weiter**.

**Anmelden:**

Schritt 4 „Anmelden“ zeigt auch den „Gerätename“ des Kindle, standardmäßig „kindle“. Nutzen mehrere Personen dein Tailnet, gib dem Kindle einen eigenen Namen, bevor du auf **Verbinden** tippst, zum Beispiel kindle-anna. Der Knopf **Gerätenamen ändern** öffnet den Dialog für den Namen. Die Regeln stehen unter „Gerätename“ in [user-guide.md](user-guide.md).

7. Tippe in Schritt 4 „Anmelden“ auf **Verbinden**. Der Schritt zeigt „Der QR-Code wird erstellt. Das dauert etwa 10 Sekunden …“.
8. Warte einige Sekunden. Der Schritt zeigt einen QR-Code und darunter einen Link, der mit `https://login.tailscale.com/` beginnt.
9. Scanne den QR-Code mit der Kamera deines Handys. Das Handy öffnet die Anmeldeseite von Tailscale.
   Ohne Handy geht auch die Webcam eines PCs oder Laptops mit einer Software, die QR-Codes liest, zum Beispiel CoBang unter Linux.
10. Melde dich auf dieser Seite bei Tailscale an.
11. Warte, bis der Schritt „Verbunden“ zeigt.
12. Tippe auf **Weiter**.

Anmeldung mit Auth-Key statt QR-Code: Speichere die Datei `auth.key` wie in Weg B unten, bevor du auf **Verbinden** tippst.

**Netzwerkmodus:**

13. Lies in Schritt 5 „Netzwerkmodus“ die Zeile „Jetzt in Gebrauch“. „TUN (alle Programme)“ heißt: Jedes Programm auf dem Kindle erreicht das Tailnet. „nur Proxy (userspace)“ heißt: nur Programme mit Proxy-Einstellung, zum Beispiel KOReader.
14. Tippe auf **Weiter**. „Automatisch (empfohlen)“ passt für die meisten. Für einen anderen Modus tippst du vorher auf **Netzwerkmodus wählen**. Siehe „Netzwerkmodus“ in [user-guide.md](user-guide.md).

**KOReader:**

> **Achtung:** Schließe KOReader vor dem nächsten Punkt. KOReader schreibt beim Schließen seine Einstellungen. Es würde die Änderung überschreiben.

15. Tippe in Schritt 6 „KOReader“ auf **Proxy in KOReader eintragen**.
16. Warte, bis das Kästchen „Proxy in KOReader“ ein Häkchen hat.
17. Tippe auf **Weiter**.

**Test eines Bücher-Servers:**

18. Tippe in Schritt 7 „Bücher-Server testen (optional)“ auf den Knopf „testen“ mit der Adresse deines OPDS-Katalogs. Gibt es keinen solchen Knopf, tippe die Adresse in das Textfeld, zum Beispiel `http://bookserver.example.ts.net:25600/opds/v1.2/catalog`, und tippe auf **Diese Adresse testen**.
19. Warte auf das Ergebnis. „Der Server antwortet“ ist richtig, auch mit „HTTP 401“.
20. Tippe auf **Weiter**.

**Quick Actions und Autostart:**

21. Tippe in Schritt 8 „Quick Actions“ auf **Weiter**. Die Bibliothek zeigt dann nur den Eintrag **Tailscale**. Für einzelne Einträge wie **Tailscale Start** tippst du vorher auf **Quick Actions**.

> **Achtung:** In Schritt 9 schreibt der Knopf **Autostart einschalten** sofort eine Datei in den Systembereich des Kindle. Lass ihn aus, wenn du die Rettungswege in [user-guide.md](user-guide.md) nicht kennst.

22. Tippe in Schritt 9 „Autostart“ auf **Fertig**.

Der Assistent schließt sich. Die App zeigt „Verbunden“. Hat KOReader noch keinen OPDS-Katalog, lege ihn jetzt an, siehe „KOReader verbinden“ unten.

Den Assistenten öffnest du wieder mit **Einrichtungs-Assistent** am Fuß der App.

## Weg von Hand ohne Assistenten

Nimm diesen Weg, wenn du den Assistenten geschlossen hast oder ein Schritt im Assistenten nicht geklappt hat.

### Tailscale-Programme

Wenn in der Zeile „Tailscale-Programme“ der Text „Nicht installiert“ steht:

1. Tippe in dieser Zeile auf **Versionen**.
2. Tippe im Dialog auf den Knopf „Auf … aktualisieren“ mit der Versionsnummer. Der Kindle lädt dann etwa 33 MB.
3. Warte, bis statt „Nicht installiert“ eine Versionsnummer steht.

### Anmelden

Du hast 2 Wege. Der Weg mit dem QR-Code ist einfacher.

**Weg A, mit QR-Code:**

1. Tippe in der App auf **Verbinden**.
2. Warte einige Sekunden. Zuerst zeigt die App „Der QR-Code wird erstellt. Das dauert etwa 10 Sekunden …“. Danach zeigt sie „Anmeldung nötig“, einen QR-Code und darunter einen Link, der mit `https://login.tailscale.com/` beginnt.
3. Scanne den QR-Code mit der Kamera deines Handys. Das Handy öffnet die Anmeldeseite von Tailscale.
   Ohne Handy geht auch die Webcam eines PCs oder Laptops mit einer Software, die QR-Codes liest, zum Beispiel CoBang unter Linux.
4. Melde dich auf dieser Seite bei Tailscale an.
5. Schau auf den Kindle. Die App aktualisiert sich von selbst und zeigt „Verbunden“.

Den Gerätenamen änderst du mit dem Knopf in der Zeile „Gerätename“, siehe [user-guide.md](user-guide.md).

Ohne Handy-Kamera: Tippe die Adresse unter dem QR-Code in einen Browser an einem beliebigen Computer, ohne die Lücken. Oder tippe auf **Kurzlink für dieses WLAN …** und tippe die kurze Adresse an einem Computer im selben WLAN ein; bestätige danach dein Konto am Kindle mit **Ja, verbinden**. Siehe „Anmelden ohne Kamera“ in [user-guide.md](user-guide.md). Der Link steht auch in der Datei `kindle-tailscale/login-url.txt` im USB-Speicher.

**Weg B, mit Auth-Key:**

1. Erzeuge in der Tailscale-Verwaltung unter *Settings → Keys* einen Auth-Key. Wähle „One-off“, also nur einmal nutzbar.
2. Speichere den Key als Datei `auth.key` im Ordner `kindle-tailscale` im USB-Speicher. Die Datei enthält nur den Key, zum Beispiel `tskey-auth-XXXX`.
3. Öffne die App **Tailscale** und tippe auf **Verbinden**. Das Paket verschiebt den Key aus dem USB-Speicher und löscht ihn nach der Anmeldung.
4. Warte, bis die App „Verbunden“ zeigt.

### KOReader verbinden

> **Achtung:** Schließe KOReader vor Punkt 1.

1. Tippe in der App in der Zeile „Proxy in KOReader“ auf **An**. Alternative ohne App: Wähle in KOReader das Menü **Einstellungen → Netzwerk** und tippe lange auf **HTTP-Proxy**. Trage `http://127.0.0.1:1055` ein und schalte den Proxy ein.
2. Öffne KOReader.
3. Lege in KOReader einen OPDS-Katalog an. Nimm als Adresse die Tailscale-Adresse deines Servers, zum Beispiel `http://bookserver.example.ts.net:25600/opds/v1.2/catalog`.

In der Bibliothek steht nur der Eintrag **Tailscale**. Willst du die Aktionen lieber als einzelne Einträge, etwa **Tailscale Start**: Tippe in der App in der Zeile „Quick Actions“ auf den Knopf und wähle sie aus. Die Bibliothek zeigt sie nach 1 bis 2 Minuten. Mehr dazu in [user-guide.md](user-guide.md).

## Woran du siehst, dass es läuft

- Die App zeigt „Verbunden“, einen schwarzen Kreis mit Häkchen und eine Adresse, die mit `100.` beginnt, zum Beispiel `100.64.0.1`.
- In der Tailscale-Verwaltung steht der Kindle unter *Machines*.
- KOReader lädt den Katalog auch dann, wenn der Kindle in einem fremden WLAN ist.

## Nach einem Neustart

Tailscale startet nicht von selbst. Öffne nach jedem Neustart des Kindle die App **Tailscale** und tippe auf **Verbinden**. Wenn du das automatisch willst, lies den Abschnitt „Autostart“ in [user-guide.md](user-guide.md).

## Entfernen

> **Achtung:** Hat die App den Proxy in KOReader eingetragen, mach ihn zuerst rückgängig. KOReader behält den Proxy nach dem Entfernen.

1. Schließe KOReader.
2. Öffne die App **Tailscale**.
3. Tippe in der Zeile „Proxy in KOReader“ auf **Aus**.
4. Tippe in die Suchleiste der Startseite `;kpm uninstall kindle-tailscale` und drück Enter.
5. Entferne den Kindle in der Tailscale-Verwaltung unter *Machines*.

Mehr Hilfe: [troubleshooting.md](troubleshooting.md).
