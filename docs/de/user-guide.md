# Benutzerhandbuch

**Für wen:** Du hast kindle-tailscale installiert und willst wissen, was jedes Element der App tut und was du einstellen kannst.
**Was du danach kannst:** Du bedienst alle Funktionen, änderst Einstellungen und schaltest den Autostart sicher ein und aus.

## Die App Tailscale

Tippe in der Bibliothek auf den Eintrag **Tailscale**. Nach einigen Sekunden zeigt der Kindle die App. Auf einem Kindle Paperwhite 4 dauert das etwa 4 Sekunden.

**Ladebildschirm:** Bis die App den ersten Zustand hat, zeigt sie das App-Symbol in der Mitte des Bildschirms, den Namen „Tailscale“ und darunter 3 Punkte. Die Punkte werden nacheinander groß. In der Bibliothek hat der Eintrag **Tailscale** eine Kachel mit demselben Symbol und dem Namen, wie der Eintrag von Jobman. Ist der erste Zustand da, zeigt die App den Hauptbildschirm. Antwortet der App-Server nicht innerhalb von etwa 10 Sekunden (bis zu 30 Sekunden, solange seine Antwort unterwegs ist), zeigt die App „Keine Verbindung zur App. „Neu laden“ antippen oder App schließen und neu öffnen.“ und statt **Verbinden** den Knopf **Neu laden**. **Neu laden** lädt die Seite neu, ohne die App zu schließen. Diese Meldung zeigt die App auch, wenn der App-Server später nicht mehr antwortet. Antwortet der App-Server wieder, zeigt die App wieder den Zustand. Schließt du die App und öffnest sie wieder, zeigt sie wieder den Ladebildschirm bis zum ersten Zustand, nie die alte Seite oder „Keine Verbindung“; die Seite findet ihre neue Sitzung selbst (wenn nötig, lädt sie sich einmal neu).

Die App fragt den Zustand alle 10 Sekunden ab. Während einer Aktion oder einer Anmeldung fragt sie alle 2,5 Sekunden. Du musst nichts neu laden.

Zum Schließen tippst du auf den Schließen-Knopf in der Titelleiste oder wechselst zur Startseite.

| Element | Was es zeigt oder tut |
| --- | --- |
| Zustand mit Symbol | Ein schwarzer Kreis mit Häkchen und „Verbunden“: Der Kindle ist im Tailnet. Alle anderen Symbole heißen: Der Kindle ist nicht im Tailnet. 3 Punkte: Tailscale startet, eine Aktion läuft, oder „Trenne …“. Solange etwas läuft, erscheinen die drei Punkte am Ende seines Textes nacheinander („.“, „..“, „...“ und wieder von vorn), so siehst du, dass es noch läuft: „Startet“, „Trenne“, „Bitte warten“ auf dem Knopf und die Aktion im Meldungsfeld, zum Beispiel „Melde vom Tailnet ab“. Sie hören auf, sobald es fertig ist. Ein Tipp auf eine Aktion zeigt sie sofort als laufend, noch bevor der Kindle geantwortet hat. Ein Ausrufezeichen: „Anmeldung nötig“, „Wartet auf Freigabe“ oder „Konto bestätigen“ (nach einer Anmeldung mit dem Kurzlink). Ein X: „Aus“, oder die App hat keine Verbindung. |
| Angaben unter dem Zustand | „Adresse“: Tailscale-Adresse, zum Beispiel `100.64.0.1`. „Gerät“: der Name aus `hostname`. „Modus“ (`tun` oder `userspace`) und „Proxy für KOReader“: nur, wenn Tailscale läuft. Dazu ein Hinweis, wenn der Kernel zu alt ist, zum Beispiel „Dieser Kindle hat Linux 3.0 – Tailscale braucht mindestens 3.2.“, oder wenn die Tailscale-Programme fehlen. |
| Hinweis „Experimentell“ | Nur auf Linux 3.0 und 3.1: „Experimentell: Dieser Kindle hat Linux 3.0. Tailscale ist offiziell erst ab 3.2 freigegeben. Es kann laufen, ist aber nicht geprüft.“ **Trotzdem verwenden …** öffnet eine Bestätigung; **Erlauben** dort lässt Tailscale starten (Einstellung `old_kernel`). Bis dahin reagiert **Verbinden** nicht. |
| Einstellungen, Zahnrad oben rechts | Öffnet die Einstellungen mit dem Abschnitt „Erweitert“: welches TUN-Modul die App laden darf. Siehe „Einstellungen: Erweitert“ unten. Ohne Verbindung zur App öffnet es sich auch und bietet **Neu laden**. |
| QR-Code, Adresse und Kurzlink | Erscheint, wenn eine Anmeldung nötig ist. Scanne den QR-Code mit dem Handy. Darunter: „Keine Kamera? Tippe diese Adresse in einen Browser, ohne die Lücken:“ und derselbe Link, groß, sein Code in Vierergruppen, zum Beispiel `login.tailscale.com/a/` und `1a2b 3c4d 5e6f`. **Kurzlink für dieses WLAN …** erstellt stattdessen eine kurze Adresse, siehe „Anmelden ohne Kamera“ unten. Solange **Verbinden** läuft und noch kein Link da ist, zeigt die Karte „Der QR-Code wird erstellt. Das dauert etwa 10 Sekunden …“. |
| TUN-Hinweis | Nur wenn `mode` auf `auto` oder `tun` steht und TUN nicht starten konnte: „Kein passendes TUN-Modul für diese Firmware. Proxy-Modus aktiv …“, mit **Modul suchen** und **Geräte-Bericht erstellen**. Siehe „Dein Kindle hat kein TUN und kein mitgeliefertes Modul“ in [compatibility.md](compatibility.md). Mit „Eigenes tun.ko verwenden“ in den Einstellungen und noch keiner gewählten Datei: „Noch kein eigenes tun.ko gewählt. Proxy-Modus.“ mit dem Knopf **Einstellungen**. |
| **Verbinden** / **Trennen** | Startet Tailscale und verbindet den Kindle mit dem Tailnet, oder beendet Tailscale. Die Anmeldung bleibt beim Trennen gespeichert. Während einer Aktion steht dort „Bitte warten“ mit den wandernden Punkten. |
| Meldungsfeld | Während einer Aktion: der Name der Aktion und die letzten 4 Zeilen ihrer Meldungen; der Name und eine letzte Zeile, die auf „…“ endet, haben die wandernden Punkte, zum Beispiel „Melde ab“ und „Melde vom Tailnet ab“ nach **Abmelden**. Danach: das Ergebnis, zum Beispiel „Dateien empfangen.“ |
| Taildrop-Hinweis | Nur auf einem Kindle, der kindle-tailscale schon vor 0.8.0 hatte, einmal: Taildrop legt Dateien nach `/mnt/us/documents`, neue Installationen nutzen einen eigenen Ordner `/mnt/us/taildrop`. **Ordner wählen …** öffnet den Dialog „Ordner für Taildrop“, denselben wie **Ändern** bei „Zielordner“, mit `/mnt/us/taildrop` eingetragen. **Speichern** dort übernimmt den Ordner und beendet den Hinweis. Das × schließt den Hinweis, und der Ordner bleibt. Siehe „Taildrop-Ordner“ unten. |
| Taildrop, Knopf **Abholen** / **Abbrechen** | **Abholen** wartet bis zu 5 Minuten auf Dateien, die du mit Taildrop an den Kindle schickst. Während des Wartens zeigt der Knopf **Abbrechen**. **Abbrechen** beendet das Warten. **Abholen** geht nur, wenn die App „Verbunden“ zeigt und der Kindle kein ACL-Tag hat. Siehe „Taildrop“ unten. |
| Zielordner, Knopf **Ändern** mit Stift | Zeigt den Ordner für Taildrop-Dateien und ob die Bibliothek sie zeigt, zum Beispiel „/mnt/us/taildrop · nicht in der Bibliothek“. Der Knopf öffnet den Dialog „Ordner für Taildrop“. Siehe „Taildrop-Ordner“ unten. |
| Tailscale-Programme, Knopf **Versionen** | Zeigt die installierte Tailscale-Version und das automatische Update, zum Beispiel „1.106.4 · Auto-Update wöchentlich“. Der Knopf öffnet den Versionen-Dialog. Siehe „Versionen und Updates“ unten. |
| Proxy in KOReader, **Aus** / **An** | Trägt den Proxy von Tailscale in KOReader ein oder spielt die alten Werte zurück. Siehe „KOReader-Proxy“ unten. Ohne KOReader zeigt die Zeile „KOReader ist nicht installiert“ und hat keine Knöpfe. |
| Autostart, **Aus** / **An** | Schaltet den Start beim Einschalten des Kindle ein oder aus. **An** braucht ein zweites Tippen innerhalb von 10 Sekunden. Siehe „Autostart“ unten. |
| Quick Actions, Knopf | Zeigt **Aus**, **Alle** oder eine Anzahl, zum Beispiel „3 von 7“. Der Knopf öffnet einen Dialog mit einem Kästchen pro Quick Action. Siehe „Quick Actions“ unten. |
| Gerätename, Knopf mit Stift | Der Knopf zeigt den Namen des Kindle in deinem Tailnet, zum Beispiel „kindle“, und einen Stift. Er öffnet den Dialog „Gerätename“. Siehe „Gerätename“ unten. |
| Netzwerkmodus, Knopf | Der Knopf zeigt die Einstellung: **Automatisch**, **TUN** oder **Nur Proxy**. Unter dem Namen zeigt die Zeile den Modus in Gebrauch, zum Beispiel „Jetzt in Gebrauch: TUN (alle Programme)“. Wenn Tailscale aus ist: „Tailscale ist aus. Der Modus gilt beim nächsten Verbinden.“ Der Knopf öffnet den Dialog „Netzwerkmodus“. Siehe „Netzwerkmodus“ unten. |
| Tailscale-SSH, **Aus** / **An** | Setzt `ssh`. Läuft Tailscale, verbindet die App neu, damit die Einstellung wirkt. |
| Sprache, Knopf | Zeigt Flagge und Namen der benutzten Sprache. Bei der automatischen Sprache steht zusätzlich „Sprache des Kindle“ dort. Der Knopf öffnet den Sprach-Dialog. Siehe „Sprache“ unten. |
| Fußzeile | Die Knöpfe **Einrichtungs-Assistent** und **Über** und die Version des Pakets, zum Beispiel „kindle-tailscale 0.7.0“. **Über** öffnet den Dialog „Über diese App“. Siehe „Über diese App“ unten. |

