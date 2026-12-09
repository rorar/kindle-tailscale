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

## Modelle

| Modell | Plattform | Kernel (nach Wissen der Community) | Status | Modus |
| --- | --- | --- | --- | --- |
| Kindle Paperwhite 4 (10. Gen., 2018) | `kindlehf` | 4.1.15, ohne TUN | **getestet** | `userspace` |
| Kindle Oasis 2 und 3 (9./10. Gen.) | `kindlehf` | 4.1.15 | erwartet | `userspace`, `tun` unbekannt |
| Kindle 10. Gen. (2019) | `kindlehf` | 4.1.x | erwartet | `userspace` |
| Kindle Paperwhite 5, Kindle 11. Gen., Scribe | `kindlehf` | 4.9 oder neuer | erwartet | `userspace`, `tun` vielleicht |
| Kindle Paperwhite 6, Colorsoft, Kindle 12. Gen. | `kindlehf` | neuer | erwartet, wenn jailbreakbar | `userspace` |
| Kindle Paperwhite 2 und 3, Voyage, Kindle 7./8. Gen. | `kindlepw2` | 3.0.35 | **wahrscheinlich nicht** (Kernel unter 3.2) | – |
| Kindle 5, Paperwhite 1 und älter | – | 2.6.x | **nicht unterstützt** | – |

„Erwartet“ heißt: gleiche Plattform und ausreichender Kernel, aber kein Test. Der Kernel steht nur nach Wissen der Community in der Tabelle. Prüfe ihn auf deinem Gerät mit `uname -r`.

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
Modus (App Tailscale, Zeile Modus):
Funktioniert: ja / nein
Wenn nein, Meldung am Bildschirm:
```

Teile keine Seriennummer, keine Tailscale-Adressen und keine Gerätenamen.
