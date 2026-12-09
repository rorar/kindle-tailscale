# Architektur

**Für wen:** Entwickler und Mitwirkende.
**Was du danach kannst:** Du verstehst, wie die Teile zusammenspielen, und weißt, warum das Paket so gebaut ist.

## Ablauf beim Öffnen der App

```text
Tippen auf "Tailscale" (documents/kts-app.sh)
  → sh_integration_launcher (Jailbreak) führt das Scriptlet als root aus
  → /var/local/kmc/bin/kpm launch kindle-tailscale app 2>/dev/null
  → launch.sh lädt lib.sh und ruft do_app auf:
      register_waf    kopiert app/waf/* nach /var/local/mesquite/kindle-tailscale/
                      und trägt io.github.rorar.kindletailscale in /var/local/appreg.db ein
      stoppt einen alten App-Server, löscht Ergebnisse alter Jobs, wenn keiner mehr läuft
      schreibt session.js mit Port (40000-49999) und Token (32 Hex-Zeichen)
      startet tcpsvd -c 4 -E 127.0.0.1 <port> sh app/server.sh
      lipc-set-prop com.lab126.appmgrd stop, dann start app://io.github.rorar.kindletailscale
      startet den Wächter: launch.sh app-watch
      wartet bis zu 15 s, bis die App vorne ist, dann endet das Scriptlet
  → mesquite zeigt index.html. app.js liest session.js und fragt /api/status
    alle 10 s ab, während einer Aktion oder Anmeldung alle 2,5 s.
  → do_app_watch fragt alle 2 s com.lab126.appmgrd activeApp ab.
    App nicht mehr vorne oder 30 Minuten vorbei: Server stoppen, session.js löschen.
```

Kein Teil läuft dauerhaft außer tailscaled selbst. Der App-Server läuft nur, solange die App offen ist.

## Ablauf einer Quick Action

```text
Tippen auf "Tailscale Start" (documents/kts-start.sh)
  → sh_integration_launcher (Jailbreak) führt das Scriptlet als root aus
    stdout und stderr gehen an fbink, also auf den Bildschirm
  → /var/local/kmc/bin/kpm launch kindle-tailscale start 2>/dev/null
  → KPM führt launch.sh im Paketordner aus
  → launch.sh lädt lib.sh und ruft do_start auf
  → tailscaled läuft im Hintergrund weiter, mit Ausgabe in /tmp/kindle-tailscale
```

Ein Knopf in der App führt dieselbe Funktion aus. Der App-Server startet dafür `launch.sh <aktion>` als Hintergrund-Job.

## Regeln des App-Servers

`tcpsvd` startet `app/server.sh` einmal pro Verbindung, mit höchstens 4 Verbindungen gleichzeitig. Das Skript liest die Anfrage von stdin und schreibt die Antwort nach stdout. Es prüft in dieser Reihenfolge:

| Prüfung | Bei Fehler |
| --- | --- |
| Methode ist `GET` | 405 |
| `Host` ist genau `127.0.0.1:<port>` | 403 |
| keine Kopfzeile `Origin` | 403 |
| Parameter t ist der Token der Sitzung | 403 |
| Pfad beginnt mit `/api/` | 404 |
| Aktion steht auf der festen Liste | 404 |

