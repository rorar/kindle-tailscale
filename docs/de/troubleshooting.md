# Fehlerbehebung

**Für wen:** Etwas funktioniert nicht wie erwartet.
**Was du danach kannst:** Du findest die Ursache und behebst sie, oder du schreibst einen Fehlerbericht ohne geheime Daten.

## Symptome und Lösungen

| Symptom | Ursache | Lösung |
| --- | --- | --- |
| Der Eintrag **Tailscale** fehlt in der Bibliothek. | Der Kindle hat den Ordner `documents` noch nicht neu eingelesen. | Wechsle zur Startseite und zurück. Hilft das nicht: Kindle per USB verbinden und wieder auswerfen. |
| Die App zeigt „Keine Verbindung zur App.“ | Der App-Server wurde gestoppt, etwa weil die App nicht mehr vorne war (Tailscale bleibt verbunden). Seit Bausatz 3.2 stoppt er nicht mehr, solange die App offen ist, und startet von selbst neu, wenn er endet; vorher lief die Sitzung nach 30 Minuten ab. | Tippe auf **Neu laden**: Das öffnet die App erneut und startet den Server. Hilft das nicht: Schließe die App und öffne den Eintrag **Tailscale** erneut. |
| Der Einrichtungs-Assistent öffnet sich bei jedem Start der App. | Der Assistent öffnet sich, bis du ihn beendest oder schließt. | Tippe in Schritt 9 auf **Fertig** oder in Schritt 1 auf **Schließen**. |
| Die Quick Actions erscheinen nicht in der Bibliothek. | Die Bibliothek liest den Ordner `documents` erst nach 1 bis 2 Minuten neu ein. | Warte 2 Minuten. Prüfe in der App, dass der Knopf in der Zeile „Quick Actions“ nicht **Aus** zeigt. |
| Der QR-Code lässt sich nicht scannen. | Die Kamera erkennt den Code nicht, etwa wegen Spiegelung oder zu wenig Licht. | Tippe die Adresse unter dem QR-Code am Handy oder Computer ab, ohne die Lücken, oder nimm **Kurzlink für dieses WLAN …** (siehe „Anmelden ohne Kamera“ in [user-guide.md](user-guide.md)). Er steht auch in `kindle-tailscale/login-url.txt`. |
| Der Kurzlink öffnet sich nicht. | Der Computer ist in einem anderen WLAN oder Subnetz (Gästenetz, mobile Daten), der Link ist abgelaufen oder benutzt, der Kindle hat das WLAN gewechselt, oder der Pfad ist nicht `/tslogin` („Not found“). | Nimm ein Gerät im selben WLAN wie der Kindle und tippe auf **Neuer Kurzlink**. Die Karte am Kindle sagt, warum der alte Link endete. |
| „Ist das dein Tailscale-Konto?“ zeigt ein Konto, das nicht deins ist. | Jemand anderes im WLAN hat den Anmelde-Link des Kurzlinks zuerst benutzt. | Tippe auf **Nein, abmelden**. Der Kindle war nicht verbunden. Melde dich neu an, am besten per QR-Code oder abgetippter Adresse. |
| Ein Knopf in der App ist gestrichelt und reagiert nicht. | Eine Aktion läuft noch, Tailscale ist nicht verbunden (**Abholen**), der Kindle hat ein ACL-Tag (**Abholen**), die Programme fehlen (**Verbinden**), oder der Kernel ist zu alt (**Versionen**). | Warte, bis die Aktion fertig ist. Verbinde zuerst. Oder installiere die Programme, siehe die Zeile „Tailscale-Programme fehlen“. |
| Die App zeigt lange „Der QR-Code wird erstellt. Das dauert etwa 10 Sekunden …“. | Der Kindle holt den Anmelde-Link von Tailscale und wartet bis zu 20 Sekunden darauf. Bei langsamem WLAN dauert das länger. Die App zeigt diesen Text bei jedem Verbinden, bis sie einen Link hat oder „Verbunden“ zeigt, auch wenn der Kindle schon angemeldet ist. | Bildschirm anlassen und warten. Zeigt das Meldungsfeld „Kein Anmelde-Link. WLAN prüfen, dann erneut Start.“, prüfe das WLAN und tippe erneut auf **Verbinden**. |
| Taildrop: „Nicht möglich: Dieser Kindle hat ein ACL-Tag.“ | Tailscale schickt Dateien nur zwischen Geräten eines Benutzers. Ein Kindle mit ACL-Tag, zum Beispiel `tag:kindle`, gehört keinem Benutzer. | Mit dem Tag ist keine Lösung möglich. Für Taildrop meldest du den Kindle ohne Tag neu an. Der Kindle bekommt dann die Rechte deines Benutzers. Siehe „Taildrop und ACL-Tags“ in [user-guide.md](user-guide.md). |
| Taildrop: „Keine Dateien vorhanden.“ | Innerhalb von 5 Minuten kam keine Datei an. Oder die Datei ging an ein anderes Gerät. | Tippe auf **Abholen**. Schicke die Datei danach erneut. Wähle den Kindle mit seinem Gerätenamen als Ziel. |
| Der Dialog „Gerätename“ zeigt „Nur Buchstaben, Ziffern und „-“. Der Name darf nicht mit „-“ beginnen oder enden.“ | Der Name enthält ein Leerzeichen, einen Punkt, „_“ oder einen Buchstaben wie „ä“. Oder er beginnt oder endet mit „-“. | Nimm nur die Buchstaben a bis z und A bis Z, Ziffern und „-“ im Inneren des Namens, zum Beispiel kindle-anna. |
| „Einstellung hostname ist ungültig. Nutze Standard: kindle“ | Die Zeile `hostname` in `settings.txt` verletzt die Regeln für den Gerätenamen. | Setze den Namen in der App, in der Zeile „Gerätename“. Oder korrigiere die Zeile in `settings.txt`, zum Beispiel `hostname=kindle-anna`. |
| Dateien von Taildrop erscheinen nicht in der Bibliothek. | Seit 0.8.0 empfangen neue Installationen nach `/mnt/us/taildrop`. Die Kindle-Bibliothek zeigt nur Dateien in `/mnt/us/documents`. | Öffne die Dateien mit KOReader, oder tippe in der App in der Zeile „Zielordner“ auf **Ändern** und wähle `/mnt/us/documents` oder einen Ordner darin. |
| Der Ordner-Dialog sagt „Nicht möglich: Der Ordner muss unter /mnt/us liegen …“. | Der Pfad hat eines von `\ : * ? " < > |`, einen Ordnernamen, der mit einem Punkt oder Leerzeichen beginnt oder endet, oder er liegt nicht unter `/mnt/us` (auch über einen Link). Leerzeichen und Umlaute sind seit 0.9.1 erlaubt. | Wähle einen Ordner mit **Ordner wählen …** oder benenne ihn dort um. |
| „Eine andere Aktion läuft noch.“ | Die App führt immer nur eine Aktion aus. | Warte, bis das Meldungsfeld das Ergebnis zeigt. Tippe dann erneut. |
| „Tailscale-Programme fehlen“ | Der Download bei der Installation ist gescheitert. | Tippe in der App auf **Versionen** und dann auf „Auf … aktualisieren“. Im Einrichtungs-Assistenten geht auch **Aktualisieren** in Schritt 3. Ohne WLAN: siehe „Versionen und Updates“ in [user-guide.md](user-guide.md). |
| Der Versionen-Dialog zeigt keinen Knopf „Auf … aktualisieren“. | Die neueste Version ist schon installiert. Oder es gibt kein WLAN, und die Liste der Versionen ist leer. | Zeigt der Dialog „Das ist die neueste Version.“, ist nichts zu tun. Ohne WLAN: WLAN einschalten, oder den Weg „Ohne WLAN“ in [user-guide.md](user-guide.md) nehmen. |
| „Download fehlgeschlagen. WLAN prüfen.“ | Kein WLAN, oder pkgs.tailscale.com ist nicht erreichbar. | WLAN einschalten, Bildschirm anlassen, erneut versuchen. Sonst den Offline-Weg nehmen. |
| „Prüfsumme falsch“ | Die Datei ist beschädigt oder nicht die erwartete Version. | Datei löschen und neu laden. Das Paket hat nichts verändert. |
| „Zu wenig freier Speicher“ | Weniger als 170 MB frei im USB-Speicher. | Bücher oder alte Dateien löschen. |
| „Tailscale 1.x.y lief nicht. Zurück auf“ eine ältere Version | Die neuen Programme starteten nicht, oder die neue Version erreichte „Verbunden“ nicht innerhalb von 45 Sekunden. Das Paket hat die Version davor zurückgespielt. Das passiert auch beim automatischen Update. Dann steht die Meldung nur im Update-Log. | Nichts zu tun. Tailscale läuft mit der alten Version. Sieh dir das Update-Log unten im Versionen-Dialog an. Versuche das Update später erneut. |
| „Tailscale 1.x.y lief nicht, und keine ältere Version ist gespeichert.“ | Wie oben, aber es gab keine gespeicherte Version zum Zurückgehen. | Öffne den Versionen-Dialog. Tippe auf „Auf … aktualisieren“ oder auf eine Version mit „Download etwa 33 MB“. |
| „Das automatische Update ist pausiert, damit diese Version bleibt.“ | Du bist zu einer älteren Version zurückgegangen. Das Paket hat `auto_update=off` gesetzt, damit die wöchentliche Prüfung deine Wahl nicht rückgängig macht. | Nichts zu tun. Für neue Updates tippst du im Versionen-Dialog auf **Wöchentlich**. |
| „Ein Update läuft bereits.“ | Ein Update aus der App, aus **Tailscale Update** oder aus dem automatischen Update läuft noch. | Warte, bis das Update fertig ist. Sieh dir das Update-Log im Versionen-Dialog an. Versuche es dann erneut. |
| „Schließe zuerst KOReader“ | KOReader läuft. KOReader schreibt beim Schließen seine Einstellungen. Es würde die Änderung überschreiben. | Schließe KOReader. Tippe danach in der Zeile „Proxy in KOReader“ erneut auf **An** oder **Aus**. |
| „Die KOReader-Einstellungen ließen sich nicht ändern. Nichts wurde geändert.“ | Das Paket kann `koreader/settings.reader.lua` nicht lesen, der KOReader-Serializer `frontend/dump.lua` fehlt, oder die Prüfung der neuen Datei ist gescheitert. | Öffne KOReader und schließe es wieder, damit KOReader seine Einstellungsdatei neu schreibt. Versuche es danach erneut. Der Grund steht in `/tmp/kindle-tailscale/kindle-tailscale.log`, in einer Zeile, die mit „koreader-proxy:“ beginnt. |
| „Die KOReader-Einstellungen ließen sich nicht sichern. Nichts wurde geändert.“ | Das Paket kann nicht in `kindle-tailscale/koreader-backup/` schreiben, zum Beispiel weil der USB-Speicher voll ist. | Bücher oder alte Dateien löschen. Danach erneut versuchen. |
| „Es gibt keine alten KOReader-Werte zum Zurückspielen.“ | Die Datei `proxy.prev` fehlt. Das Paket hat den Proxy nicht eingetragen, oder es hat die alten Werte schon zurückgespielt. | Ändere den Proxy in KOReader von Hand, unter **Einstellungen → Netzwerk → HTTP-Proxy**. |
| Schritt 6 des Einrichtungs-Assistenten zeigt „Der Server antwortet nicht“. | Tailscale ist nicht verbunden. Der Schritt zeigt dann auch „Erst verbinden (Schritt Anmelden).“ | Geh zurück zu Schritt 4 und tippe auf **Verbinden**. |
| Schritt 6 des Einrichtungs-Assistenten zeigt „Der Server antwortet nicht“. | Deine Tailnet-Regeln erlauben dem Kindle den Server oder dessen Port nicht. | Tailnet-Regeln prüfen, siehe [tailnet-admins.md](tailnet-admins.md). |
| Schritt 6 des Einrichtungs-Assistenten zeigt „Der Server antwortet nicht“. | Die Adresse ist falsch, zum Beispiel `http` statt `https`, ein falscher Port oder ein falscher Gerätename. „HTTP 000“ heißt: keine Antwort innerhalb von 15 Sekunden. | Nimm dieselbe Adresse wie an einem Computer im Tailnet, mit Port. Nimm den MagicDNS-Namen oder die `100.`-Adresse des Servers. |
| Ein Text in der App oder eine Meldung am Bildschirm ist englisch, obwohl eine andere Sprache eingestellt ist. | Der Sprachdatei fehlt der Text für diese Meldung. Dann zeigen App und Skripte den englischen Text. | Ergänze die fehlende Zeile in der Sprachdatei, siehe „Sprachen“ in [development.md](development.md). `tests/check-i18n.sh` listet die fehlenden Zeilen. |
| „Experimentell: Dieser Kindle hat Linux 3.0. …“, und **Verbinden** reagiert nicht | Linux 3.0 (Paperwhite 2 und 3, Kindle 7. Gen., Voyage, Oasis 1) liegt unter 3.2, dem Minimum von Go. Tailscale startet erst, wenn du es erlaubst. | Tippe in der App auf **Trotzdem verwenden …** und dann auf **Erlauben**. Oder führe `/var/local/kmc/bin/kpm launch kindle-tailscale allow-old-kernel` aus. Im Emulator lief es mit echter Anmeldung 12 Minuten, auf einem echten Gerät nicht geprüft; siehe [compatibility.md](compatibility.md). |
| „Dieser Kindle hat Linux 2.6 – Tailscale braucht mindestens 3.2.“ | Linux älter als 3.0 (Kindle Touch, Paperwhite 1). | Keine Lösung möglich. |
| Eine Quick-Action-Kachel wie **Tailscale Start** wird nicht fertig: Der Text oben bleibt, die Bibliothek kommt nicht zurück. | Bis 0.8.0: Im TUN-Modus hielt der DNS-Wächter die Ausgabe der Kachel offen, solange er lief. | Auf 0.9.0 aktualisieren. Der Wächter startet jetzt losgelöst von der Kachel. |
| Die Einstellungen zeigen „Kein TUN-Modul passt zu dieser Firmware. Proxy-Modus.“ | Der Kernel hat kein TUN, und kein Modul des Pakets (oder von **Modul suchen**) hat Kernel-Version, -Optionen und Funktions-Prüfsummen dieses Kernels. | Tippe im Hinweis auf **Modul suchen**, oder erstelle einen Geräte-Bericht, siehe [compatibility.md](compatibility.md). Mit eigenem `tun.ko`: unter **Einstellungen > Erweitert** wählen. |
| **Dieses Modul verwenden** sagt „Nicht möglich: für einen anderen Kernel gebaut“ oder „… die Prüfsummen der Kernel-Funktionen sind anders“. | Die Datei ist für einen anderen Kernel oder einen anderen Build dieses Kernels gebaut. Der Kernel würde sie ablehnen. | Baue `tun.ko` aus dem GPL-Quellcode genau deiner Firmware, siehe [development.md](development.md). |
| „Module sind ausgeschaltet (Einstellungen > Erweitert: tun.ko nicht verwenden).“ | `tun_module=off`. | Wähle **Automatisch** unter **Einstellungen > Erweitert**. |
| „Dieser Kindle hat TUN schon selbst. Es wird kein Modul gebraucht oder heruntergeladen.“ | Der Kernel hat TUN, oder das System hat ein eigenes TUN-Modul. **Modul suchen** lädt dann nichts. | Nichts nötig. Wähle **Automatisch** oder **TUN** als Netzwerkmodus. |
| Nach einem Jailbreak mit jb.sh 2.6.0 über SSH geht KPM nicht, oder Pakete installieren sich nicht. | Eine Anmeldung über SSH kann `umask 077` haben. jb.sh legte `/var/local/kmc` dann mit den Rechten 700 an (im Emulator gesehen). | jb.sh mit `umask 022` ausführen, oder die Rechte von `/var/local/kmc` korrigieren. |
| „Programme im USB-Speicher können nicht laufen“ | Der Hotfix des Jailbreaks fehlt. | Den Jailbreak nach Anleitung vollständig einrichten. |
| Der Anmelde-Link funktioniert nicht mehr. | Links gelten nur einmal und laufen ab. | Tippe in der App auf **Trennen** und danach auf **Verbinden**. Die App zeigt einen neuen QR-Code. |
| Die App zeigt „Wartet auf Freigabe“. | Dein Tailnet verlangt, dass ein Verwalter neue Geräte freigibt. | Gib den Kindle in der Tailscale-Verwaltung unter *Machines* frei. |
| „Auth-Key wurde nicht angenommen.“ | Der Key ist abgelaufen, schon benutzt oder falsch kopiert. | Neuen Key erzeugen, als `kindle-tailscale/auth.key` speichern. Tippe in der App auf **Trennen** und danach auf **Verbinden**. |
| „Noch nicht verbunden“ | Kein WLAN, oder die Verbindung braucht länger. | Bildschirm anlassen, 1 Minute warten, den Zustand in der App ansehen. |
| KOReader erreicht den Server nicht. | Der Proxy ist in KOReader nicht eingestellt, oder deine Tailnet-Regeln sperren den Port. | Stelle in der App „Proxy in KOReader“ auf **An**. Tailnet-Regeln prüfen, siehe [tailnet-admins.md](tailnet-admins.md). |
| Die Verbindung bricht ab, wenn der Bildschirm ausgeht. | Der Kindle schaltet im Standby das WLAN ab. | Normal. Nach dem Aufwecken verbindet sich Tailscale neu. |
| Ein anderes Tailscale-Programm läuft nicht mehr. | Nur ein tailscaled kann laufen. **Verbinden** und **Tailscale Start** beenden andere. | Siehe [migration.md](migration.md). |
| SSH über Tailscale geht nicht. | `ssh` ist `off`, oder deine Tailnet-Regeln erlauben es nicht. | Stelle in der App „Tailscale-SSH“ auf **An**, oder setze `ssh=on` in `settings.txt`. Regeln prüfen. |
| Die App zeigt „Modus: userspace“, obwohl `mode=auto` gesetzt ist. | Der Kernel hat kein TUN, und kein Modul passt zu diesem Kernel. Oder das Modul hat nicht geladen. Dann steht in `/tmp/kindle-tailscale/kindle-tailscale.log` eine Zeile mit „tun.ko checksum wrong“, „does not fit this kernel“ oder „insmod failed“ mit der Meldung des Kernels. Oder **Einstellungen > Erweitert** steht auf „tun.ko nicht verwenden“. Die Einstellungen sagen es in der Zeile „Jetzt: …“. | Tailscale funktioniert, aber nur Programme mit Proxy-Einstellung erreichen das Tailnet. Die App zeigt einen Hinweis: Tippe auf **Modul suchen**, oder auf **Geräte-Bericht erstellen** und schicke den Bericht als Issue, siehe „Dein Kindle hat kein TUN und kein mitgeliefertes Modul“ in [compatibility.md](compatibility.md). |
| **Modul suchen** meldet „Die Modul-Liste konnte nicht von … geladen werden“. | Kein WLAN, oder die Adresse hat keine Liste: Das GitHub-Projekt ist noch nicht öffentlich, oder das Release dieser Version hat keine `kmod-index.json` (HTTP 404 oder 401). | Prüfe das WLAN. Sonst erstelle einen Geräte-Bericht. Mit einer Liste im USB-Speicher setze `kmod_url=file:///mnt/us/<Ordner>`. |
| „Das geladene Modul hat eine falsche Größe oder Prüfsumme.“ | Der Download war kaputt oder verändert. Nichts wurde gespeichert oder geladen. | Tippe erneut auf **Modul suchen**. Bleibt es, eröffne ein Issue. |
| Tailnet-Namen, zum Beispiel bookserver, lösen sich in anderen Programmen nicht auf. | Der Modus ist `userspace`. Oder `tun_dns` ist `off`. Oder der Kindle hat sich neu mit dem WLAN verbunden und seine DNS-Datei neu geschrieben. | Prüfe den Modus in der App. Setze `tun_dns=on` und tippe dann auf **Trennen** und **Verbinden**. Nach einem neuen WLAN-Verbinden warte 30 Sekunden. Dann hat das Paket den Resolver von Tailscale wieder eingetragen. |
| Der Kindle ist nach **Verbinden** eingefroren. | Das mitgelieferte Kernel-Modul passt nicht zum Kernel. | Starte den Kindle neu. Das Modul liegt nur im Arbeitsspeicher, also entfernt der Neustart es. Setze per USB `mode=userspace` in `settings.txt`. Schicke danach einen Geräte-Bericht, siehe [compatibility.md](compatibility.md). Ist der Autostart an und friert der Kindle nach dem Neustart wieder ein, nimm die Rettungswege unten. |

