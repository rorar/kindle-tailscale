# Architektur

**Für wen:** Entwickler und Mitwirkende.
**Was du danach kannst:** Du verstehst, wie die Teile zusammenspielen, und weißt, warum das Paket so gebaut ist.

## Ablauf eines Tippens

```text
Tippen auf "Tailscale Start" (documents/kts-start.sh)
  → sh_integration_launcher (Jailbreak) führt das Scriptlet als root aus
    stdout und stderr gehen an fbink, also auf den Bildschirm
  → /var/local/kmc/bin/kpm launch kindle-tailscale start 2>/dev/null
  → KPM führt launch.sh im Paketordner aus
  → launch.sh lädt lib.sh und ruft do_start auf
  → tailscaled läuft im Hintergrund weiter, mit Ausgabe in /tmp/kindle-tailscale
```

Kein Teil läuft dauerhaft außer tailscaled selbst.

## Dateien des Pakets

| Datei | Aufgabe |
| --- | --- |
| `manifest.json` | KPM-Metadaten: ID, Version, Plattformen |
| `install.sh` | KPM-Hook nach dem Entpacken. Legt Ordner an, kopiert Scriptlets, installiert die Tailscale-Programme. Endet immer mit 0. |
| `uninstall.sh` | KPM-Hook vor dem Löschen. Mit `upgrade` bleibt alles außer dem Paketordner. Ohne `upgrade` werden Scriptlets, Programme und der Autostart-Job entfernt. Endet immer mit 0. |
| `launch.sh` | Alle Aktionen: `start`, `stop`, `status`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `autostart-run` |
| `lib.sh` | Pfade, Einstellungen, Prüfungen, Downloads, Hilfsfunktionen |
| `tailscale.version` | Gepinnte Tailscale-Version mit SHA-256 |
| `settings.default` | Vorlage für `settings.txt` |
| `scriptlets/kts-*.sh` | Bibliothekseinträge, je einer pro Aktion |

## Ablage auf dem Kindle

| Was | Wo | Grund |
| --- | --- | --- |
| Paket | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | von KPM vorgegeben |
| Programme | `/mnt/us/kindle-tailscale/bin/` | Etwa 70 MB, zu groß für `/var/local`. Bleiben beim Upgrade. |
| Einstellungen | `/mnt/us/kindle-tailscale/settings.txt` | über USB bearbeitbar |
| Zustand | `/var/local/tailscale/` | nicht über USB lesbar, übersteht Neustarts |
| Logs, PID, Modus | `/tmp/kindle-tailscale/` | tmpfs, damit `/var/local` nicht vollläuft |
| Autostart-Job | `/etc/upstart/kindle-tailscale.conf` | nur nach „Autostart on“ |

## Moduswahl

- `mode=userspace` (Standard): `tailscaled -tun userspace-networking` mit SOCKS5- und HTTP-Proxy auf derselben Adresse.
- `mode=tun`: `modprobe tun`, Geräteknoten prüfen oder anlegen, Firewall-Regeln für `tailscale0` setzen, tailscaled ohne `-tun` starten. Läuft tailscaled nach 3 Sekunden nicht, nimmt der Start `userspace`.

Der Proxy läuft in beiden Modi. So bleibt die KOReader-Einstellung auf allen Geräten gleich.

## Lebenszyklus mit KPM

| Ereignis | KPM ruft auf | Wirkung |
| --- | --- | --- |
| Installation | `install.sh` | Ordner, Scriptlets, Programme |
| Upgrade (`kpm install` mit höherer Version) | `uninstall.sh upgrade`, Paketordner löschen, entpacken, `install.sh upgrade` | Programme, Einstellungen, Zustand und Autostart bleiben. |
| `install.sh` endet mit Fehler | `uninstall.sh` **ohne** `upgrade`, dann Paket löschen | Deshalb endet `install.sh` immer mit 0. |
| Deinstallation | `uninstall.sh`, dann Paketordner löschen | Scriptlets, Programme und Autostart-Job sind weg. Einstellungen und Zustand bleiben. |
| Nach Installation und Deinstallation | `lipc-set-prop com.lab126.scanner doFullScan 1` | Die Bibliothek wird neu eingelesen. |

## Warum keine Web-Oberfläche

qingshan/tailscale zeigt eine Web-Oberfläche (WAF). Eine WAF kann keine Shell-Befehle ausführen. Darum braucht sie einen LIPC-Dienst, der Befehle als root annimmt, und zwar von jedem Programm auf dem Kindle. qingshan startet diesen Dienst über einen eigenen Job im Systembereich. Dieses Paket verzichtet auf die Oberfläche. Es braucht damit weder den Dienst noch den Job.

## Warum nicht tailscale_kual

tailscale_kual braucht KUAL. KUAL läuft mit modernen Jailbreaks ab Firmware 5.19.4 nicht mehr. tailscale_kual legt außerdem den Geräteschlüssel in den USB-Speicher. Dieses Paket übernimmt die Startlogik von tailscale_kual (MIT-Lizenz) und ändert die Ablage.

## Ausgabe auf dem Bildschirm

Der Launcher leitet stdout und stderr an fbink. Die Skripte schreiben deshalb nur mit `echo`. Die Scriptlets verwerfen stderr von `kpm`, weil KPM dort Kopfzeilen ausgibt. Hintergrundprozesse bekommen `</dev/null >datei 2>&1`. Sonst bekommt fbink kein Dateiende, und das Scriptlet endet nicht.