| Aktion | Parameter | Antwort | Wirkung |
| --- | --- | --- | --- |
| `status` | keine | 200 mit JSON | Zustand, Adresse, Einstellungen, Anmelde-Link, laufender Job und dessen letzte 4 Zeilen |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off` | keine | 202, oder 409 wenn ein Job läuft | `launch.sh <aktion>` als Hintergrund-Job. PID, Name und Ausgabe in `/tmp/kindle-tailscale/job.*` |
| `quick` | v: `on` oder `off` | 200 mit JSON, 400 bei ungültigem Wert | `set_setting quick_actions`, `install_scriptlets`, Bibliothek neu einlesen |
| `set` | k: `lang` oder `ssh`, v: Wert | 200 mit JSON, 400 bei anderem Namen oder ungültigem Wert | `set_setting` |

Antworten haben `Cache-Control: no-store` und keine CORS-Kopfzeile. Die Gründe stehen in [security.md](security.md).

## Dateien des Pakets

| Datei | Aufgabe |
| --- | --- |
| `manifest.json` | KPM-Metadaten: ID, Version, Plattformen |
| `install.sh` | KPM-Hook nach dem Entpacken. Legt Ordner an, kopiert den App-Eintrag und je nach `quick_actions` die Quick Actions, registriert die App-Seite, installiert die Tailscale-Programme. Startet Tailscale nach einem Upgrade neu, wenn es vorher lief. Endet immer mit 0. |
| `uninstall.sh` | KPM-Hook vor dem Löschen. Stoppt Tailscale und den App-Server. Mit `upgrade` merkt es sich, ob Tailscale lief, und lässt alles außer dem Paketordner stehen. Ohne `upgrade` entfernt es Scriptlets, App-Seite und Registrierung, Programme und den Autostart-Job. Endet immer mit 0. |
| `launch.sh` | Alle Aktionen: `app`, `app-watch`, `quick-on`, `quick-off`, `start`, `stop`, `status`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `autostart-run` |
| `lib.sh` | Pfade, Einstellungen mit `set_setting`, Prüfungen, Downloads, App-Registrierung mit `register_waf` und `unregister_waf`, Hilfsfunktionen |
| `tailscale.version` | Gepinnte Tailscale-Version mit SHA-256 |
| `settings.default` | Vorlage für `settings.txt` |
| `scriptlets/kts-app.sh` | Bibliothekseintrag **Tailscale** mit Symbol. Öffnet die App. |
| `scriptlets/kts-*.sh` | die 7 Quick Actions, je eine pro Aktion |
| `app/server.sh` | App-Server: beantwortet eine HTTP-Anfrage der App |
| `app/waf/` | App-Seite: `index.html`, `app.js`, `app.css`, `config.xml` und `qrcode.js` (Kazuhiko Arase, MIT) |

## Ablage auf dem Kindle

| Was | Wo | Grund |
| --- | --- | --- |
| Paket | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | von KPM vorgegeben |
| Programme | `/mnt/us/kindle-tailscale/bin/` | Etwa 70 MB, zu groß für `/var/local`. Bleiben beim Upgrade. |
| Einstellungen | `/mnt/us/kindle-tailscale/settings.txt` | über USB bearbeitbar |
| Zustand | `/var/local/tailscale/` | nicht über USB lesbar, übersteht Neustarts |
| App-Seite und `session.js` | `/var/local/mesquite/kindle-tailscale/` | mesquite lädt die Seite von dort. Liegt nicht im Systembereich. |
| App-Registrierung | `/var/local/appreg.db` | Register des Kindle-Anwendungsmanagers. Liegt nicht im Systembereich. |
| Logs, PID, Modus, App-Server-PID, Job-Dateien | `/tmp/kindle-tailscale/` | tmpfs, damit `/var/local` nicht vollläuft |
| Autostart-Job | `/etc/upstart/kindle-tailscale.conf` | nur nach Autostart **An** |

## Moduswahl

- `mode=userspace` (Standard): `tailscaled -tun userspace-networking` mit SOCKS5- und HTTP-Proxy auf derselben Adresse.
- `mode=tun`: `modprobe tun`, Geräteknoten prüfen oder anlegen, Firewall-Regeln für `tailscale0` setzen, tailscaled ohne `-tun` starten. Läuft tailscaled nach 3 Sekunden nicht, nimmt der Start `userspace`.

Der Proxy läuft in beiden Modi. So bleibt die KOReader-Einstellung auf allen Geräten gleich.

## Lebenszyklus mit KPM

| Ereignis | KPM ruft auf | Wirkung |
| --- | --- | --- |
| Installation | `install.sh` | Ordner, App-Eintrag, App-Seite, Programme |
| Upgrade (`kpm install` mit höherer Version) | `uninstall.sh upgrade`, Paketordner löschen, entpacken, `install.sh upgrade` | Programme, Einstellungen, Zustand und Autostart bleiben. Lief Tailscale vorher, startet `install.sh upgrade` es wieder. |
| `install.sh` endet mit Fehler | `uninstall.sh` **ohne** `upgrade`, dann Paket löschen | Deshalb endet `install.sh` immer mit 0. |
| Deinstallation | `uninstall.sh`, dann Paketordner löschen | Scriptlets, App-Seite und Registrierung, Programme und Autostart-Job sind weg. Einstellungen und Zustand bleiben. |
| Nach der Deinstallation und nach dem Schalter für Quick Actions | `lipc-set-prop com.lab126.scanner doFullScan 1` | Die Bibliothek wird neu eingelesen. Das dauert 1 bis 2 Minuten. |

## Warum diese Web-Oberfläche keinen root-Dienst braucht

qingshan/tailscale zeigt ebenfalls eine Web-Oberfläche (WAF). Eine WAF kann keine Shell-Befehle ausführen. qingshan nutzt darum einen LIPC-Dienst, der dauerhaft läuft und Befehle als root annimmt, und zwar von jedem Programm auf dem Kindle. qingshan startet diesen Dienst über einen eigenen Job im Systembereich.

Dieses Paket löst das anders:

- **Nur solange die App offen ist:** Den App-Server startet das Scriptlet, das du antippst. Das Scriptlet läuft ohnehin als root. Es braucht keinen Job im Systembereich und keinen dauerhaften Dienst. Der Wächter stoppt den Server, wenn du die App verlässt, spätestens nach 30 Minuten.
- **Feste Aktionen:** Der Server kennt 9 Aktionen. Werte prüft er wie die Werte aus `settings.txt`. Es gibt keinen allgemeinen Befehlskanal.
- **Token und Prüfungen:** Zufälliger Port, zufälliger Token, nur `127.0.0.1`, Prüfung von `Host` und `Origin`, keine CORS-Kopfzeile.

Die verbleibende Grenze steht in [security.md](security.md): Ein Programm, das auf dem Kindle läuft, kann `session.js` lesen, solange die App offen ist.

## Warum nicht tailscale_kual

tailscale_kual braucht KUAL. KUAL läuft mit modernen Jailbreaks ab Firmware 5.19.4 nicht mehr. tailscale_kual legt außerdem den Geräteschlüssel in den USB-Speicher. Dieses Paket übernimmt die Startlogik von tailscale_kual (MIT-Lizenz) und ändert die Ablage.

## Ausgabe auf dem Bildschirm

Der Launcher leitet stdout und stderr an fbink. Die Skripte schreiben deshalb nur mit `echo`. Die Scriptlets verwerfen stderr von `kpm`, weil KPM dort Kopfzeilen ausgibt. Hintergrundprozesse bekommen `</dev/null >datei 2>&1`. Sonst bekommt fbink kein Dateiende, und das Scriptlet endet nicht.

In der App gehen die Meldungen eines Jobs nach `/tmp/kindle-tailscale/job.out`. Die App zeigt die letzten 4 Zeilen davon.