## Der Kindle startet nach dem Einschalten des Autostarts nicht sauber

Prüfe die Rettungswege in dieser Reihenfolge:

1. **Notschalter:** Verbinde den Kindle per USB. Lege im Ordner `kindle-tailscale` eine leere Datei `NO_AUTOSTART` an. Starte den Kindle neu. Öffne danach die App **Tailscale** und stelle „Autostart“ auf **Aus**. Mit Quick Actions geht auch **Tailscale Autostart off**.
2. **Notfall-Skript des Jailbreaks:** Lege im Hauptordner des USB-Speichers eine Datei `emergency.sh` mit diesem Inhalt an und starte den Kindle neu. Der Jailbreak-Hotfix führt sie beim Booten aus.
   ```sh
   #!/bin/sh
   mntroot rw
   rm -f /etc/upstart/kindle-tailscale.conf
   mntroot ro
   ```
   Lösche `emergency.sh` danach wieder.
3. **SSH:** Wenn SSH über USB oder WLAN geht, führe dieselben 3 Befehle dort aus.

## Logs

Diese Logs liegen im Arbeitsspeicher und verschwinden beim Neustart:

- `/tmp/kindle-tailscale/kindle-tailscale.log`: Aktionen des Pakets, auch Öffnen und Schließen der App, und Fehler des KOReader-Proxys
- `/tmp/kindle-tailscale/tailscaled.log`: Meldungen von tailscaled
- `/tmp/kindle-tailscale/job.out`: Meldungen der letzten Aktion aus der App