Ein gestrichelter Knopf reagiert nicht. Das passiert, wenn eine Aktion noch läuft, wenn Tailscale nicht verbunden ist (**Abholen**), wenn der Kindle ein ACL-Tag hat (**Abholen**), wenn die Programme fehlen (**Verbinden**) oder wenn der Kernel zu alt ist (**Versionen**). Es läuft immer nur eine Aktion. Tippst du währenddessen eine zweite an, meldet die App „Eine andere Aktion läuft noch.“

**Scrollen:** Bewege den Finger auf der Seite nach oben oder unten. Die Seite folgt dem Finger. Ein Wisch, der auf einem Knopf beginnt, drückt den Knopf nicht. Ein Knopf reagiert nur auf ein Tippen: Der Finger hebt sich, nachdem er sich weniger als 30 Pixel bewegt hat.

## Anmelden ohne Kamera

Der QR-Code braucht ein Handy oder eine Webcam. Ohne geht es auf 2 Wegen.

**Adresse abtippen.** Die Karte zeigt den Anmeldelink groß: `login.tailscale.com/a/` und seinen Code in Vierergruppen. Tippe ihn in einen beliebigen Browser, ohne die Lücken. Der Browser geht dabei von selbst zu `https://login.tailscale.com`. Dafür verlässt nichts den Kindle; es ist der sicherste Weg.

**Kurzlink für dieses WLAN.** Für einen Computer oder ein Handy im selben WLAN, wenn die lange Adresse zu mühsam ist:

1. Tippe auf **Kurzlink für dieses WLAN …**. Die App fragt „Kurzlink erstellen?“ und nennt, wohin der Link führt, zum Beispiel `login.tailscale.com`. Tippe auf **Link erstellen**.
2. Nach einigen Sekunden zeigt die Karte „Tippe diese Adresse in einen Browser im selben WLAN:“ und den Link, zum Beispiel `http://192.168.1.23:8765/tslogin`: die WLAN-Adresse des Kindle, den Port 8765 und immer den Pfad `/tslogin`. Darunter: „Gilt einmal, noch 5 Minuten. Führt zu login.tailscale.com. Danach bestätigst du dein Konto am Kindle.“ und die Knöpfe **Ausblenden** und **Link beenden**. **Ausblenden** zeigt wieder QR-Code und Adresse, der Link gilt weiter; der Knopf **Kurzlink anzeigen (noch 4 Min.)** holt denselben Link mit den verbleibenden Minuten zurück. Solange ein Link gilt, erstellt die App keinen zweiten. Auch wer den Schritt des Einrichtungs-Assistenten verlässt, einen Dialog schließt oder die Seite neu lädt, beendet den Link nicht: Er erscheint wieder, solange er gilt. **Link beenden** macht ihn sofort ungültig.
3. Tippe ihn in einen Browser im selben WLAN. Groß- und Kleinschreibung ist egal; jeder andere Pfad als `/tslogin` bekommt „Not found“ und ändert nichts. Der Kindle schickt den Browser weiter zur Anmeldeseite (nur zu ihr; sonst liefert er nichts aus). Die Karte zeigt „Der Link wurde geöffnet. Melde dich im Browser an. Danach bittet dich der Kindle, das Konto zu bestätigen.“
4. Melde dich im Browser an.
5. Der Kindle zeigt „Ist das dein Tailscale-Konto?“ mit Konto und Tailnet, zum Beispiel „Konto: alice@example.com“. Bis du antwortest, ist der Kindle nicht verbunden und nimmt keine Verbindungen aus dem Tailnet an. **Ja, verbinden** verbindet. **Nein, abmelden** meldet den Kindle wieder ab: Nimm das, wenn das Konto nicht deins ist.

Der Link endet nach der ersten Nutzung, nach 5 Minuten, wenn die Anmeldung fertig ist, wenn das WLAN wechselt, wenn die App schließt, und mit **Link beenden**. Dann sagt die Karte, warum, etwa „Der Kurzlink ist abgelaufen.“, und bietet **Neuer Kurzlink** an. Nur Geräte im Subnetz des Kindle erreichen den Link: Die App öffnet einen Port in der Firewall des Kindle für dieses Subnetz und schließt ihn mit dem Link wieder, auch nach einem Absturz (der nächste Status der App räumt Reste weg) und bei einem Neustart (die Regel steht nur im Arbeitsspeicher).

> **Achtung:** Nutze den Kurzlink nur in einem WLAN, dem du vertraust, etwa zu Hause. Der Kurzlink ist einfaches `http`: Ein anderes Gerät im selben WLAN kann den Anmeldelink darin sehen, und wer sich zuerst damit anmeldet, dem gehört die Anmeldung. Deshalb fragt der Kindle danach nach dem Konto und bleibt getrennt, bis du auf **Ja, verbinden** tippst. Sagt der Browser, dass der Link schon benutzt wurde, oder ist das Konto nicht deins, tippe auf **Nein, abmelden** und melde dich neu an. In einem öffentlichen WLAN scanne lieber den QR-Code oder tippe die Adresse ab. Einzelheiten: „Kurzlink“ in [security.md](security.md).

Der Kurzlink braucht eine WLAN-Adresse eines Heim- oder Büronetzes (`10.x`, `172.16–31.x`, `192.168.x`, ein Netz mit höchstens 65.536 Adressen). Sonst sagt die App „Kein Kurzlink: Der Kindle hat keine Adresse in einem Heim-WLAN.“

**Eigener Steuerserver:** Mit `--login-server=URL` in `extra_up_args` (zum Beispiel Headscale) zeigt die App auch die Anmeldelinks dieses Servers, als QR-Code, Adresse und Kurzlink. Andere Links zeigt sie nie.

## Einrichtungs-Assistent

Der Einrichtungs-Assistent führt dich in 9 Schritten durch die erste Einrichtung. Jeder Schritt ist eine Entscheidung.

- Er öffnet sich von selbst, wenn du die App zum ersten Mal öffnest. Das gilt auch für den ersten Start nach einem Upgrade von 0.2.x.
- Er öffnet sich bei jedem Start der App erneut, bis du in Schritt 9 auf **Fertig** oder in Schritt 1 auf **Schließen** tippst. Die App speichert dann `onboarding` mit dem Wert `done` in `settings.txt`.
- Später öffnest du ihn mit **Einrichtungs-Assistent** am Fuß der App.

Oben zeigt jeder Schritt seine Nummer, zum Beispiel „Schritt 1 von 9“. Unten stehen 2 Knöpfe:

- Links: **Zurück**. In Schritt 1 heißt dieser Knopf **Schließen**.
- Rechts: **Weiter**, wenn der Schritt erledigt ist, **Überspringen**, wenn er nicht erledigt ist, **Fertig** in Schritt 9.

Du kannst jeden Schritt überspringen.

