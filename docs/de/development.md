# Entwicklung

**Für wen:** Entwickler und Mitwirkende.
**Was du danach kannst:** Du testest Änderungen, baust das Paket, installierst es auf einem Kindle, fügst eine Sprache hinzu und veröffentlichst ein Release.

## Werkzeuge

| Werkzeug | Zweck |
| --- | --- |
| POSIX-`sh` | Tests ausführen |
| `shellcheck` (0.10 oder neuer) | Skripte prüfen |
| `python3` | Repository-Manifest erzeugen. In den Tests: JSON des App-Servers prüfen. |
| GNU `tar`, `gzip` | Paket packen |
| optional: `luajit` | Tests des KOReader-Proxys |
| optional: `node` | Test, dass `i18n.js` gültiges JavaScript ist |
| optional: ein Kindle mit SSH | Test auf echter Hardware |
| optional: `docker` oder `podman`, `curl`, `python3`, GNU `nm` | `tun.ko` für einen neuen Kernel bauen, siehe unten |

## Stilregeln

- Nur POSIX-sh. Die Skripte laufen in busybox ash. Keine Bash-Erweiterungen wie `[[ ]]`, `local`, Arrays oder `$'…'`.
- Jede Ausgabe für den Bildschirm geht über `msg KEY ARG …`. Jeder Schlüssel braucht eine Zeile in `package/i18n/en.txt` und in jeder anderen Sprachdatei.
- Alle absoluten Pfade beginnen mit `$KT_ROOT`. Die Tests setzen diese Variable auf einen Testordner.
- `settings.txt` wird nie mit `.` eingelesen, nur über `setting` und `get`.
- `install.sh` und `uninstall.sh` enden immer mit 0.
- Die App-Seite in `package/app/waf/` nutzt nur ES5. Der Kindle zeigt sie mit WebKit 534. Ihre Texte stehen in den Sprachdateien, mit der Vorsilbe `app.`. `app.js` liest sie mit `t("key")`.
- Die App verhindert die Standardaktion von `mousedown`, löst einen Knopf bei `mouseup` aus und deaktiviert nie einen Knopf. Sie scrollt die Seite selbst, wenn der Finger sich bewegt. `config.xml` hat keinen `kindle:gestures`-Block. Siehe [architecture.md](architecture.md).
- Der App-Server `app/server.sh` nimmt nur Aktionen von seiner festen Liste an. Eine neue Aktion braucht einen Eintrag dort und einen Test.

## Prüfen und testen

```sh
shellcheck -s sh -x package/*.sh package/app/server.sh package/scriptlets/*.sh tools/build.sh
sh tests/run.sh
sh tests/check-i18n.sh
sh tests/check-docs.sh
```

`tests/run.sh` baut für jeden Test einen falschen Kindle in einem Temp-Ordner. Platzhalter-Programme ersetzen `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `ps`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd`, `setsid`, `insmod`, `mknod` und `pidof`. Für den KOReader-Proxy bauen die Tests einen falschen KOReader-Ordner. Sein `luajit` ruft das `luajit` des Computers auf, und ein kleiner Ersatz vertritt `frontend/dump.lua`. Kein Test verändert das echte System.

Die Tests sind in Gruppen geordnet:

| Gruppe | Prüft |
| --- | --- |
| lib | Einstellungen lesen, Prüfungen, Kernel-Check |
| install | Installation, App-Eintrag, Registrierung der App-Seite, Download und Prüfsumme |
| start | Start, Stop, Status, Anmelde-Link, Auth-Key, Moduswahl |
| autostart | Autostart-Job und Notschalter |
| uninstall | Deinstallation, Upgrade, Neustart von Tailscale nach dem Upgrade |
| stale PID file | `daemon_pid` findet das laufende tailscaled und repariert die PID-Datei |
| TUN module and DNS | Ein Modul lädt nur bei genau gleichem `/proc/version` und richtiger SHA-256, das mitgelieferte Modul des Paperwhite 4 passt zu seiner Datei `sha256`, `dns_apply` setzt `100.100.100.100` an den Anfang und behält den Server des WLANs, `dns_restore` spielt die Datei des WLANs zurück, `mode=auto` ist der Standard |
| taildrop and device name | Taildrop wartet mit `--wait`, Ablehnung mit ACL-Tag, angenommene und abgelehnte Gerätenamen |
| settings | `set_setting` und `json_str` |
| updates | Update, Gesundheitsprüfung, automatische Rückkehr nach einer gescheiterten Version, Rollback ohne Download, Pause des automatischen Updates, 2 gespeicherte Versionen, automatisches Update einmal pro Woche und mit `auto_update=off` |
| KOReader proxy | Ablehnung, solange KOReader läuft, Setzen und Zurückspielen des Proxys, andere Einstellungen bleiben, Sicherung mit Zeitstempel, 5 Sicherungen, beschädigte Einstellungsdatei, OPDS-Adressen ohne Passwörter, KOReader nicht installiert |
| languages | `lang=auto` mit und ohne passende Sprachdatei, Platzhalter, Rückfall auf den Schlüssel, `write_i18n_js`, `tests/check-i18n.sh` |
| quick actions | `quick-on`, `quick-off`, Listen wie `start,status`, abgelehnte Listen, Upgrade mit ausgeblendeten Quick Actions |
| app server | `app/server.sh`: Token, `Host`, `Origin`, Methode, feste Aktionen, Jobs und 409, Listen für Quick Actions, `probe`, `done`, `catalogs`, `set` mit `hostname` und `mode`, `cancel` eines Taildrop-Jobs |
| app launch | `launch.sh app` und `app-watch`: Sitzung, Port, Token, Start und Ende des Servers, eine neuere Sitzung bleibt |
| app page | `viewState` in `app.js` (Ladebildschirm für 10 s, dann „keine Verbindung“), `app.js` ist gültiges JavaScript, Schritt `mode` im Einrichtungs-Assistenten, App-Symbol gleich dem Symbol des Bibliothekseintrags, GPL-Text neben `tun.ko`, rechtliche Dateien im Build, kein `kindle:gestures`, kein `disabled` |