Dieses Log bleibt nach einem Neustart:

- `/var/local/tailscale/update.log`: jeder Versionswechsel mit Ergebnis. Der Versionen-Dialog zeigt die letzten 5 Zeilen.

Du liest sie per SSH, zum Beispiel mit `cat /tmp/kindle-tailscale/tailscaled.log`.

## Einen Fehlerbericht schreiben

Nenne diese Angaben:

- Kindle-Modell und Firmware-Version (Einstellungen → Geräteoptionen → Geräteinfo)
- Ausgabe von `uname -r`
- Version des Pakets (Fußzeile der App) und von Tailscale (Zeile „Tailscale-Programme“ in der App)
- bei Problemen mit dem KOReader-Proxy: die KOReader-Version
- die genaue Meldung am Bildschirm
- die letzten 30 Zeilen der Logs

Teile **nie** diese Dinge: den Inhalt von `/var/local/tailscale`, Auth-Keys, Anmelde-Links, QR-Codes, den Inhalt von `session.js`, die Seriennummer des Kindle, die Dateien in `kindle-tailscale/koreader-backup`. Diese Dateien sind Kopien der KOReader-Einstellungen und können die Passwörter deiner OPDS-Kataloge enthalten. Ersetze Tailscale-Adressen und Gerätenamen durch Platzhalter wie `100.64.0.1` und `kindle`.