| Schritt | Was er zeigt | Was du antippen kannst |
| --- | --- | --- |
| 1. Sprache | Die benutzte Sprache mit Flagge | **Sprache wählen** öffnet den Sprach-Dialog. |
| 2. Diesen Kindle prüfen | 3 Kästchen: „Kernel ist neu genug“, „Tailscale-Programme sind vorhanden“, „KOReader ist installiert (optional)“. Ohne KOReader: „KOReader ist nicht installiert (optional)“ mit gestricheltem Kästchen: Tailscale geht auch ohne. | Nichts. Der Schritt ist erledigt, wenn der Kernel neu genug ist. |
| 3. Tailscale-Programme | Sind die Programme da und unbeschädigt: „Die offiziellen Tailscale-Programme sind geladen und geprüft.“ und die installierte Version. Fehlen sie oder sind sie beschädigt: „Die offiziellen Tailscale-Programme werden geladen und geprüft (etwa 33 MB, WLAN nötig).“; beschädigte Programme sagen zusätzlich „Die Tailscale-Programme sind beschädigt; sie werden neu geladen.“ Darunter: „Angeboten: X (neueste). Wähle die Version für diesen Kindle:“ und bis zu 5 Versionen (dieselbe Liste wie im Dialog Versionen: die neueste von pkgs.tailscale.com, die installierte, die gespeicherten, neuere Releases), jede mit „installiert“, „neueste“, „auf diesem Kindle gespeichert“ oder „Download etwa 33 MB“. Vorgewählt ist die neueste Version. Ohne WLAN: „Keine Verbindung zu pkgs.tailscale.com: Nur die installierte Version ist wählbar.“ Während ein Wechsel läuft: „Wechsle die Version“ und die Download-Zeile, zum Beispiel „Lade Tailscale 1.106.4 (etwa 33 MB)“, mit den wandernden Punkten | Eine Versionszeile wählt sie. **Weiter** lädt nichts, wenn die gewählte Version installiert und unbeschädigt ist. Eine andere Version: Der Knopf heißt **Laden und weiter** (bei einer gespeicherten Version **Wechseln und weiter**, ohne Download); er lädt, prüft und installiert sie wie der Dialog Versionen (eine ältere Version pausiert das automatische Update), und der Assistent geht weiter, sobald die Programme diese Version und unbeschädigt sind. Klappt es nicht, bleibt der Schritt stehen und zeigt „Das hat nicht geklappt.“ mit der Meldung. **Überspringen** geht ohne Änderung weiter. Beschädigte Programme ohne WLAN: „Zum Laden der Programme ist WLAN nötig. Schalte WLAN ein und öffne diesen Schritt erneut.“ und **Überspringen**. |
| 4. Anmelden | Den Zustand mit seinem Symbol und den „Gerätename“. Nach **Verbinden**: „Verbinde“ mit den wandernden Punkten, ebenso „Der QR-Code wird erstellt. Das dauert etwa 10 Sekunden“. Wenn eine Anmeldung nötig ist: einen QR-Code, den Link zum Abtippen und **Kurzlink für dieses WLAN …**, wie im Hauptbildschirm. | **Gerätenamen ändern** öffnet den Dialog „Gerätename“. **Verbinden** startet Tailscale. **Kurzlink für dieses WLAN …**, **Ausblenden**, **Kurzlink anzeigen**, **Link beenden**, **Ja, verbinden** und **Nein, abmelden** wirken wie in „Anmelden ohne Kamera“ oben. Der Schritt ist bei „Verbunden“ erledigt. |
| 5. Netzwerkmodus | Einen Text zum automatischen Modus, die Einstellung, zum Beispiel „Netzwerkmodus: Automatisch (empfohlen)“, und den Modus in Gebrauch, zum Beispiel „Jetzt in Gebrauch: TUN (alle Programme)“ | **Netzwerkmodus wählen** öffnet den Dialog „Netzwerkmodus“. Der Schritt ist immer erledigt. |
| 6. KOReader | Das Kästchen „Proxy in KOReader“. Nutzt Tailscale auf diesem Kindle TUN (es läuft im TUN-Modus, oder es ist aus, der Netzwerkmodus ist **Automatisch** oder **TUN** und der letzte Start fand TUN), heißt der Schritt „KOReader (optional)“ mit dem Hinweis „Deine Verbindung läuft auf diesem Kindle über TUN: KOReader erreicht dein Tailnet auch ohne Proxy. Der Proxy-Eintrag ist daher optional. Empfehlung: Überspringen.“ Im Proxy-Modus bleibt der Schritt, wie er ist: KOReader braucht den Proxy. | **Proxy in KOReader eintragen**. Siehe „KOReader-Proxy“ unten. Mit TUN ist **Überspringen** der schwarze (empfohlene) Knopf. |
| 7. Bücher-Server testen (optional) | Einen Knopf pro OPDS-Katalog in KOReader, ein Textfeld für eine Adresse und das Ergebnis („Teste die Adresse“ mit den wandernden Punkten, solange sie wartet) | „testen“ mit der Adresse eines Katalogs, oder **Diese Adresse testen** für das Textfeld |
| 8. Quick Actions | Was Quick Actions sind: Einträge in der Bibliothek neben der App, die eine Aktion ausführen, ohne die App zu öffnen, zum Beispiel Tailscale verbinden oder trennen. Die Auswahl, zum Beispiel **Aus** | **Quick Actions** öffnet den Quick-Actions-Dialog. |
| 9. Autostart | „Tailscale kann nach jedem Neustart deines Gerätes automatisch starten.“, das Kästchen „Autostart ist an“ oder „Autostart ist aus“, und dass dafür eine Datei in den Systembereich kommt, die Ausschalten wieder entfernt | **Autostart einschalten**, wenn er aus ist, **Autostart ausschalten**, wenn er an ist (ein zweiter Lauf des Assistenten kann ihn also wieder ausschalten) |

> **Achtung:** In Schritt 9 schreibt **Autostart einschalten** in den Systembereich. Wie der Schalter im Hauptbildschirm verlangt er ein zweites Tippen innerhalb von 10 Sekunden. Lies „Autostart“ unten, bevor du darauf tippst. **Autostart ausschalten** braucht kein zweites Tippen.

**Beschädigte Programme (Schritt 3 und Versionen):** Wenn die App die Tailscale-Programme installiert, schreibt sie deren Version und die SHA-256 von `tailscale` und `tailscaled` nach `kindle-tailscale/bin/programs.sha256` (eine gespeicherte Version behält ihre Datei in `versions/`). Schritt 3 prüft sie: Beide Dateien sind da, `tailscale version` läuft und meldet die gespeicherte Version, `tailscaled --version` läuft, und beide SHA-256 stimmen. Alles andere gilt als beschädigt, und der nächste Versionswechsel (auch auf dieselbe Version) lädt die Programme neu und prüft das Archiv wie immer gegen die veröffentlichte SHA-256. Das Hashen beider Programme (etwa 70 MB) dauerte im Emulator eines Paperwhite 4 etwa 1 bis 2 s; das Ergebnis gilt für dieselben Dateien, solange die App offen ist. Programme, die vor 0.12.1 installiert wurden, haben noch keine Aufzeichnung: Laufen sie, werden sie bei der ersten Prüfung aufgezeichnet.

**Der Test in Schritt 7:** Die App schickt die Adresse an den App-Server. Der App-Server ruft die Adresse über den lokalen Proxy von Tailscale auf und wartet höchstens 15 Sekunden. Danach zeigt die App den HTTP-Statuscode.

- Jede Antwort des Servers zählt als Erfolg, auch 401 „Anmeldung nötig“. Die App zeigt dann „Der Server antwortet (HTTP 401)“.
- Der Code 000 heißt: keine Antwort. Ein Code, der mit 5 beginnt, zählt ebenfalls als „Der Server antwortet nicht“.
- Die Adresse muss mit `http://` oder `https://` beginnen. Sie darf höchstens 300 Zeichen haben. Leerzeichen, Anführungszeichen und Buchstaben außerhalb von ASCII sind nicht erlaubt.
- Ohne Verbindung zeigt der Schritt „Erst verbinden (Schritt Anmelden).“

Auf einem Kindle Paperwhite 4 antwortete der Test einer Komga-OPDS-Adresse über den Proxy mit 401.

## Versionen und Updates

Die benutzten Tailscale-Programme liegen in `kindle-tailscale/bin` im USB-Speicher. Im Versionen-Dialog aktualisierst du sie, schaltest das automatische Update und gehst zu einer älteren Version zurück.

**Versionen-Dialog öffnen:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Tailscale-Programme“ auf **Versionen**.

Der Dialog zeigt:

- „Installiert“ mit der benutzten Version
- einen Knopf „Auf … aktualisieren“ mit der neuesten Version, oder den Text „Das ist die neueste Version.“
- den Schalter „Automatisches Update“ mit **Aus** und **Wöchentlich**
- die Liste „Zurück zu einer älteren Version“
- die letzten 5 Zeilen des Update-Logs
- den Knopf **Schließen**

Die Liste der neueren stabilen Tailscale-Versionen holt der Dialog aus den Releases von tailscale/tailscale auf GitHub. Das Paket behält diese Liste 1 Stunde lang. Ohne WLAN ist die Liste leer.

### Update

1. Öffne den Versionen-Dialog.
2. Tippe auf den Knopf „Auf … aktualisieren“ mit der Versionsnummer.
3. Warte, bis das Meldungsfeld „Installiert:“ und die neue Version zeigt.

Was passiert:

1. Das Paket fragt pkgs.tailscale.com nach der neuesten stabilen Version.
2. Es lädt das Archiv, etwa 33 MB, und prüft die SHA-256-Prüfsumme.
3. Es verschiebt die alten Programme zu den gespeicherten Versionen und installiert die neuen.
4. Es prüft die neuen Programme. Die Programme müssen starten. Lief Tailscale vorher, muss die neue Version innerhalb von 45 Sekunden „Verbunden“ erreichen.
5. Ist die Prüfung bestanden, zeigt das Meldungsfeld „Installiert:“ und die Version.
6. Scheitert die Prüfung, spielt das Paket die Version davor ohne Rückfrage zurück. Das Meldungsfeld zeigt „Tailscale 1.x.y lief nicht. Zurück auf“ und die alte Version.

Während des Updates ist Tailscale kurz getrennt. Es läuft immer nur ein Update. Ein zweites meldet „Ein Update läuft bereits.“ Mit Quick Actions tut **Tailscale Update** dasselbe wie „Auf … aktualisieren“.

Ein Download braucht etwa 170 MB freien Platz im USB-Speicher.

### Automatisches Update

Standardmäßig gilt `auto_update=weekly`. Das automatische Update arbeitet so:

- Es läuft im Hintergrund nach jedem Verbinden mit **Verbinden** oder **Tailscale Start**.
- Es fragt pkgs.tailscale.com höchstens einmal in 7 Tagen. Die erste Prüfung läuft nach dem ersten Verbinden.
- Gibt es eine neuere Version, installiert es sie mit derselben Prüfung wie ein Update von Hand. Scheitert die Prüfung, geht es ohne Rückfrage zur Version davor zurück.
- Antwortet pkgs.tailscale.com nicht, versucht es es beim nächsten Verbinden erneut.
- Der Autostart beim Booten startet das automatische Update nicht.
- Die Ergebnisse stehen im Update-Log unten im Versionen-Dialog.

**Ausschalten:** Tippe im Versionen-Dialog in der Zeile „Automatisches Update“ auf **Aus**. Das setzt `auto_update=off`.

**Einschalten:** Tippe im Versionen-Dialog in der Zeile „Automatisches Update“ auf **Wöchentlich**.

### Zu einer älteren Version zurück

Unter „Zurück zu einer älteren Version“ listet der Dialog bis zu 5 Versionen:

- zuerst die gespeicherten Versionen, markiert mit „auf diesem Kindle gespeichert“
- danach andere neuere Versionen, markiert mit „Download etwa 33 MB“

1. Öffne den Versionen-Dialog.
2. Tippe auf eine Version, zum Beispiel „Version 1.104.2“.
3. Warte, bis das Meldungsfeld „Installiert:“ und die Version zeigt.

