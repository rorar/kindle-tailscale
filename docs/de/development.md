# Entwicklung

**Für wen:** Entwickler und Mitwirkende.
**Was du danach kannst:** Du testest Änderungen, baust das Paket, installierst es auf einem Kindle und veröffentlichst ein Release.

## Werkzeuge

| Werkzeug | Zweck |
| --- | --- |
| POSIX-`sh` | Tests ausführen |
| `shellcheck` (0.10 oder neuer) | Skripte prüfen |
| `python3` | Repository-Manifest erzeugen |
| GNU `tar`, `gzip` | Paket packen |
| optional: ein Kindle mit SSH | Test auf echter Hardware |

## Stilregeln

- Nur POSIX-sh. Die Skripte laufen in busybox ash. Keine Bash-Erweiterungen wie `[[ ]]`, `local`, Arrays oder `$'…'`.
- Jede Ausgabe für den Bildschirm geht über `say "englisch" "deutsch"`.
- Alle absoluten Pfade beginnen mit `$KT_ROOT`. Die Tests setzen diese Variable auf einen Testordner.
- `settings.txt` wird nie mit `.` eingelesen, nur über `setting` und `get`.
- `install.sh` und `uninstall.sh` enden immer mit 0.
- Die App-Seite in `package/app/waf/` nutzt nur ES5. Der Kindle zeigt sie mit WebKit 534. Ihre Texte stehen in `app.js` in den Tabellen `en` und `de`.
- Der App-Server `app/server.sh` nimmt nur Aktionen von seiner festen Liste an. Eine neue Aktion braucht einen Eintrag dort und einen Test.

## Prüfen und testen

```sh
shellcheck -s sh -x package/*.sh package/app/server.sh package/scriptlets/*.sh tools/build.sh
sh tests/run.sh
```

`tests/run.sh` baut für jeden Test einen falschen Kindle in einem Temp-Ordner. Platzhalter-Programme ersetzen `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd` und `setsid`. Kein Test verändert das echte System.

Die Tests sind in Gruppen geordnet:

| Gruppe | Prüft |
| --- | --- |
| lib | Einstellungen lesen, Prüfungen, Kernel-Check |
| install | Installation, App-Eintrag, Registrierung der App-Seite, Download und Prüfsumme |
| start | Start, Stop, Status, Anmelde-Link, Auth-Key, Moduswahl |
| autostart | Autostart-Job und Notschalter |
| uninstall | Deinstallation, Upgrade, Neustart von Tailscale nach dem Upgrade |
| settings | `set_setting` und `json_str` |
| quick actions | `quick-on`, `quick-off` und Upgrade mit ausgeblendeten Quick Actions |
| app server | `app/server.sh`: Token, `Host`, `Origin`, Methode, feste Aktionen, Jobs und 409 |
| app launch | `launch.sh app` und `app-watch`: Sitzung, Port, Token, Start und Ende des Servers |

Neu in 0.2.2 sind die Gruppen settings, quick actions, app server und app launch. Die Suite hat 111 Tests. Ein Test prüft das JSON des App-Servers mit `python3` und fällt ohne `python3` weg. Die Server-Tests schicken eine fertige HTTP-Anfrage über stdin an `app/server.sh`. Sie brauchen kein Netz.

`tests/check-docs.sh` prüft, dass alle in der Doku genannten Scriptlet-Namen, Einstellungen und Paketdateien existieren.

Die Tests laufen auch auf dem Kindle:

```sh
scp -r package tests kindle:/tmp/kts/
ssh kindle 'cd /tmp/kts && sh tests/run.sh'
```

## Bauen

```sh
sh tools/build.sh
```

Das Ergebnis liegt in `dist/`:

- `kindle-tailscale_<version>.kpkg`: das Paket, mit Besitzer 0/0 gepackt, damit kein Benutzername des Build-Rechners darin steht
- `repo/`: ein KPM-Repository mit `manifest.v2.json`
- `kts-install.sh`: Installations-Scriptlet für den Schnellstart

## Auf einem Kindle installieren

1. Kopiere `dist/repo` als `documents/kindle-tailscale-repo` auf den Kindle.
2. Führe per SSH aus:
   ```sh
   /var/local/kmc/bin/kpm add-repo file:///mnt/us/documents/kindle-tailscale-repo/manifest.v2.json
   /var/local/kmc/bin/kpm update
   /var/local/kmc/bin/kpm -y install kindle-tailscale
   ```

Für ein Upgrade erhöhst du die Version in `package/manifest.json`, baust neu, kopierst `dist/repo` erneut und führst `kpm update` und `kpm -y install kindle-tailscale` aus. Nutze dafür nicht `kpm upgrade`, denn das aktualisiert alle Pakete.

## Tailscale-Version anheben

1. Lies die neue Version unter `https://pkgs.tailscale.com/stable/?mode=json` (`TarballsVersion`).
2. Lies die Prüfsumme unter `https://pkgs.tailscale.com/stable/tailscale_<version>_arm.tgz.sha256`.
3. Trage beides in `package/tailscale.version` ein.

## Release

1. Version in `package/manifest.json` erhöhen.
2. `CHANGELOG.md` ergänzen.
3. Prüfen, testen, bauen.
4. Die Dateien in `dist/` und das entpackte Paket nach persönlichen Daten durchsuchen: E-Mail-Adressen, Heimatpfade, echte IP-Adressen, Tailnet-Namen.
5. Commit, Tag `v<version>`, Release mit `dist/kindle-tailscale_<version>.kpkg`, `dist/kts-install.sh` und dem Ordner `dist/repo` als ZIP.