Neu in 0.7.0 sind die Gruppe app page und die Tests von `set` mit `mode`. Die Suite hat 225 Tests. Manche Tests brauchen optionale Werkzeuge. Ohne sie überspringt die Suite diese Tests:

- ohne `luajit`: die 15 Tests des KOReader-Proxys, die die Werkzeuge von KOReader brauchen
- ohne `python3`: die JSON-Prüfung des App-Servers
- ohne `node`: die JavaScript-Prüfung von `i18n.js`, der Test von `viewState` und die JavaScript-Prüfung von `app.js`

Die Server-Tests schicken eine fertige HTTP-Anfrage über stdin an `app/server.sh`. Sie brauchen kein Netz.

`tests/check-i18n.sh` prüft die Sprachdateien, siehe „Sprachen“ unten. `tests/check-docs.sh` prüft, dass alle in der Doku genannten Scriptlet-Namen, Einstellungen und Paketdateien existieren.

Die Tests laufen auch auf dem Kindle:

```sh
scp -r package tests kindle:/tmp/kts/
ssh kindle 'cd /tmp/kts && sh tests/run.sh'
```

Auf dem Kindle nutzen die KOReader-Tests `/mnt/us/koreader/luajit`, wenn es kein anderes `luajit` gibt.

## Sprachen

Jede Sprache ist eine Datei in `package/i18n/`. Die Skripte und die App nutzen dieselbe Datei. Eine neue Sprache braucht nur diese Datei und ein Flaggenbild. Am Code ändert sich nichts.

**Eine Sprache hinzufügen:**

1. Kopiere `package/i18n/en.txt` nach `package/i18n/<code>.txt`. Der Code ist der Sprachcode mit 2 Kleinbuchstaben, zum Beispiel `fr`. Für eine regionale Variante nimm die Form `fr_CA`.
2. Übersetze in der neuen Datei den Text hinter jedem `=`. Ändere die Schlüssel vor dem `=` nicht.
3. Behalte jeden Platzhalter `{1}`, `{2}` im übersetzten Text.
4. Setze `_name` auf den Namen der Sprache in dieser Sprache, zum Beispiel `Français`.
5. Setze `_flag` auf den Namen des Flaggenbilds ohne `.svg`, zum Beispiel `fr`.
6. Lege das Flaggenbild als `package/app/waf/flags/<flag>.svg` ab.
7. Führe `sh tests/check-i18n.sh` aus.
8. Korrigiere jede Zeile, die mit `FAIL` beginnt. Wiederhole Schritt 7, bis das Skript „check-i18n: 0 problem(s)“ ausgibt.

Nach der nächsten Installation zeigt der Sprach-Dialog der App die neue Sprache. Mit `lang=auto` nutzt das Paket sie auf jedem Kindle, dessen Systemsprache zum Code passt.

**Was `tests/check-i18n.sh` prüft:**

- Jede Sprachdatei hat `_name` und `_flag`, und das Flaggenbild existiert.
- Jeder Schlüssel aus `en.txt` steht in jeder anderen Sprachdatei, mit denselben Platzhaltern.
- Keine andere Sprachdatei hat einen Schlüssel, der nicht in `en.txt` steht.
- Jeder Schlüssel in `msg KEY` in den Skripten und in `t("KEY")` in `app.js` steht in `en.txt`.

Eine fehlende Übersetzung ist in der Prüfung ein Fehler. Auf dem Kindle fällt ein fehlender Text auf Englisch zurück.

**Einen Text hinzufügen:** Trage den Schlüssel in `en.txt` und in jede andere Sprachdatei ein. Führe danach `sh tests/check-i18n.sh` aus.

## Bauen

```sh
sh tools/build.sh
```

Das Ergebnis liegt in `dist/`:

- `kindle-tailscale_<version>.kpkg`: das Paket, mit Besitzer 0/0 gepackt, damit kein Benutzername des Build-Rechners darin steht. `tools/build.sh` fügt `LICENSE`, `NOTICE.md` und `THIRD_PARTY.md` aus dem Repository in den obersten Ordner des Pakets ein und bricht ab, wenn eine davon oder `kmod/LICENSE-GPL-2.0` fehlt.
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