Das Paket installiert die Version mit derselben Prüfung wie ein Update. Eine gespeicherte Version kommt ohne Download zurück. Eine geladene Version wird gegen die `.sha256`-Datei geprüft, die Tailscale neben dem Archiv veröffentlicht.

Ist die gewählte Version älter als die neueste Version, pausiert das Paket das automatische Update. Es setzt `auto_update=off` und meldet „Das automatische Update ist pausiert, damit diese Version bleibt.“ Ohne diese Pause würde die nächste wöchentliche Prüfung deine Wahl rückgängig machen. Für neue Updates tippst du im Versionen-Dialog auf **Wöchentlich**.

Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 dauerte der Weg zurück auf 1.104.2 mit Download 88 Sekunden und erreichte „Verbunden“. Der Weg zurück auf die gespeicherte Version 1.106.4 dauerte 24 Sekunden ohne Download.

### Was „gespeichert“ heißt

Bei jedem Versionswechsel verschiebt das Paket die benutzten Programme nach `kindle-tailscale/versions/<version>/` im USB-Speicher. Das sind die gespeicherten Versionen.

- Das Paket behält die 2 nach Versionsnummer neuesten davon und löscht die älteren.
- Eine Version, die die Prüfung nicht bestanden hat, wird nicht gespeichert.
- Eine gespeicherte Version kommt ohne Download und ohne WLAN zurück.
- Jede gespeicherte Version braucht so viel Platz wie die benutzten Programme.

### Ohne WLAN

Ohne WLAN zeigt der Versionen-Dialog keinen Knopf „Auf … aktualisieren“. Nimm stattdessen die Archiv-Datei im USB-Speicher:

1. Lade am Computer die Datei `tailscale_<version>_arm.tgz` von pkgs.tailscale.com. Die Version muss die Version aus `tailscale.version` im Paket sein.
2. Kopiere die Datei in den Ordner `kindle-tailscale` im USB-Speicher.
3. Tippe in der Bibliothek auf **Tailscale Update**. Fehlen die Programme, kannst du stattdessen in Schritt 3 des Einrichtungs-Assistenten auf **Aktualisieren** tippen.

Das Paket prüft die Datei gegen die Prüfsumme in `tailscale.version`. Nach der Installation löscht es die Datei.

**Upgrade des Pakets:** Ein Upgrade von kindle-tailscale mit KPM behält Programme, gespeicherte Versionen, Einstellungen und Anmeldung. Lief Tailscale vor dem Upgrade, startet das Upgrade es danach wieder.

## App-Updates

Die App selbst (nicht die Tailscale-Programme, siehe oben) schaut nach einer neueren Version von kindle-tailscale und aktualisiert sich über KPM.

**Öffnen:** In der Zeile „App-Updates“ auf **Updates …** tippen. Der Dialog zeigt die installierte Version und was die App weiß. Mit WLAN prüft er beim Öffnen sofort: **Prüfe** endet in drei Punkten, die nacheinander erscheinen, danach steht dort **Die App ist aktuell.** mit der Zeit dieser Prüfung, die angebotene Version oder **Die Prüfung am ZEIT hat nicht geklappt.** (mit dem Grund). Er installiert dabei nichts, und er prüft nicht noch einmal, wenn eine Prüfung, die geklappt hat, vor weniger als einer Minute endete. Ohne WLAN startet er keine Prüfung und sagt **Beim letzten Prüfen am ZEIT war die App aktuell.** mit dem Hinweis **Kein WLAN. Zum Prüfen WLAN einschalten.**, oder vor der ersten Prüfung **Noch nicht geprüft.** Er hat:

- **Automatisches Update:** **Aus** (keine Prüfung im Hintergrund; **Jetzt prüfen** geht trotzdem), **Nur prüfen** (Standard) oder **Installieren**.
- **Wie oft:** **Täglich**, **Wöchentlich** (Standard) oder **Monatlich**.
- **Jetzt prüfen.**

Die App prüft nur mit WLAN. Gibt es eine neuere Version, steht ganz oben in der App ein Banner **Update verfügbar: X**, und die Kachel **Tailscale** in der Bibliothek hat unten rechts einen kleinen Pfeil. **Was ist neu** zeigt die Neuerungen; **Installieren** startet das Update, und unten erscheint kurz **Update gestartet**. Die Knöpfe des Dialogs haben Symbole: eine Liste (**Was ist neu**), eine Lupe (**Jetzt prüfen**), ein Pfeil in eine Schale (**Jetzt installieren**), ein Kreispfeil (**Nochmal versuchen**).

**Wenn das Update einen Neustart braucht:** Ein Release kann sagen, dass danach der Kindle (oder die App) neu gestartet werden muss. Dann sagt ein schwarzer Kasten unter **Update verfügbar** das schon vor dem Installieren („Nach diesem Update den Kindle neu starten.“), und **Installieren** fragt noch einmal nach. Nach dem Update steht im Banner **Bitte den Kindle neu starten, um das Update auf X abzuschließen.** mit dem Knopf **Neu starten**, und die Kachel in der Bibliothek trägt ein Warnzeichen. Beides verschwindet von selbst, sobald der Kindle neu gestartet wurde (auch auf anderem Weg), bzw. bei einem Neustart der App, sobald du die App wieder öffnest.

**Während des Updates** zeigt die Kachel drei Punkte, und die App arbeitet weiter. Tailscale bleibt verbunden: Das Update startet es nur neu, wenn die neue Version andere Tailscale-Programme oder eine andere Art zu starten mitbringt; der Modus (TUN, Userspace, Proxy) bleibt so oder so gleich. Ist das Update fertig, lädt die App neu und meldet **Aktualisiert auf X.**, und die Kachel zeigt ein Häkchen, bis du die App öffnest.

**Geht etwas schief** (die neue Version lässt sich nicht installieren oder antwortet nicht), kommt die Version davor von selbst zurück. Die App meldet **Das Update auf X hat nicht geklappt.** mit dem Grund, und die Kachel zeigt ein Ausrufezeichen. **Nochmal versuchen** startet es noch einmal; **OK** schließt den Hinweis.

**Installieren** installiert von selbst nur, wenn keine Aktion der App läuft (zum Beispiel Taildrop oder ein Update der Tailscale-Programme), der Akku mindestens 20 % hat oder das Ladegerät steckt, die App nicht offen ist und kein Firmware-Update oder Neustart läuft. Eine Version, deren automatische Installation fehlgeschlagen ist, versucht die App nicht noch einmal von selbst.

Das Log der App-Updates ist `kindle-tailscale/update/update.log` im USB-Speicher.

## Quick Actions

Quick Actions sind 7 einzelne Einträge in der Bibliothek. Jeder Eintrag tut dasselbe wie ein Knopf der App, ohne dass du die App öffnest. Ein Tippen führt ihn aus. Die Meldungen erscheinen am oberen Bildschirmrand.

Standardmäßig sind die Quick Actions aus. Dann steht in der Bibliothek nur der Eintrag **Tailscale**.

Jeder Eintrag hat eine eigene Kachel: ein großes Symbol für die Aktion (zum Beispiel ein Abspiel-Dreieck für **Tailscale Start**, ein Quadrat für **Tailscale Stop**) mit seinem kurzen Namen, und unten rechts das kleine Symbol der App.

| Eintrag | Name in der Liste | Was er tut | In der App | Typische Meldung |
| --- | --- | --- | --- | --- |
| **Tailscale Start** | `start` | Startet Tailscale und verbindet den Kindle mit dem Tailnet. Ohne Anmeldung zeigt er einen Anmelde-Link. Ist Tailscale schon verbunden, ändert er nichts und meldet „Tailscale läuft bereits. Modus: tun“ (oder `userspace`). | **Verbinden** | „Tailscale: Running“ |
| **Tailscale Stop** | `stop` | Beendet Tailscale. Die Anmeldung bleibt gespeichert. Ist Tailscale schon aus, meldet er „Tailscale ist schon aus.“ | **Trennen** | „Tailscale gestoppt.“ |
| **Tailscale Status** | `status` | Zeigt Zustand, Tailscale-Adresse, Modus, Proxy, Version und Autostart. | Zustand und Angaben | „Tailscale: Running / Adresse: 100.64.0.1“ |
| **Tailscale Taildrop** | `taildrop` | Wartet bis zu 5 Minuten auf Dateien, die du mit Taildrop an den Kindle schickst. Das Warten lässt sich nicht abbrechen. | **Abholen** | „Dateien empfangen.“ |
| **Tailscale Update** | `update` | Installiert die neueste Tailscale-Version, mit derselben Prüfung wie der Versionen-Dialog. | „Auf … aktualisieren“ im Versionen-Dialog | „Installiert: 1.x.y“ |
| **Tailscale Autostart on** | `autostart-on` | Schaltet den Start beim Einschalten des Kindle ein. Fragt nicht nach. | Autostart **An** | „Autostart ist an.“ |
| **Tailscale Autostart off** | `autostart-off` | Schaltet den Autostart wieder aus. | Autostart **Aus** | „Autostart ist aus.“ |

**Quick Actions wählen:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Quick Actions“ auf den Knopf.
3. Tippe im Dialog auf jeden Eintrag, den du willst. Ein Tippen setzt oder löscht sein Häkchen.
4. Tippe auf **Speichern**.
5. Warte 1 bis 2 Minuten. Der Kindle liest den Ordner `documents` in dieser Zeit neu ein. Danach stehen die gewählten Einträge in der Bibliothek.

**Alle ausblenden:** Lösche im Dialog alle Häkchen und tippe auf **Speichern**. **Abbrechen** schließt den Dialog ohne Änderung.

Auf einem Kindle Paperwhite 4 dauerte das Einblenden etwa 100 Sekunden und das Ausblenden 40 bis 60 Sekunden.

