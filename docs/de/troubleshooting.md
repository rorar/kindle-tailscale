# Fehlerbehebung

**Für wen:** Etwas funktioniert nicht wie erwartet.
**Was du danach kannst:** Du findest die Ursache und behebst sie, oder du schreibst einen Fehlerbericht ohne geheime Daten.

## Symptome und Lösungen

| Symptom | Ursache | Lösung |
| --- | --- | --- |
| Die Tailscale-Einträge fehlen in der Bibliothek. | Der Kindle hat den Ordner `documents` noch nicht neu eingelesen. | Wechsle zur Startseite und zurück. Hilft das nicht: Kindle per USB verbinden und wieder auswerfen. |
| „Tailscale-Programme fehlen“ | Der Download bei der Installation ist gescheitert. | Tippe auf **Tailscale Update**. Ohne WLAN: siehe „Tailscale aktualisieren“ in [user-guide.md](user-guide.md). |
| „Download fehlgeschlagen. WLAN prüfen.“ | Kein WLAN, oder pkgs.tailscale.com ist nicht erreichbar. | WLAN einschalten, Bildschirm anlassen, erneut versuchen. Sonst den Offline-Weg nehmen. |
| „Prüfsumme falsch“ | Die Datei ist beschädigt oder nicht die erwartete Version. | Datei löschen und neu laden. Das Paket hat nichts verändert. |
| „Zu wenig freier Speicher“ | Weniger als 170 MB frei im USB-Speicher. | Bücher oder alte Dateien löschen. |
| „Kernel … ist zu alt“ | Der Kindle hat Linux älter als 3.2. Tailscale läuft darauf nicht. | Keine Lösung möglich. Siehe [compatibility.md](compatibility.md). |
| „Programme im USB-Speicher können nicht laufen“ | Der Hotfix des Jailbreaks fehlt. | Den Jailbreak nach Anleitung vollständig einrichten. |
| Der Anmelde-Link funktioniert nicht mehr. | Links gelten nur einmal und laufen ab. | **Tailscale Start** erneut antippen. |
| „Auth-Key wurde nicht angenommen.“ | Der Key ist abgelaufen, schon benutzt oder falsch kopiert. | Neuen Key erzeugen, als `kindle-tailscale/auth.key` speichern, **Tailscale Start** antippen. |
| „Noch nicht verbunden“ | Kein WLAN, oder die Verbindung braucht länger. | Bildschirm anlassen, 1 Minute warten, **Tailscale Status** antippen. |
| KOReader erreicht den Server nicht. | Der Proxy ist in KOReader nicht eingestellt, oder deine Tailnet-Regeln sperren den Port. | Proxy `http://127.0.0.1:1055` in KOReader einschalten. Tailnet-Regeln prüfen, siehe [tailnet-admins.md](tailnet-admins.md). |
| Die Verbindung bricht ab, wenn der Bildschirm ausgeht. | Der Kindle schaltet im Standby das WLAN ab. | Normal. Nach dem Aufwecken verbindet sich Tailscale neu. |
| Ein anderes Tailscale-Programm läuft nicht mehr. | Nur ein tailscaled kann laufen. **Tailscale Start** beendet andere. | Siehe [migration.md](migration.md). |
| SSH über Tailscale geht nicht. | `ssh` ist `off`, oder deine Tailnet-Regeln erlauben es nicht. | `ssh=on` in `settings.txt`, Regeln prüfen. |

## Der Kindle startet nach dem Einschalten des Autostarts nicht sauber

Prüfe die Rettungswege in dieser Reihenfolge:

1. **Notschalter:** Verbinde den Kindle per USB. Lege im Ordner `kindle-tailscale` eine leere Datei `NO_AUTOSTART` an. Starte den Kindle neu. Tippe danach auf **Tailscale Autostart off**.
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

- `/tmp/kindle-tailscale/kindle-tailscale.log`: Aktionen des Pakets
- `/tmp/kindle-tailscale/tailscaled.log`: Meldungen von tailscaled

Du liest sie per SSH, zum Beispiel mit `cat /tmp/kindle-tailscale/tailscaled.log`.

## Einen Fehlerbericht schreiben

Nenne diese Angaben:

- Kindle-Modell und Firmware-Version (Einstellungen → Geräteoptionen → Geräteinfo)
- Ausgabe von `uname -r`
- Version des Pakets und von Tailscale (**Tailscale Status**)
- die genaue Meldung am Bildschirm
- die letzten 30 Zeilen der Logs

Teile **nie** diese Dinge: den Inhalt von `/var/local/tailscale`, Auth-Keys, Anmelde-Links, die Seriennummer des Kindle. Ersetze Tailscale-Adressen und Gerätenamen durch Platzhalter wie `100.64.0.1` und `kindle`.