## tun.ko für einen neuen Kernel bauen

Ein Kindle ohne TUN im Kernel braucht ein Modul für seinen genauen Kernel-Build. `tools/kmod/build-tun.sh` baut es aus Amazons GPL-Quellen in einem Container.

**Eingaben:**

- der Geräte-Bericht `device-report.tar.gz` vom Kindle, siehe [compatibility.md](compatibility.md). Das Skript liest `proc_version`, `uname_r`, `config.gz` und die Module in `modules/`.
- die URL von Amazons GPL-Quellarchiv für die Firmware des Geräts. Amazon listet die Archive unter https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720.
- die MD5 dieses Archivs. Sie ist das S3-ETag, das Amazons Server für das Archiv schickt.

**Braucht:** `docker` oder `podman`, `curl`, `python3`, GNU `nm`, `md5sum`, `sha256sum`. Der Container ist Ubuntu 16.04 mit `gcc-arm-linux-gnueabihf` (GCC 5.4.0), siehe `tools/kmod/Dockerfile`.

> **Achtung:** Ein Modul, das nicht zum Kernel passt, kann den Kindle einfrieren. Lade das Modul vor einem Release auf einem Gerät mit diesem Kernel-Build und prüfe, dass die App „Modus: tun“ zeigt. Das Modul des Paperwhite 4 hatte diesen Test, siehe seine `SOURCE.txt`.

1. Speichere den Geräte-Bericht auf dem Computer, zum Beispiel als `device-report.tar.gz`.
2. Starte das Skript:
   ```sh
   sh tools/kmod/build-tun.sh device-report.tar.gz <SOURCE_URL> <SOURCE_MD5>
   ```
3. Warte, bis das Skript „written:“ und den neuen Ordner ausgibt.
4. Lies die 3 Zeilen von `verify-crcs.py` darüber. Jede Zeile mit „different“ muss 0 zeigen.
5. Teste das Modul auf einem Gerät mit diesem Kernel-Build.
6. Trage das Ergebnis des Tests in `SOURCE.txt` im neuen Ordner ein.
7. Führe `sh tests/run.sh` aus.

**Was das Skript tut:**

1. Es entpackt den Bericht nach `tools/kmod/work/report/`.
2. Es lädt das Quellarchiv nach `tools/kmod/work/src/`, falls es dort noch nicht liegt, und prüft die MD5. Eine falsche MD5 beendet das Skript.
3. Es entpackt das `linux-*.tar.*` aus dem Archiv.
4. Es nimmt `config.gz` aus dem Bericht als `.config` und setzt `CONFIG_TUN=m` mit `scripts/config`.
5. Es baut die Kernel-Objekte im Container mit `make -k`. Das Kernel-Image selbst muss nicht linken, denn Amazons Archiv fehlen einige Dateien.
6. `verify-crcs.py symvers` schreibt eine `Module.symvers` aus den `__crc_`-Symbolen der gebauten Objekte.
7. Es baut `tun.c` als externes Modul und entfernt die Debug-Daten mit `strip --strip-debug`.
8. `verify-crcs.py check` vergleicht das Modul mit dem Bericht. Ein Unterschied beendet das Skript.
9. Es schreibt den Ordner `package/kmod/<uname -r>_<id>/` mit `tun.ko`, `proc_version`, `sha256` und `SOURCE.txt`. `<id>` sind die ersten 8 Hex-Zeichen der SHA-256 des `/proc/version`-Texts.

**Was `verify-crcs.py check` prüft:**

- Die vermagic von `tun.ko` gleicht der vermagic eines Moduls aus dem Bericht.
- Jede Symbol-Version (CRC) des Baus, die auch die Module des Berichts nutzen, gleicht dem Wert auf dem Gerät.
- Jeder Import von `tun.ko`, den auch die Module des Berichts importieren, hat dieselbe CRC wie auf dem Gerät.
- Kein Import von `tun.ko` hat die CRC 0.
- `module_layout` ist unter den Importen, die es gegen das Gerät geprüft hat.

Scheitert eine Prüfung, gibt das Skript „ERROR“ und die Symbole aus und endet mit Exit-Code 1. Es schreibt dann nichts nach `package/kmod/`. Hat der Bericht keine Module, scheitert die Prüfung mit „no reference modules in the report“.

Das Skript arbeitet in `tools/kmod/work/`. Das geladene Quellarchiv bleibt dort für den nächsten Lauf. Committe diesen Ordner nicht.

## Release

1. Version in `package/manifest.json` erhöhen.
2. `CHANGELOG.md` ergänzen.
3. Prüfen, testen, bauen.
4. Die Dateien in `dist/` und das entpackte Paket nach persönlichen Daten durchsuchen: E-Mail-Adressen, Heimatpfade, echte IP-Adressen, Tailnet-Namen.
5. Commit, Tag `v<version>`, Release mit `dist/kindle-tailscale_<version>.kpkg`, `dist/kts-install.sh` und dem Ordner `dist/repo` als ZIP.