**Die Einstellung:** Der Dialog speichert die Einstellung `quick_actions` in `settings.txt`. Sie hat 3 Formen:

- `quick_actions=on`: alle 7 Einträge
- `quick_actions=off`: kein Eintrag
- eine Liste von Namen aus der Tabelle, durch Kommas getrennt, ohne Leerzeichen, zum Beispiel `quick_actions=start,stop`

Enthält die Liste einen unbekannten Namen, ein leeres Element oder ein Leerzeichen, nimmt das Paket `off`. Per SSH nutzt du `/var/local/kmc/bin/kpm launch kindle-tailscale quick start,stop`. Die Befehle `quick-on` und `quick-off` gehen auch. Änderst du `quick_actions` von Hand in `settings.txt`, wirkt das erst beim nächsten Upgrade des Pakets.

## Sprache

Die App und die Meldungen am Bildschirm nutzen dieselbe Sprache. Version 0.4.0 hat die Sprachen Deutsch und English.

**Sprache wählen:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Sprache“ auf den Knopf.
3. Tippe im Dialog „Sprache wählen“ auf eine Sprache.

Die App wechselt die Sprache sofort. **Abbrechen** schließt den Dialog ohne Änderung.

**Automatische Sprache:** Die erste Zeile des Dialogs ist „Wie der Kindle (automatisch)“. Rechts steht die Sprache, die der Kindle gerade nutzt. Diese Zeile setzt `lang=auto`. Das ist der Standard.

Mit `lang=auto` findet das Paket die Sprache so:

1. Es liest die Zeile `LANG=` in der Datei `/var/local/system/locale`, zum Beispiel `de_DE`.
2. Es nimmt die Sprachdatei mit genau diesem Namen, zum Beispiel `de_DE.txt`.
3. Gibt es diese Datei nicht, nimmt es die Datei mit dem ersten Teil des Namens, zum Beispiel `de.txt`.
4. Gibt es auch diese Datei nicht, nimmt es Englisch.

Fehlt in einer Sprachdatei der Text einer Meldung, zeigen App und Skripte den englischen Text. Wie du eine Sprache hinzufügst, steht in [development.md](development.md).

## Gerätename

Der Gerätename ist der Name des Kindle in deinem Tailnet. Der Standard ist `kindle`. Die Tailscale-Verwaltung zeigt den Namen unter *Machines*. MagicDNS nutzt ihn als Namen des Kindle im Tailnet.

Gib dem Kindle einen eigenen Namen, zum Beispiel kindle-anna. Das hilft, wenn mehrere Personen ein Tailnet nutzen: Standardmäßig heißt jeder Kindle „kindle“. Mit eigenem Namen findet jede Person ihren Kindle in der Liste.

**Regeln für den Namen:**

- nur Buchstaben, Ziffern und „-“
- „-“ nicht als erstes oder letztes Zeichen
- bis zu 63 Zeichen

Tailscale zeigt den Namen in Kleinbuchstaben. Verletzt der Name eine Regel, zeigt der Dialog einen Hinweis unter dem Textfeld und speichert nichts.

**Gerätenamen ändern:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Gerätename“ auf den Knopf mit dem Namen und dem Stift.
3. Tippe im Dialog „Gerätename“ den neuen Namen ein, zum Beispiel kindle-anna.
4. Tippe auf **Speichern**.

Die App speichert den Namen als `hostname` in `settings.txt`. Läuft Tailscale, verbindet die App neu, damit der neue Name wirkt. **Abbrechen** schließt den Dialog ohne Änderung. In Schritt 4 des Einrichtungs-Assistenten öffnet **Gerätenamen ändern** (mit dem Stift) denselben Dialog.

Ein neuer Name ändert auch den MagicDNS-Namen des Kindle. Die Tailscale-Adresse, zum Beispiel `100.64.0.1`, bleibt gleich. Was das für Tailnet-Regeln heißt, steht in [tailnet-admins.md](tailnet-admins.md).

## Netzwerkmodus

Der Netzwerkmodus bestimmt, wie Programme auf dem Kindle dein Tailnet erreichen. Die Einstellung heißt `mode` in `settings.txt`. In der App tippst du auf den Knopf in der Zeile „Netzwerkmodus“. Der Einrichtungs-Assistent bietet denselben Dialog in Schritt 5.

Der Dialog „Netzwerkmodus“ zeigt eine kurze Erklärung, den Modus in Gebrauch und 3 Möglichkeiten. Die aktuelle Einstellung hat einen dicken Rahmen.

| Möglichkeit | Einstellung | Was sie tut |
| --- | --- | --- |
| **Automatisch (empfohlen)** | `mode=auto` | TUN, wenn der Kindle es erlaubt, sonst nur Proxy |
| **TUN (alle Programme)** | `mode=tun` | Jedes Programm erreicht das Tailnet. Ohne TUN: nur Proxy, und die Meldung „TUN nicht verfügbar. Nutze Userspace-Modus.“ |
| **Nur Proxy (userspace)** | `mode=userspace` | Nur Programme mit Proxy-Einstellung erreichen das Tailnet, zum Beispiel KOReader |

**Abbrechen** schließt den Dialog ohne Änderung.

- Wählst du einen anderen Modus und Tailscale läuft, speichert die App die Einstellung und verbindet neu. Der neue Modus gilt nach diesem Verbinden. Während des Verbindens zeigt der Hauptknopf „Bitte warten …“.
- Ist Tailscale aus, speichert die App nur die Einstellung. Der Modus gilt beim nächsten **Verbinden**.
- „Jetzt in Gebrauch“ zeigt den Modus, den tailscaled benutzt: „TUN (alle Programme)“ oder „nur Proxy (userspace)“. Mit **Automatisch** sagt dir diese Zeile, ob TUN auf diesem Kindle geht.

Die Einzelheiten zu TUN stehen im nächsten Abschnitt.

## TUN: Tailscale für jedes Programm

Im TUN-Modus erreicht jedes Programm auf dem Kindle das Tailnet, zum Beispiel KOReader, der Browser und Programme per SSH. Die Programme brauchen keine Proxy-Einstellung. Auch Tailnet-Namen funktionieren in jedem Programm, zum Beispiel bookserver und bookserver.example.ts.net.

TUN ist ein Netzwerkgerät des Linux-Kernels. Tailscale braucht es für diesen Modus. Ohne TUN läuft Tailscale im Modus `userspace`. Dann erreichen nur Programme mit Proxy-Einstellung das Tailnet.

**So arbeitet `mode=auto`:** Bei jedem Verbinden geht das Paket diese Schritte durch. Das eigene TUN des Kindle kommt immer zuerst; hat er es, lädt das Paket nichts herunter und nichts in den Kernel.

1. Hat der Kernel TUN (eingebaut, oder ein TUN-Modul ist schon geladen), nutzt das Paket es.
2. Hat der Kindle ein eigenes TUN-Modul in `/lib/modules` (Amazon liefert vielleicht eines, oder du hast die Firmware gepatcht), lädt das Paket es mit `modprobe`.
3. Sonst sucht das Paket ein eigenes Modul, so wie es die Einstellung „TUN-Modul“ erlaubt (siehe „Einstellungen: Erweitert“ unten): zuerst eines, das für genau diesen Kernel-Build gebaut ist, dann eines, das zu diesem Kernel passt (dieselbe Kernel-Version und -Optionen und dieselben Prüfsummen der Kernel-Funktionen, die es aufruft). Es lädt dieses Modul.
4. Fehlt TUN dann immer noch, oder startet tailscaled nicht mit TUN, startet das Paket Tailscale im Modus `userspace`.

Mit `mode=tun` geht das Paket dieselben Schritte durch. Ist TUN nicht möglich, zeigt der Bildschirm zusätzlich „TUN nicht verfügbar. Nutze Userspace-Modus.“

**Das mitgelieferte Modul:** Der Kernel des Kindle Paperwhite 4 hat kein TUN. Darum bringt das Paket das Modul `tun.ko` für den Kindle Paperwhite 4 mit Firmware 5.18.1 mit. Es passt auch zu 5.18.1.1.1: Diese Firmware hat denselben Kernel, nur zu einer anderen Zeit gebaut.

- Das Paket lädt das Modul nur, wenn es zum Kernel passt und die Prüfsumme der Datei stimmt. Der Kernel prüft beim Laden noch einmal und lehnt ein Modul, das nicht passt, ohne Schaden ab.
- Das Modul kommt nur in den Arbeitsspeicher. Das Paket schreibt nichts in den Systembereich.
- Ein Neustart des Kindle entfernt das Modul aus dem Arbeitsspeicher. Das nächste Verbinden lädt es wieder.

Die Prüfungen und das Risiko stehen in [security.md](security.md). Andere Kindles: siehe [compatibility.md](compatibility.md).

**Tailnet-Namen:** tailscaled kann die DNS-Server auf dem Kindle nicht setzen, weil `/etc` schreibgeschützt ist. Mit `tun_dns=on` übernimmt das Paket das:

- Es trägt den Resolver von Tailscale, `100.100.100.100`, als ersten in `/var/run/resolv.conf` ein. Diese Datei liegt im Arbeitsspeicher. `/etc/resolv.conf` zeigt auf sie.
- Die DNS-Server des WLANs bleiben in der Datei. Sie antworten für Namen außerhalb des Tailnets.
- Es ergänzt die Domain deines Tailnets, zum Beispiel example.ts.net. So funktioniert auch ein kurzer Name wie bookserver.
- Verbindet sich der Kindle neu mit dem WLAN, schreibt der Kindle die Datei neu. Das Paket prüft die Datei alle 30 Sekunden und trägt den Resolver von Tailscale wieder ein.
- **Trennen** spielt die Datei des WLANs zurück.

**Den Modus prüfen:**

