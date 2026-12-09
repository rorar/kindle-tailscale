# Kompatibilität

**Für wen:** Du hast einen anderen Kindle als den getesteten und willst wissen, ob das Paket darauf läuft.
**Was du danach kannst:** Du prüfst dein Gerät selbst und meldest das Ergebnis.

## Voraussetzungen

| Voraussetzung | Grund | Prüfung |
| --- | --- | --- |
| Moderner Jailbreak mit KPM | Das Paket ist ein KPM-Paket. | In der Suchleiste `;kpm update` eingeben. Es erscheint Text am oberen Rand. |
| Hotfix mit Ausführung im USB-Speicher (`/MNTUS_EXEC`) | Die Tailscale-Programme liegen im USB-Speicher. | Die Installation meldet es, wenn es fehlt. |
| Linux-Kernel 3.2 oder neuer | Tailscale ist in Go geschrieben. Go braucht ab Version 1.24 Linux 3.2. | per SSH: `uname -r` |
| Plattform `kindlehf` oder `kindlepw2` | Nur dafür gibt es KPM. | KPM installiert das Paket nur auf diesen Plattformen. |
| optional: TUN im Kernel | nur für `mode=tun` | per SSH: `zcat /proc/config.gz \| grep CONFIG_TUN` |
| optional: KOReader in `/mnt/us/koreader` mit `luajit` und `frontend/dump.lua` | Der KOReader-Proxy ändert die KOReader-Einstellungen mit dem luajit und dem Serializer von KOReader selbst. Ohne beide Dateien zeigt die App „KOReader ist nicht installiert“. | per SSH: `ls -l /mnt/us/koreader/luajit /mnt/us/koreader/frontend/dump.lua` |
| optional: `curl` | Der Test eines Bücher-Servers im Einrichtungs-Assistenten nutzt `curl`. Ohne `curl` zeigt der Test „HTTP 000“. | per SSH: `command -v curl` |

## Modelle

| Modell | Plattform | Kernel (nach Wissen der Community) | Status | Modus |
| --- | --- | --- | --- | --- |
| Kindle Paperwhite 4 (10. Gen., 2018) | `kindlehf` | 4.1.15, ohne TUN | **getestet** (Firmware 5.18.1) | `userspace` |
| Kindle Oasis 2 und 3 (9./10. Gen.) | `kindlehf` | 4.1.15 | erwartet | `userspace`, `tun` unbekannt |
| Kindle 10. Gen. (2019) | `kindlehf` | 4.1.x | erwartet | `userspace` |
| Kindle Paperwhite 5, Kindle 11. Gen., Scribe | `kindlehf` | 4.9 oder neuer | erwartet | `userspace`, `tun` vielleicht |
| Kindle Paperwhite 6, Colorsoft, Kindle 12. Gen. | `kindlehf` | neuer | erwartet, wenn jailbreakbar | `userspace` |
| Kindle Paperwhite 2 und 3, Voyage, Kindle 7./8. Gen. | `kindlepw2` | 3.0.35 | **wahrscheinlich nicht** (Kernel unter 3.2) | – |
| Kindle 5, Paperwhite 1 und älter | – | 2.6.x | **nicht unterstützt** | – |

„Erwartet“ heißt: gleiche Plattform und ausreichender Kernel, aber kein Test. Der Kernel steht nur nach Wissen der Community in der Tabelle. Prüfe ihn auf deinem Gerät mit `uname -r`.

## Getestet mit Version 0.3.0

Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 und KOReader v2026.07.1:

- **Trennen** und **Verbinden** funktionieren mit einem echten Finger. Version 0.3.0 schaltet keine Kindle-Gesten mehr ein. Vor dieser Änderung brachte ein Tippen mit dem Finger die App zum Absturz.
- Der KOReader-Proxy wurde mit dem luajit und dem Serializer von KOReader gesetzt und zurückgespielt.
- Der Test im Einrichtungs-Assistenten erreichte eine Komga-OPDS-Adresse über den Proxy. Der Server antwortete mit 401.
- Der Weg zurück auf Tailscale 1.104.2 mit Download dauerte 88 Sekunden und erreichte „Verbunden“.
- Der Weg zurück auf die gespeicherte Version 1.106.4 dauerte 24 Sekunden ohne Download.

Andere KOReader-Versionen sind nicht getestet. Der KOReader-Proxy braucht ein KOReader, das `luajit` und `frontend/dump.lua` in seinem Ordner hat und den Proxy in den Schlüsseln `http_proxy` und `http_proxy_enabled` von `settings.reader.lua` ablegt.

## Dein Gerät prüfen

1. Öffne eine SSH-Verbindung zum Kindle, zum Beispiel mit Jobman.
2. Führe diese Befehle aus:
   ```sh
   uname -r
   ls -l /dev/net/tun
   zcat /proc/config.gz | grep CONFIG_TUN
   ls -l /MNTUS_EXEC
   ```
3. Ist der Kernel 3.2 oder neuer, sollte das Paket im Modus `userspace` laufen.

## Geräte-Bericht

Melde dein Ergebnis als Issue mit dem Titel „Geräte-Bericht: <Modell>“. Kopiere diese Vorlage:

```text
Modell:
Firmware-Version:
Ausgabe von uname -r:
Ausgabe von ls -l /dev/net/tun:
Paket-Version:
Tailscale-Version:
KOReader-Version (wenn installiert):
Modus (App Tailscale, Zeile Modus):
Funktioniert: ja / nein
Wenn nein, Meldung am Bildschirm:
```

Teile keine Seriennummer, keine Tailscale-Adressen und keine Gerätenamen.
