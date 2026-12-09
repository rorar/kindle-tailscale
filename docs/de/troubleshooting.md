# Fehlerbehebung

**Für wen:** Etwas funktioniert nicht wie erwartet.
**Was du danach kannst:** Du findest die Ursache und behebst sie, oder du schreibst einen Fehlerbericht ohne geheime Daten.

## Symptome und Lösungen

| Symptom | Ursache | Lösung |
| --- | --- | --- |
| Der Eintrag **Tailscale** fehlt in der Bibliothek. | Der Kindle hat den Ordner `documents` noch nicht neu eingelesen. | Wechsle zur Startseite und zurück. Hilft das nicht: Kindle per USB verbinden und wieder auswerfen. |
| Die App zeigt „Keine Verbindung zur App.“ | Die Sitzung ist nach 30 Minuten abgelaufen, oder der App-Server wurde gestoppt, etwa weil die App nicht mehr vorne war. | Schließe die App. Öffne den Eintrag **Tailscale** erneut. |
| Die Quick Actions erscheinen nicht in der Bibliothek. | Die Bibliothek liest den Ordner `documents` erst nach 1 bis 2 Minuten neu ein. | Warte 2 Minuten. Prüfe in der App, dass „Quick Actions“ auf **An** steht. |
| Der QR-Code lässt sich nicht scannen. | Die Kamera erkennt den Code nicht, etwa wegen Spiegelung oder zu wenig Licht. | Tippe den Link unter dem QR-Code am Handy oder Computer ab. Er steht auch in `kindle-tailscale/login-url.txt`. |
| Ein Knopf in der App ist gestrichelt und reagiert nicht. | Eine Aktion läuft noch, Tailscale ist nicht verbunden (**Abholen**), oder die Programme fehlen (**Verbinden**). | Warte, bis die Aktion fertig ist. Verbinde zuerst. Oder tippe auf **Aktualisieren**. |
| „Eine andere Aktion läuft noch.“ | Die App führt immer nur eine Aktion aus. | Warte, bis das Meldungsfeld das Ergebnis zeigt. Tippe dann erneut. |
| „Tailscale-Programme fehlen“ | Der Download bei der Installation ist gescheitert. | Öffne die App **Tailscale** und tippe auf **Aktualisieren**. Ohne WLAN: siehe „Tailscale aktualisieren“ in [user-guide.md](user-guide.md). |
| „Download fehlgeschlagen. WLAN prüfen.“ | Kein WLAN, oder pkgs.tailscale.com ist nicht erreichbar. | WLAN einschalten, Bildschirm anlassen, erneut versuchen. Sonst den Offline-Weg nehmen. |
| „Prüfsumme falsch“ | Die Datei ist beschädigt oder nicht die erwartete Version. | Datei löschen und neu laden. Das Paket hat nichts verändert. |
| „Zu wenig freier Speicher“ | Weniger als 170 MB frei im USB-Speicher. | Bücher oder alte Dateien löschen. |
| „Kernel … ist zu alt“ | Der Kindle hat Linux älter als 3.2. Tailscale läuft darauf nicht. | Keine Lösung möglich. Siehe [compatibility.md](compatibility.md). |
| „Programme im USB-Speicher können nicht laufen“ | Der Hotfix des Jailbreaks fehlt. | Den Jailbreak nach Anleitung vollständig einrichten. |
| Der Anmelde-Link funktioniert nicht mehr. | Links gelten nur einmal und laufen ab. | Tippe in der App auf **Trennen** und danach auf **Verbinden**. Die App zeigt einen neuen QR-Code. |
| Die App zeigt „Wartet auf Freigabe“. | Dein Tailnet verlangt, dass ein Verwalter neue Geräte freigibt. | Gib den Kindle in der Tailscale-Verwaltung unter *Machines* frei. |
| „Auth-Key wurde nicht angenommen.“ | Der Key ist abgelaufen, schon benutzt oder falsch kopiert. | Neuen Key erzeugen, als `kindle-tailscale/auth.key` speichern. Tippe in der App auf **Trennen** und danach auf **Verbinden**. |
| „Noch nicht verbunden“ | Kein WLAN, oder die Verbindung braucht länger. | Bildschirm anlassen, 1 Minute warten, den Zustand in der App ansehen. |
| KOReader erreicht den Server nicht. | Der Proxy ist in KOReader nicht eingestellt, oder deine Tailnet-Regeln sperren den Port. | Proxy `http://127.0.0.1:1055` in KOReader einschalten. Tailnet-Regeln prüfen, siehe [tailnet-admins.md](tailnet-admins.md). |
| Die Verbindung bricht ab, wenn der Bildschirm ausgeht. | Der Kindle schaltet im Standby das WLAN ab. | Normal. Nach dem Aufwecken verbindet sich Tailscale neu. |
| Ein anderes Tailscale-Programm läuft nicht mehr. | Nur ein tailscaled kann laufen. **Verbinden** und **Tailscale Start** beenden andere. | Siehe [migration.md](migration.md). |
| SSH über Tailscale geht nicht. | `ssh` ist `off`, oder deine Tailnet-Regeln erlauben es nicht. | Stelle in der App „Tailscale-SSH“ auf **An**, oder setze `ssh=on` in `settings.txt`. Regeln prüfen. |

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

Die Logs liegen im Arbeitsspeicher und verschwinden beim Neustart:

- `/tmp/kindle-tailscale/kindle-tailscale.log`: Aktionen des Pakets, auch Öffnen und Schließen der App
- `/tmp/kindle-tailscale/tailscaled.log`: Meldungen von tailscaled
- `/tmp/kindle-tailscale/job.out`: Meldungen der letzten Aktion aus der App

Du liest sie per SSH, zum Beispiel mit `cat /tmp/kindle-tailscale/tailscaled.log`.

## Einen Fehlerbericht schreiben

Nenne diese Angaben:

- Kindle-Modell und Firmware-Version (Einstellungen → Geräteoptionen → Geräteinfo)
- Ausgabe von `uname -r`
- Version des Pakets (Fußzeile der App) und von Tailscale (Zeile „Tailscale-Programme“ in der App)
- die genaue Meldung am Bildschirm
- die letzten 30 Zeilen der Logs

Teile **nie** diese Dinge: den Inhalt von `/var/local/tailscale`, Auth-Keys, Anmelde-Links, QR-Codes, den Inhalt von `session.js`, die Seriennummer des Kindle. Ersetze Tailscale-Adressen und Gerätenamen durch Platzhalter wie `100.64.0.1` und `kindle`.