1. Öffne die App **Tailscale**.
2. Warte, bis der Zustand „Verbunden“ zeigt.
3. Lies die Zeile unter dem Zustand. „Modus: tun“ heißt TUN-Modus. „Modus: userspace“ heißt Userspace-Modus. Die Zeile „Netzwerkmodus“ zeigt dasselbe als „Jetzt in Gebrauch“.

**Tailscale Status** zeigt dieselbe Zeile.

**Upgrade von einer älteren Version:** Ein Upgrade behält `settings.txt`. Eine `settings.txt` aus einer Version vor 0.6.0 enthält die Zeile `mode=userspace`. Darum bleibt TUN aus. Um TUN einzuschalten, tippe auf den Knopf in der Zeile „Netzwerkmodus“ und dann auf **Automatisch (empfohlen)**. Oder ändere die Datei über USB:

1. Verbinde den Kindle per USB mit dem Computer.
2. Öffne `kindle-tailscale/settings.txt` mit einem Texteditor.
3. Ändere die Zeile `mode=userspace` in `mode=auto`.
4. Speichere die Datei.
5. Wirf den Kindle aus.
6. Tippe in der App auf **Trennen**.
7. Tippe auf **Verbinden**.

**Getestet:** Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 im TUN-Modus, ohne Proxy, antwortete ein Server im Tailnet unter seiner Tailscale-Adresse, unter seinem kurzen Namen und unter seinem vollen MagicDNS-Namen. Das Internet funktionierte ebenfalls. Eine Namensauflösung dauerte etwa 10 ms. Der KOReader-Proxy auf `127.0.0.1:1055` funktionierte weiter.

## Einstellungen: Erweitert

Tippe auf das Zahnrad oben rechts in der App. Die Einstellungen öffnen sich mit dem Abschnitt **Erweitert**. Er hat eine Einstellung: **TUN-Modul (tun.ko)**, die Einstellung `tun_module` in `settings.txt`. Darunter hat der Abschnitt **Hinweise** den Knopf **Hinweise wieder anzeigen**: Er zeigt geschlossene Hinweise wieder an, auch den zum Taildrop-Ordner (für jeden Ordner), und schließt die Einstellungen. `launch.sh hints-reset` macht dasselbe. Am Ende lädt **Neu laden** die Seite neu, ohne die App zu schließen (vom Computer: `kdev app reload kindle-tailscale` von kindle-devkit, oder `launch.sh app-reload`).

Die Zeile „Jetzt: …“ sagt in einfachen Worten, was der TUN-Modus auf diesem Kindle nutzt, zum Beispiel „TUN ist im Kernel eingebaut.“, „Das TUN-Modul des Pakets für diese Firmware ist geladen.“ oder „Kein TUN-Modul passt zu dieser Firmware. Proxy-Modus.“

| Auswahl | Einstellung | Was sie tut |
| --- | --- | --- |
| **Automatisch** | `tun_module=auto` | Das Modul des Pakets für diesen Kindle, oder eines von **Modul suchen** |
| **tun.ko nicht verwenden** | `tun_module=off` | Die App lädt nie ein Modul. Ohne eigenes TUN nutzt der Kindle den Proxy-Modus |
| **Eigenes tun.ko verwenden** | `tun_module=custom` | Nur deine eigene Datei, siehe unten |

Alle drei nutzen zuerst das eigene TUN des Kindle, wenn er eines hat. Eine Änderung wirkt beim nächsten Verbinden; läuft Tailscale, verbindet die App sofort neu. Ein schon geladenes Modul des Pakets, das die Einstellung nicht mehr erlaubt, wird entfernt (spätestens beim nächsten Neustart).

**Eigenes tun.ko verwenden:**

1. Kopiere dein `tun.ko` über USB auf den Kindle, zum Beispiel in den Ordner `kindle-tailscale`.
2. Tippe in den Einstellungen auf **Eigenes tun.ko verwenden** oder **tun.ko-Datei wählen …**.
3. Wähle den Ordner mit der Datei und tippe auf **Diesen Ordner wählen**. Die App prüft die `.ko`-Dateien darin. Die erste Prüfung liest die Module des Kindle und kann eine Minute dauern.
4. Tippe auf die Datei. Die App zeigt „Gebaut für: …“ (Kernel-Version und -Optionen der Datei) und „Dieser Kindle: …“.
5. Steht dort „Es passt zu diesem Kernel.“, tippe auf **Dieses Modul verwenden**.

Die App kopiert die Datei nach `/var/local/kindle-tailscale/kmod/custom/` und lädt sie beim nächsten Verbinden, nur in den Arbeitsspeicher. Sie nimmt nur ein Kernel-Modul für diesen Kindle, dessen Kernel-Version, Optionen und Funktions-Prüfsummen die dieses Kernels sind. Sonst sagt sie, warum, zum Beispiel „Nicht möglich: für einen anderen Kernel gebaut“. **Automatisch** schaltet zurück auf das Modul des Pakets; die kopierte Datei bleibt, bis du eine andere wählst.

## KOReader-Proxy

Im Modus `userspace` erreichen Programme das Tailnet nur über den Proxy. KOReader braucht die Proxy-Adresse `http://127.0.0.1:1055`. Die App kann sie für dich eintragen.

Im TUN-Modus braucht KOReader den Proxy nicht. Ein in KOReader eingetragener Proxy schadet nicht: Das Paket betreibt den Proxy in beiden Modi.

**Was sich ändert:** Das Paket ändert genau 2 Werte in der KOReader-Einstellungsdatei `koreader/settings.reader.lua`:

- `http_proxy` bekommt die Adresse aus der Einstellung `proxy`, standardmäßig `http://127.0.0.1:1055`.
- `http_proxy_enabled` bekommt den Wert `true`.

Alle anderen KOReader-Einstellungen bleiben, wie sie sind. Das Paket schreibt die Datei mit dem Programm luajit und dem Serializer von KOReader selbst. So hat die Datei das Format, das KOReader schreibt. Das Paket schreibt zuerst eine Zwischendatei und liest sie zur Prüfung wieder ein. Erst danach ersetzt es die Einstellungsdatei. Lässt sich die Datei nicht lesen, ändert das Paket sie nicht.

**Sicherung:** Vor jeder Änderung kopiert das Paket die Einstellungsdatei nach `kindle-tailscale/koreader-backup/` im USB-Speicher. Der Name trägt einen Zeitstempel, zum Beispiel `settings.reader.lua.20261209-143000`. Das Paket behält die 5 neuesten Kopien. Bei der ersten Änderung speichert es zusätzlich die 2 alten Werte in der Datei `proxy.prev` im selben Ordner.

> **Achtung:** Schließe KOReader, bevor du auf **An** oder **Aus** tippst. KOReader schreibt beim Schließen seine Einstellungen. Es würde die Änderung überschreiben. Läuft KOReader, zeigt die App „Schließe zuerst KOReader“ und ändert nichts.

**Proxy eintragen:**

1. Schließe KOReader.
2. Öffne die App **Tailscale**.
3. Tippe in der Zeile „Proxy in KOReader“ auf **An**.
4. Warte, bis das Meldungsfeld „KOReader nutzt den Proxy http://127.0.0.1:1055.“ zeigt.

**Rückgängig machen:**

1. Schließe KOReader.
2. Öffne die App **Tailscale**.
3. Tippe in der Zeile „Proxy in KOReader“ auf **Aus**.
4. Warte, bis das Meldungsfeld „Die alten Proxy-Einstellungen von KOReader sind zurück.“ zeigt.

Das Paket spielt die 2 Werte aus `proxy.prev` zurück und löscht danach diese Datei. Gab es einen Wert vorher nicht, entfernt das Paket ihn wieder.

Nutzt KOReader einen anderen Proxy, zeigt die Zeile „KOReader nutzt einen anderen Proxy“. Ein Tippen auf **An** ersetzt ihn. **Aus** spielt den anderen Proxy danach zurück.

**Von Hand:** Stelle in KOReader unter **Einstellungen → Netzwerk → HTTP-Proxy** die Adresse `http://127.0.0.1:1055` ein.

Über den Proxy funktionieren Adressen mit `http://`. Ob `https://` durch den Proxy geht, hängt von der KOReader-Version ab. Der Proxy des Pakets wurde mit KOReader v2026.07.1 getestet, siehe [compatibility.md](compatibility.md).

## Vom Tailnet abmelden

Die Zeile **Vom Tailnet abmelden** löscht die Anmeldung dieses Kindle. Danach ist eine neue Anmeldung nötig, etwa per QR-Code. Das Abmelden beendet auch ein offenes „Konto bestätigen“.

> **Achtung:** Die nächste Anmeldung legt den Besitzer fest. Wer sich anmeldet, wird Besitzer des Geräts. ACL-Tags fallen weg und müssen bei Bedarf neu vergeben werden. Der Geräteeintrag in der Tailscale-Verwaltung bleibt, bis du ihn dort entfernst.

1. Tippe in der App in der Zeile „Vom Tailnet abmelden“ auf **Abmelden**.
2. Lies das Fenster „Diesen Kindle abmelden?“.
3. Tippe auf **Abmelden**, um fortzufahren, oder auf **Abbrechen**.
4. Tippe danach auf **Verbinden**, um dich neu anzumelden.

So entfernst du ein ACL-Tag: Tailscale lässt das letzte Tag eines Geräts nur durch eine neue Anmeldung entfernen. Melde den Kindle hier ab und melde dich danach mit deinem Konto neu an.

## Schlüsselablauf

Ein Kindle ohne ACL-Tag gehört einem Benutzer. Seine Anmeldung läuft nach einer Frist ab (bei Tailscale standardmäßig 180 Tage). Danach ist eine neue Anmeldung nötig. Geräte mit Tag haben keinen Schlüsselablauf.

Hat der Kindle kein Tag, zeigt die App über dem großen Knopf einen gestrichelten Hinweis mit dem Ablaufdatum. Der Einrichtungs-Assistent zeigt ihn in Schritt 4.

1. Öffne die Tailscale-Verwaltung und dort *Machines*.
2. Öffne den Eintrag deines Kindle.
3. Wähle **Disable key expiry**.

Danach verschwindet der Hinweis in der App.

## Einstellungen

Die Einstellungen stehen in der Datei `kindle-tailscale/settings.txt` im USB-Speicher. 13 davon setzt die App: `lang`, `ssh`, `quick_actions`, `auto_update`, `update_auto`, `update_check`, `onboarding`, `hostname`, `mode`, `taildrop_dir`, `taildrop_note`, `tun_module` und `old_kernel`. Die anderen bearbeitest du am Computer mit einem Texteditor. Jede Zeile hat die Form `name=wert`. Zeilen mit `#` am Anfang sind Kommentare. Änderungen in der Datei wirken beim nächsten Verbinden.

| Name | Bedeutung | Standard | Erlaubte Werte |
| --- | --- | --- | --- |
| `hostname` | Name des Kindle im Tailnet. Dialog in der App, siehe „Gerätename“ oben. | `kindle` | Buchstaben, Ziffern, `-`. Kein `-` am Anfang oder Ende. Bis zu 63 Zeichen. |
| `mode` | Netzwerkmodus. `auto`: TUN, wenn möglich, sonst `userspace`. `tun`: wie `auto`, und der Bildschirm zeigt „TUN nicht verfügbar. Nutze Userspace-Modus.“, wenn TUN nicht möglich ist. `userspace`: Nur Programme mit Proxy-Einstellung erreichen das Tailnet. Dialog in der App, siehe „Netzwerkmodus“ oben. | `auto` | `auto`, `tun`, `userspace` |
| `tun_dns` | Nur im TUN-Modus. `on`: Tailnet-Namen wie bookserver funktionieren in jedem Programm. Das Paket trägt den Resolver von Tailscale als ersten in `/var/run/resolv.conf` ein. `off`: Das Paket ändert diese Datei nicht. | `on` | `on`, `off` |
| `proxy` | Adresse des lokalen Proxys. SOCKS5 und HTTP teilen sich den Port. | `127.0.0.1:1055` | `127.0.0.1:<port>` |
| `ssh` | Tailscale-SSH: Geräte im Tailnet dürfen eine root-Shell auf dem Kindle öffnen, wenn deine Tailnet-Regeln das erlauben. Schalter in der App. | `off` | `on`, `off` |
| `taildrop_dir` | Ordner für Taildrop-Dateien. Nur Dateien in `/mnt/us/documents` oder einem Ordner darin zeigt die Kindle-Bibliothek. Dialog in der App, siehe „Taildrop-Ordner“ unten. | `/mnt/us/taildrop`; Installationen vor 0.8.0 behalten `/mnt/us/documents` | Pfad unter `/mnt/us`; Leerzeichen und Umlaute sind erlaubt; nicht `\ : * ? " < > |`, kein Ordnername, der mit `.` oder Leerzeichen beginnt oder endet, kein `..`; er muss auch über Links in `/mnt/us` bleiben |
| `taildrop_note` | Der Hinweis zum Taildrop-Ordner von Installationen vor 0.8.0. `done`, nachdem du ihn geschlossen oder einen Ordner gewählt hast. `again` nach **Hinweise wieder anzeigen**: Der Hinweis erscheint für jeden Ordner. | `show` | `show`, `done`, `again` |
| `tun_module` | Welches TUN-Modul das Paket für den TUN-Modus laden darf, wenn der Kindle kein eigenes TUN hat. `auto`: das Modul des Pakets oder eines von **Modul suchen**. `custom`: nur deine eigene Datei, in den Einstellungen gewählt. `off`: keines. Dialog in der App, siehe „Einstellungen: Erweitert“ oben. | `auto` | `auto`, `custom`, `off` |
| `old_kernel` | Nur auf Linux 3.0 und 3.1 (Paperwhite 2 und 3, Kindle 7. Gen., Voyage, Oasis 1): experimentell. `ask`: Tailscale startet nicht; die App zeigt einen Hinweis mit **Trotzdem verwenden …**. `allow`: du hast es erlaubt (in der App, oder mit `launch.sh allow-old-kernel`). | `ask` | `ask`, `allow` |
| `kmod_url` | Ordner der Modul-Liste `kmod-index.json` für **Modul suchen**. Leer: das GitHub-Release der installierten Version. | leer | leer, `https://…` oder `file:///…` (zum Beispiel eine Liste im USB-Speicher) |
| `no_logs` | `on`: tailscaled schickt keine Logs an Tailscale. Der Tailscale-Support kann dann nicht helfen. | `off` | `on`, `off` |
| `lang` | Sprache der App und der Meldungen. `auto` folgt der Sprache des Kindle. Dialog in der App. | `auto` | `auto` oder der Name einer Sprachdatei in `package/i18n/`, zum Beispiel `en`, `de` |
| `quick_actions` | Einzelne Einträge in der Bibliothek. `on`: alle 7. `off`: keiner, nur der Eintrag **Tailscale**. Oder eine Liste, zum Beispiel `start,stop`. Dialog in der App. | `off` | `on`, `off` oder eine Liste aus `start`, `stop`, `status`, `taildrop`, `update`, `autostart-on`, `autostart-off`, durch Kommas getrennt |
| `auto_update` | Automatisches Update der Tailscale-Programme, höchstens einmal pro Woche, nach einem Verbinden. Schalter im Versionen-Dialog. | `weekly` | `weekly`, `off` |
| `onboarding` | `new`: Der Einrichtungs-Assistent öffnet sich beim Start der App. Die App setzt `done`, wenn du den Assistenten beendest oder schließt. Diese Zeile steht nicht in der Vorlage, die App fügt sie hinzu. | `new` | `new`, `done` |
| `update_auto` | Updates der App selbst, siehe „App-Updates“ oben. `off`: keine Prüfung im Hintergrund. `check`: prüfen und anzeigen. `install`: prüfen und von selbst installieren. | `check` | `off`, `check`, `install` |
| `update_check` | Wie oft die App nach einem Update von sich selbst schaut. | `weekly` | `daily`, `weekly`, `monthly` |
| `update_url` | Eine andere Update-Quelle für die App: die `manifest.v2.json` eines KPM-Repositorys. Leer: die Releases von kindle-tailscale auf GitHub. | leer | leer, `https://…/manifest.v2.json` oder `file:///…/manifest.v2.json` |
| `extra_up_args` | Weitere Schalter für `tailscale up`, zum Beispiel `--accept-routes` | leer | Buchstaben, Ziffern, `= . _ , : / -` und Leerzeichen |

Ein ungültiger Wert wird nicht benutzt. Das Paket nimmt den Standard und schreibt eine Zeile ins Log. **Tailscale Start** meldet den Wert zusätzlich am Bildschirm.

## Taildrop

Mit Taildrop schickst du Dateien von anderen Geräten im Tailnet an den Kindle.

> **Achtung:** Taildrop geht nicht auf einem Kindle mit ACL-Tag. Siehe „Taildrop und ACL-Tags“ unten.

1. Öffne am Kindle die App **Tailscale**.
2. Tippe in der Zeile „Taildrop“ auf **Abholen**. Die Zeile zeigt „Warte auf Dateien. Schicke sie jetzt von deinem anderen Gerät.“
3. Schicke die Datei am Handy oder Computer per Taildrop an den Kindle.
4. Warte, bis das Meldungsfeld „Dateien empfangen in /mnt/us/taildrop.“ zeigt. Bei einem Ordner in `documents/` zeigt es „Dateien empfangen. Die Bibliothek aktualisiert sich gleich.“

Die Datei liegt danach im Ordner aus `taildrop_dir`, siehe „Taildrop-Ordner“ unten. Dateien, die du vor dem Tippen auf **Abholen** geschickt hast, kommen ebenfalls an. Gibt es schon eine Datei mit demselben Namen, bekommt die neue Datei einen geänderten Namen.

Die App wartet bis zu 5 Minuten. Kommt in dieser Zeit keine Datei, zeigt das Meldungsfeld „Keine Dateien vorhanden.“ Willst du früher aufhören, tippe in der Zeile „Taildrop“ auf **Abbrechen**. Das Meldungsfeld zeigt dann „Das Warten auf Dateien wurde abgebrochen.“

Mit Quick Actions geht es auch ohne App: Tippe auf **Tailscale Taildrop**. Auch das wartet bis zu 5 Minuten, lässt sich aber nicht abbrechen.

### Taildrop-Ordner

Die Zeile „Zielordner“ zeigt, wohin empfangene Dateien kommen.

- **Neue Installationen:** `/mnt/us/taildrop`, im USB-Speicher neben `documents`. Die Kindle-Bibliothek zeigt Dateien dort nicht. KOReader findet sie mit seinem Dateibrowser.
- **Installationen vor 0.8.0:** behalten `/mnt/us/documents`, wo die Bibliothek die Dateien zeigt. Die App zeigt einmal einen Hinweis. **Ordner wählen …** öffnet den Ordner-Dialog mit `/mnt/us/taildrop` eingetragen; das × schließt den Hinweis und behält `documents`. Dateien, die schon da sind, bleiben, wo sie sind.

**Einen Ordner wählen:**

1. Tippe in der Zeile „Zielordner“ auf **Ändern**.
2. Tippe den Pfad in das Textfeld, zum Beispiel `/mnt/us/documents/Taildrop`. Oder tippe auf **Ordner wählen …**: Die Ordnerliste zeigt die Ordner des USB-Speichers. Tippe auf einen Ordner, um ihn zu öffnen, auf **Eine Ebene nach oben**, um zurückzugehen, und auf **Diesen Ordner wählen**, um ihn zu nehmen. Der Dialog „Ordner für Taildrop“ zeigt dann den Pfad. **Neuer Ordner** legt einen Ordner im gezeigten an, **Umbenennen** gibt dem gezeigten Ordner einen anderen Namen (nicht für `/mnt/us` und die Ordner des Systems wie `documents`). Ein Name hat höchstens 40 Zeichen; der Zähler unter dem Feld zeigt, wie viele.
3. Tippe auf **Speichern**.

Der Ordner muss unter `/mnt/us` liegen. Leerzeichen und Umlaute sind erlaubt, zum Beispiel `/mnt/us/Hörbücher/Kinder 2`. Nicht erlaubt sind `\ : * ? " < > |`, ein Ordnername, der mit einem Punkt oder Leerzeichen beginnt oder endet, und ein Link, der aus `/mnt/us` hinausführt; der Dialog zeigt dann einen Hinweis und speichert nichts. Der Ordner muss noch nicht existieren: Taildrop legt ihn mit der ersten Datei an. Die Bibliothek liest ihren Inhalt nach Taildrop nur neu ein, wenn der Ordner `/mnt/us/documents` ist oder darin liegt.

### Taildrop und ACL-Tags

Tailscale schickt Dateien nur zwischen Geräten desselben Benutzers. Ein Gerät mit ACL-Tag, zum Beispiel `tag:kindle`, gehört keinem Benutzer. Darum geht Taildrop auf einem Kindle mit Tag nicht. Auf einem Kindle Paperwhite 4 mit dem Tag `tag:kindle` scheiterte `tailscale file cp` von einem Computer mit „cannot send files: peer is owned by a different user“.

Mit Tag zeigt die Zeile „Taildrop“ „Nicht möglich: Dieser Kindle hat ein ACL-Tag. Tailscale schickt Dateien nur zwischen Geräten eines Benutzers.“ Der Knopf **Abholen** reagiert nicht. **Tailscale Taildrop** meldet „Taildrop geht nicht auf einem Kindle mit ACL-Tag.“

Du musst wählen:

- **Mit Tag:** Die Tailnet-Regeln begrenzen, was der Kindle erreicht, zum Beispiel nur deinen Bücher-Server. Taildrop geht nicht. [tailnet-admins.md](tailnet-admins.md) empfiehlt das.
- **Ohne Tag:** Taildrop geht. Der Kindle gehört deinem Benutzer und bekommt deine Rechte im Tailnet. Er erreicht jedes Gerät, das du erreichst.

**Tag entfernen:** Melde den Kindle neu als dein Benutzer an. Der Kindle kommt dann als neues Gerät ohne Tag ins Tailnet.

> **Achtung:** Schritt 3 löscht die Anmeldung und das Update-Log des Kindle. Speichere vor Schritt 4 keinen Auth-Key mit Tag als `kindle-tailscale/auth.key`. Sonst bekommt der Kindle das Tag wieder.

1. Tippe in der App auf **Trennen**.
2. Entferne den Kindle in der Tailscale-Verwaltung unter *Machines*.
3. Lösche per SSH den Ordner `/var/local/tailscale`.
4. Tippe in der App auf **Verbinden**.
5. Scanne den QR-Code mit dem Handy.
6. Melde dich mit deinem Benutzer bei Tailscale an.

## Autostart

Standardmäßig startet Tailscale nur, wenn du in der App auf **Verbinden** tippst.

> **Achtung:** Der Autostart schreibt eine Datei in den Systembereich des Kindle: `/etc/upstart/kindle-tailscale.conf`. KindleModding rät Paketen davon ab, weil ein Fehler dort den Start des Kindle stören kann. Das Paket hält die Datei deshalb minimal und baut einen Notschalter ein. Schalte den Autostart nur ein, wenn du die Rettungswege unten kennst.

**Einschalten:**

1. Öffne die App **Tailscale**.
2. Tippe in der Zeile „Autostart“ auf **An**. Der Text darunter ändert sich zu „Schreibt in den Systembereich. Zum Bestätigen noch einmal auf An tippen.“
3. Tippe innerhalb von 10 Sekunden noch einmal auf **An**.

Nach dem nächsten Neustart startet Tailscale von selbst und verbindet sich, sobald WLAN da ist. Mit Quick Actions geht auch **Tailscale Autostart on**. **Autostart einschalten** in Schritt 9 des Einrichtungs-Assistenten geht ebenfalls und verlangt ein zweites Tippen. Die Quick Action fragt nicht nach.

**Ausschalten:** Tippe in der Zeile „Autostart“ auf **Aus**, oder tippe auf **Tailscale Autostart off**. Die Datei im Systembereich wird gelöscht.

**Notschalter:** Lege im USB-Speicher im Ordner `kindle-tailscale` eine leere Datei namens `NO_AUTOSTART` an. Dann startet Tailscale beim Booten nicht, auch wenn der Autostart an ist. Weitere Rettungswege stehen in [troubleshooting.md](troubleshooting.md).

**Neustart der Oberfläche:** Der Kindle führt den Autostart auch aus, wenn seine Oberfläche neu startet (**Oberfläche neu starten** von kindle-devkit, sein UI-Wächter nach einem weißen Bildschirm). Ist Tailscale dann schon verbunden (oder verbindet sich gerade), läuft es ohne Unterbrechung weiter; nur ein gestopptes oder hängendes tailscaled wird neu gestartet.

**Akku:** Mit Autostart läuft tailscaled dauerhaft im Hintergrund. Wenn der Bildschirm aus ist, schaltet der Kindle das WLAN ab. tailscaled verbindet sich danach von selbst neu. Der Mehrverbrauch ist klein, aber messbar.

## Nach einem Firmware-Update oder Werksreset

- **Firmware-Update:** Ein Update kann den Jailbreak entfernen. Dann laufen keine Scriptlets mehr, also auch die App nicht. Die Anmeldung in `/var/local/tailscale` bleibt meist erhalten. Fehlt nach dem Update nur die App, tippe auf den Eintrag **Tailscale**. Er registriert die App-Seite bei jedem Öffnen neu.
- **Werksreset:** Ein Reset löscht `/var/local` und damit die Anmeldung und die App-Seite. Danach meldet sich der Kindle als neues Gerät an. Entferne das alte Gerät in der Tailscale-Verwaltung.

## Entfernen

> **Achtung:** Schließe KOReader vor dem Entfernen. Hat die App den Proxy in KOReader eingetragen, stellt das Entfernen die alten KOReader-Werte wieder her, aber nur bei geschlossenem KOReader. Ist KOReader offen, behält KOReader den Proxy, und ohne Tailscale antwortet unter dieser Adresse nichts. Mach den Proxy dann von Hand rückgängig, siehe „KOReader-Proxy“ oben.

1. Schließe KOReader.
2. Öffne die App **Tailscale**.
3. Tippe in der Zeile „Proxy in KOReader“ auf **Aus**.
4. Tippe `;kpm uninstall kindle-tailscale` in die Suchleiste der Startseite.

- **Danach weg:** der Eintrag **Tailscale**, die Quick Actions, die App-Seite und ihre Registrierung, die Tailscale-Programme in `kindle-tailscale/bin`, die Autostart-Datei.
- **Danach noch da:** `settings.txt`, die Ordner `kindle-tailscale/versions` und `kindle-tailscale/koreader-backup` im USB-Speicher sowie die Anmeldung und das Update-Log in `/var/local/tailscale`. Eine neue Installation braucht deshalb keine neue Anmeldung.

Den Platz der gespeicherten Versionen gibst du so frei: Lösche den Ordner `kindle-tailscale/versions` über USB.

Die Anmeldung löschst du so: Lösche per SSH den Ordner `/var/local/tailscale` und entferne den Kindle in der Tailscale-Verwaltung.

## Über diese App

Tippe am Fuß der App auf **Über**. Der Dialog „Über diese App“ zeigt:

- die Version des Pakets, zum Beispiel „kindle-tailscale 0.7.0“
- den Hinweis, dass dies eine inoffizielle App ist, die nicht von Tailscale Inc. oder Amazon stammt und von ihnen weder empfohlen noch unterstützt wird
- die Marken von Tailscale Inc. und Amazon und dass Tailscale das Protokoll WireGuard® nutzt („WireGuard“ ist eine eingetragene Marke von Jason A. Donenfeld)
- die Lizenz der App: MIT
- eine kurze Liste der Teile von Dritten: die Tailscale-Programme (BSD-3-Clause, heruntergeladen, nicht im Paket), `tun.ko` (GPL-2.0), qrcode-generator (MIT) und tailscale_kual (MIT)
- wo die vollen Texte stehen
- Links im Text selbst: **MIT-Lizenz** und **LICENSE** öffnen `LICENSE`, **Änderungen** öffnet `CHANGELOG.md`, **Teile von Dritten** und **THIRD_PARTY.md** öffnen `THIRD_PARTY.md`, **NOTICE.md** öffnet `NOTICE.md`, jeweils auf GitHub (fett und unterstrichen; dieselbe Frage wie bei den Links darunter)
- Links zum Quellcode auf GitHub, zur README, zu diesem Benutzerhandbuch, zur Fehlerbehebung und zur Geräteliste, in der Sprache der App. Ein Link fragt zuerst („Im Browser öffnen?“) und öffnet die Seite dann im Browser des Kindle; dafür braucht es WLAN. Zurück zur App: den Browser schließen.

**Schließen** schließt den Dialog. Die vollen Texte stehen in den Dateien `LICENSE`, `NOTICE.md` und `THIRD_PARTY.md`. Sie liegen im Paketordner `kmc/kpm/packages/kindle-tailscale/` im USB-Speicher und im Repository. Der Lizenztext von `tun.ko` ist `kmod/LICENSE-GPL-2.0` im Paketordner.
