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
| optional: `node` | Tests der App-Seite (`tests/kit-web.js`, `tests/app-web.js`) und dass `i18n.js` gültiges JavaScript ist |
| optional: Python `Pillow`, `rsvg-convert`, DejaVu Serif | Das App-Symbol und die Kacheln der Quick Actions mit `sh tools/icons.sh` zeichnen (ruft `tools/make-icon.py` auf; Symbole in `tools/icons/`: `tailscale.svg` und `qa-*.svg`), und der Test, dass die Symbole aus ihren Quellen stammen |
| optional: ein Checkout von kindle-devkit | Den App-Bausatz mit `tools/sync-appkit.sh` erneuern |
| optional: ein Kindle mit SSH | Test auf echter Hardware |

`tools/dev-requirements.tsv` nennt jedes Werkzeug der Prüfungen mit der niedrigsten Version, der Version im Entwicklungs-Container, was ohne es übersprungen wird, und den Paketen für Arch und Debian. `sh tools/dev-check.sh` zeigt, welche davon dieser Rechner hat (siehe „Alle Prüfungen in einem Lauf“ unten).
| optional: `docker` oder `podman`, `curl`, `python3`, GNU `nm` | `tun.ko` für einen neuen Kernel bauen, siehe unten |

## Stilregeln

- Nur POSIX-sh. Die Skripte laufen in busybox ash. Keine Bash-Erweiterungen wie `[[ ]]`, `local`, Arrays oder `$'…'`.
- Jede Ausgabe für den Bildschirm geht über `msg KEY ARG …`. Jeder Schlüssel braucht eine Zeile in `package/i18n/en.txt` und in jeder anderen Sprachdatei.
- Alle absoluten Pfade beginnen mit `$KT_ROOT`. Die Tests setzen diese Variable auf einen Testordner.
- `settings.txt` wird nie mit `.` eingelesen, nur über `setting` und `get`.
- `install.sh` und `uninstall.sh` enden immer mit 0.
- Die App-Seite in `package/app/waf/` nutzt nur ES5. Der Kindle zeigt sie mit WebKit 534. Ihre Texte stehen in den Sprachdateien, mit der Vorsilbe `app.`. `app.js` liest sie mit `t("key")` (`AK.t` des Bausatzes). Nur feste Schlüssel nutzen, damit `tests/check-i18n.sh` sie sieht.
- Touch: Knöpfe nur mit `AK.bindPress` des App-Bausatzes, nie eigene `click`-, `mousedown`- oder `touchstart`-Handler; nie `disabled` (`AK.setActive`); kein `kindle:gestures`-Block in `config.xml`. Der Bausatz scrollt die Seite mit dem Finger und löst einen Knopf bei `mouseup` aus. Zeichen, die der Kindle-Schrift fehlen (zum Beispiel der Stift U+270E), sind SVG-Bilder. Siehe [architecture.md](architecture.md).
- Der App-Server `appkit/server.sh` nimmt nur die Aktionen an, die `app_route` in `app/api.sh` kennt. Eine neue Aktion braucht einen Eintrag dort und einen Test. Pfade und anderer Text kommen hex-kodiert (`AK.hex` in der Seite, `param_hex` im Server).
- Der App-Bausatz in `package/appkit/` wird hier nicht geändert. Eine Korrektur gehört nach kindle-devkit; danach den Bausatz mit `sh tools/sync-appkit.sh <kindle-devkit-Checkout> [Commit]` kopieren. Das Skript kopiert auch `tools/make-icon.py` und `tests/kit-web.js` und schreibt `tools/appkit.sha256`; `tests/run.sh` prüft die Kopie dagegen (`sh tools/sync-appkit.sh --check`).

## Prüfen und testen

```sh
shellcheck -s sh -x package/*.sh package/app/api.sh package/appkit/*.sh package/scriptlets/*.sh tools/build.sh tools/sync-appkit.sh
sh tests/run.sh
sh tests/check-i18n.sh
sh tests/check-docs.sh
```

### Alle Prüfungen in einem Lauf

```sh
sh tools/dev-check.sh            # welche Werkzeuge da sind, welche Tests ohne die anderen entfallen
sh tools/check-all.sh --fast     # statische Prüfungen, etwa 15 s
sh tools/check-all.sh            # --full: auch zweimal tests/run.sh, etwa 6 min
sh tools/check-all.sh --strict   # ein übersprungener Test zählt als Fehler (CI)
```

`tools/dev-check.sh` liest `tools/dev-requirements.tsv` und zeigt jedes Werkzeug mit seiner Version, oder was fehlt und welche Tests ohne es übersprungen werden. Es endet mit 1, wenn ein Pflicht-Werkzeug fehlt.

`tools/check-all.sh` führt alle Prüfungen aus und endet mit einer Zusammenfassung: jeder Schritt mit seiner Zeit, die bestandenen, fehlgeschlagenen und übersprungenen Tests und der Grund jedes Überspringens. Die Profile:

- `--fast`: `tools/dev-check.sh`, `shellcheck` (der Befehl oben, und die übrigen Skripte mit Schwere warning), `ruff` mit `tools/dev/ruff.toml`, `actionlint` für `.github/workflows/`, die Versionen des Containerfile, `tests/check-i18n.sh`, `tests/check-docs.sh`, der kopierte App-Bausatz, die gemeinsamen Dateien (unten), `tests/emulator/selftest.py`.
- `--full` (Standard): `--fast` und `tests/run.sh`, einmal mit busybox 1.28.3 und einmal mit busybox 1.34.1 als `BUSYBOX`. Kindles mit Firmware 5.11 bis 5.15 haben busybox 1.28.3, Firmware 5.16 bis 5.19 hat 1.34.1 (im Emulator gelesen). `sh tools/dev/build-busybox.sh 1.28.3 ~/.local/opt/busybox-1.28.3` baut eine (statisch, von busybox.net, per SHA-256 geprüft); `tools/check-all.sh` findet sie dort, in `/opt` oder in `KINDLE_BUSYBOX_DIR`.
- `--emu`: `--full` und `tests/emulator/run.sh` (nach `tests/emulator/setup.sh`). In der CI nicht Teil von `--strict`: es braucht 15 bis 30 min und einige GB RAM; der nächtliche Timer in `tests/emulator/ci/` führt es aus. `--emu` nimmt die optionalen Szenarien `ts_headscale` und `ts_shortlink` dazu (`run.sh --with-optional`; ohne podman übersprungen), die nächtliche Matrix nicht.

Jeder Testblock, der nicht laufen kann, schreibt `skip - GRUPPE: needs WERKZEUG`, und die letzte Zeile von `tests/run.sh` zählt sie („666 passed, 0 failed, 0 skipped“). `--strict` macht jedes Überspringen zum Fehler, auch eine fehlende busybox oder ein fehlender kindle-devkit-Checkout. Ohne `ruff` oder `actionlint` im `PATH` nutzt `tools/check-all.sh` die festgelegte Version über `uvx`, wenn es installiert ist.

Die Symbol-Tests vergleichen die PNG-Dateien Byte für Byte. Die eingecheckten PNGs entstanden unter Arch Linux: Pillow 13, komprimiert von zlib-ng-compat 2.3.3, die Namen gezeichnet mit dem DejaVu Serif Bold aus `ttf-dejavu` 2.37+18+g9b5d1b2f. Eine andere zlib ergibt dieselben Pixel in anderen Bytes, Pillow 10.2 (Ubuntu 24.04) setzt Text an eine gebrochene Position anders, und Debians DejaVu 2.37 hat für einige Buchstaben andere Umrisse; damit schlagen diese Tests fehl. `tools/dev-check.sh` zeigt es in den Zeilen `pillow`, `zlib-ng-compat` und `dejavu-arch-build`; der Container hat alle drei.

**Entwicklungs-Container.** `tools/dev/Containerfile` (Ubuntu 24.04) hat jedes Werkzeug von `--full` in einer festen Version: Ubuntu-Pakete aus einem datierten Snapshot, `shellcheck`, `ruff`, `actionlint` und `node` von ihren Release-Seiten, busybox 1.28.3 und 1.34.1 und zlib-ng aus den Quellen gebaut, jeder Download per SHA-256 geprüft. Darin läuft `tools/check-all.sh --strict` ohne übersprungenen Test:

```sh
podman build -t kindle-dev -f tools/dev/Containerfile tools/dev
podman run --rm --userns=keep-id -v "$PWD:/src/kindle-tailscale:Z" -v "$PWD/../kindle-devkit:/src/kindle-devkit:Z" \
    -w /src/kindle-tailscale kindle-dev sh tools/check-all.sh --strict
```

Der zweite Befehl bindet auch den kindle-devkit-Checkout daneben ein, für die gemeinsamen Dateien. `.github/workflows/check.yml` macht dasselbe bei jedem Push auf `main` und jedem Pull Request, mit dem Image im Cache zwischen den Läufen.

**Gemeinsame Dateien.** `tools/dev-check.sh`, `tools/check-all.sh`, `tools/dev-requirements.tsv`, `tools/sync-devtools.sh`, `tools/dev/` und `.github/workflows/check.yml` sind in kindle-tailscale und kindle-devkit gleich. Ändere sie in kindle-devkit, führe dort `sh tools/sync-devtools.sh --write` aus, committe, und kopiere sie hierher mit `sh tools/sync-devtools.sh <kindle-devkit-Checkout> [Commit]`. `sh tools/sync-devtools.sh --check [<kindle-devkit-Checkout>]` (Teil von `--fast`) schlägt fehl, wenn eine Datei nur in einem Repository geändert wurde.

`tests/run.sh` baut für jeden Test einen falschen Kindle in einem Temp-Ordner. Platzhalter-Programme ersetzen `tailscale`, `tailscaled`, `uname`, `df`, `curl`, `ps`, `mntroot`, `iptables`, `lipc-set-prop`, `lipc-get-prop`, `sqlite3`, `tcpsvd`, `setsid`, `insmod`, `rmmod`, `modprobe`, `mknod` und `pidof`. Für den KOReader-Proxy bauen die Tests einen falschen KOReader-Ordner. Sein `luajit` ruft das `luajit` des Computers auf, und ein kleiner Ersatz vertritt `frontend/dump.lua`. Kein Test verändert das echte System.

Die Tests sind in Gruppen geordnet:

| Gruppe | Prüft |
| --- | --- |
| lib | Einstellungen lesen, Prüfungen, Kernel-Check |
| install | Installation, App-Eintrag, Registrierung der App-Seite, Download und Prüfsumme |
| start | Start, Stop, Status, Anmelde-Link, Auth-Key, Moduswahl |
| autostart | Autostart-Job und Notschalter; der Job ist Byte für Byte `tests/fixtures/kts-autostart.conf` (der Job von 0.7), und ein vorhandener Job wird nicht neu geschrieben |
| upgrade from 0.7.1 | Mit `tests/fixtures/settings-0.7.1.txt`, dem Job von 0.7 und zwei Quick Actions: Einstellungen, Job und Scriptlets bleiben Byte für Byte; Taildrop bleibt in `documents/`; eine neue Installation nutzt `/mnt/us/taildrop`; angenommene und abgelehnte Taildrop-Ordner |
| uninstall | Deinstallation, Upgrade, Neustart von Tailscale nach dem Upgrade |
| stale PID file | `daemon_pid` findet das laufende tailscaled und repariert die PID-Datei |
| TUN module and DNS | Die Reihenfolge von `tun_ready`: TUN im Kernel (`/proc/misc`, `CONFIG_TUN=y`), ein TUN-Modul des Systems (geladen, oder `tun.ko` unter `/lib/modules` mit `modprobe`), erst dann ein Modul des Pakets; `tun_module` `auto`, `custom`, `off` (auch `rmmod` eines Moduls des Pakets, das die Einstellung nicht mehr erlaubt); `kmod-fetch` lädt nichts, wenn das System TUN hat oder bei `off`; `ko_is_elf`, `ko_vermagic` und `ko_versions` am echten PW4-`tun.ko` (110 Importe, dieselbe Liste wie ein ELF-Leser in Python), `kernel_modinfo` und `ko_fits` mit Kopien davon als „System-Module“ und mit geänderten Kopien (`tests/ko-variant.py`: eine andere CRC, eine andere vermagic); das PW4-Modul lädt auf einer `/proc/version` von 5.18.1.1.1 ohne Download (Grund `compatible`) und nicht mit einer anderen CRC; `kmod_custom_store` lehnt eine Textdatei, eine andere vermagic und andere CRCs ab und nimmt ein passendes Modul; Index-Format 2 mit `vermagic` und `imports`: `kmod-fetch` nimmt das Modul von 5.18.1 für 5.18.1.1.1, nicht mit einem anderen `module_layout`; ein Modul für genau diesen Build lädt bei richtiger SHA-256, das mitgelieferte Modul des Paperwhite 4 passt zu seiner Datei `sha256`, `dns_apply` setzt `100.100.100.100` an den Anfang und behält den Server des WLANs, `dns_restore` spielt die Datei des WLANs zurück, `mode=auto` ist der Standard; die TUN-Gründe `ok`, `builtin`, `no_match`, `checksum`, `insmod_failed`, `not_tried`; `kmod-fetch` mit falscher `/proc/version` und einem `file://`-Modul-Index von `tools/kmod/make-index.sh`: ein gutes Modul wird gespeichert und dann geladen, ein Modul mit falscher Prüfsumme, ein Asset-Name mit Pfad, ein anderes Index-Format und ein fehlender Index speichern nichts; die Standard-Adresse des Index; Werte von `kmod_url`; der Index, den `tools/kmod/make-index.sh` aus `package/kmod/` schreibt, gelesen von `kmod-fetch` auf einem falschen Kindle mit der `/proc/version` des Paperwhite 4; die Datei `version` im Geräte-Bericht; die Bau-Werkzeuge: Namen der mitgelieferten Ordner `<uname -r>_<Kennung>`, die Zeilen von `sources.tsv` und `firmware.tsv`, `tools/kmod/make-index.sh` (Inhalt, zweimal dieselben Bytes, Abbruch bei falscher Prüfsumme oder falschem Ordnernamen), `tools/kmod/build-tun.sh` lehnt Berichte mit anderen Dateien, Links oder einem Quell-Schlüssel eines anderen Builds ab, `kimage.py` und `tools/kmod/report-from-firmware.sh` an einem kleinen falschen Firmware-Paket |
| TUN start and the library tile | `launch.sh start` im TUN-Modus (mit `/dev/net/tun` als Link auf `/dev/null`) endet durch eine Pipe, während der DNS-Wächter läuft, mit busybox ash, wenn der Rechner es hat (`BUSYBOX`, `busybox` im `PATH` oder `/usr/lib/initcpio/busybox`); kein Skript des Pakets startet eine Shell-Funktion im Hintergrund; Stop beendet den Wächter; ohne Netfilter keine `iptables`-Regel und eine Zeile im Log |
| taildrop and device name | Taildrop wartet mit `--wait`, liest die Bibliothek nur bei einem Ordner in `documents/` neu ein, Ablehnung mit ACL-Tag, angenommene und abgelehnte Gerätenamen |
| settings | `set_setting` und `json_str` |
| updates | Update, Gesundheitsprüfung, automatische Rückkehr nach einer gescheiterten Version, Rollback ohne Download, Pause des automatischen Updates, 2 gespeicherte Versionen, automatisches Update einmal pro Woche und mit `auto_update=off` |
| KOReader proxy | Ablehnung, solange KOReader läuft, Setzen und Zurückspielen des Proxys, andere Einstellungen bleiben, Sicherung mit Zeitstempel, 5 Sicherungen, beschädigte Einstellungsdatei, OPDS-Adressen ohne Passwörter, KOReader nicht installiert |
| languages | `lang=auto` mit und ohne passende Sprachdatei, Platzhalter, Rückfall auf den Schlüssel, `write_i18n_js`, `tests/check-i18n.sh` |
| quick actions | `quick-on`, `quick-off`, Listen wie `start,status`, abgelehnte Listen, Upgrade mit ausgeblendeten Quick Actions |
| app server | `appkit/server.sh` mit `app/api.sh`: Token, `Host`, `Origin`, Methode, feste Aktionen, Jobs und 409, Listen für Quick Actions, `probe`, `done`, `catalogs`, `set` mit `hostname`, `mode` und `taildrop_note`, `set` von `taildrop_dir` mit Hex-Pfad, `dirs`, `mkdir` und `rename` (Bausatz 2), `set` von `tun_module`, die Status-Felder zu TUN und Kernel, `kofiles` und `kouse`, `cancel` eines Taildrop-Jobs |
| app launch | `launch.sh app` und `app-watch`: Sitzung, Port, Token, Start und Ende des Servers, eine neuere Sitzung bleibt |
| app page | `app.js` ist gültiges JavaScript; `tests/kit-web.js` (die Tests des Bausatzes für `appkit.js`: Tippen, Wischen, Mausrad-Schritt, Textfelder, Dialoge, Ladebildschirm, Ordnerwahl); `tests/app-web.js` (die Tailscale-Seite auf dem Bausatz in einer Ersatz-Seite: Ladebildschirm, Stift am Gerätenamen und am Taildrop-Ordner, Dialog für den Taildrop-Ordner mit Textfeld und Ordnerwahl, der Hinweis für alte Installationen, Einrichtungs-Assistent mit **Gerätenamen ändern**, Quick Actions, Modus, Sprache, Abmelden, Versionen, Anmelde-Karte, „keine Verbindung“ nach 10 s; der Ladebildschirm im HTML; **Ordner wählen …** im Hinweis öffnet den Ordner-Dialog von **Ändern** (der Fehler aus dem Fingertest von 0.8.0); Neuer Ordner und Umbenennen in der Ordnerwahl; Abbrechen kehrt sofort zurück (onCancel); die Einstellungen mit dem Zahnrad: TUN-Grund in Worten, `tun_module`, eigenes `tun.ko` mit Dateiliste, vermagic und Ablehnung; der Hinweis zu einem fehlenden eigenen Modul; der Text der Geräte-Regel); der kopierte Bausatz passt zu `tools/appkit.sha256`; keine eigenen Ereignis-Handler in `app.js`; Schritt `mode` im Einrichtungs-Assistenten; Bibliothekskachel 477 × 729 und App-Symbol 240 × 240, gemacht aus `tools/icons/tailscale.svg`; die 7 Kacheln der Quick Actions, gemacht von `tools/icons.sh` aus `tools/icons/qa-*.svg` mit dem App-Symbol als Abzeichen, jede eigen, die Stellen der Markierungen der Bibliothek weiß; das Paket-Archiv (kein Eintrag mit `./` oder `/` vorne, Besitzer 0/0, zweimal dieselben Bytes); GPL-Text neben `tun.ko`; rechtliche Dateien im Build; kein `kindle:gestures`; kein `disabled` |

Neu in 0.9.0: die TUN-Reihenfolge des Systems, die Modul-Prüfung nach vermagic und CRCs, das eigene Modul, Index-Format 2, die Gruppe TUN start and the library tile, die Einstellungsseite, die Kacheln der Quick Actions und das Paket-Archiv. Die Suite hat 586 Tests, 200 davon aus `tests/kit-web.js` und `tests/app-web.js`. Manche Tests brauchen optionale Werkzeuge. Ohne sie überspringt die Suite diese Tests:

- ohne `luajit`: die 15 Tests des KOReader-Proxys, die die Werkzeuge von KOReader brauchen
- ohne `python3`: die JSON-Prüfung des App-Servers
- ohne `node`: die JavaScript-Prüfung von `i18n.js`, `tests/kit-web.js`, `tests/app-web.js` und die JavaScript-Prüfung von `app.js`
- ohne `bash` oder GNU `tar`: die Tests von `tools/kmod/make-index.sh` und der Berichtsprüfung von `tools/kmod/build-tun.sh`; ohne `python3` auch die von `kimage.py`; ohne `lzop`, `debugfs` oder `mke2fs` die von `tools/kmod/report-from-firmware.sh`
- ohne Pillow: die Größenprüfung der Symbole; ohne `rsvg-convert` oder DejaVu Serif: die Prüfung, dass die Symbole aus der Quelle stammen
- ohne `python3`: die Modul-Prüfungen mit geänderten Kopien (`tests/ko-variant.py`); ohne GNU `tar`: die Prüfungen des Paket-Archivs
- ohne busybox: der Pipe-Test von `launch.sh start` läuft mit der Shell des Rechners (bash behält keine Kopie der Ausgabe und zeigte den alten Fehler nicht)

`tools/check-all.sh` listet diese übersprungenen Tests; `tools/dev-check.sh` zeigt vorher, welche Werkzeuge fehlen.

Die Server-Tests schicken eine fertige HTTP-Anfrage über stdin an `appkit/server.sh`. Sie brauchen kein Netz.

`tests/check-i18n.sh` prüft die Sprachdateien, siehe „Sprachen“ unten. `tests/check-docs.sh` prüft, dass alle in der Doku genannten Scriptlet-Namen, Einstellungen und Paketdateien existieren.

Die Tests laufen auch auf dem Kindle:

```sh
scp -r package tests kindle:/tmp/kts/
ssh kindle 'cd /tmp/kts && sh tests/run.sh'
```

Auf dem Kindle nutzen die KOReader-Tests `/mnt/us/koreader/luajit`, wenn es kein anderes `luajit` gibt.

### Emulator-Tests

`tests/emulator/` führt das Paket auf emulierten Kindles mit Amazons Firmware und einem echten Jailbreak aus (eink-emulator, ein QEMU-Fork): Installation mit KPM, Modus userspace und TUN, die Bibliotheks-Kacheln über den Starter des Jailbreaks, die App im Browser der Firmware, Autostart nach einem Neustart, Upgrade, Deinstallation. Emulator und Firmware gehören nicht zu diesem Repository; `tests/emulator/setup.sh` holt sie in festgelegten Versionen nach `~/.cache/kindle-emu`.

```sh
tests/emulator/setup.sh       # einmal, etwa 20 min
tests/emulator/run.sh         # etwa 30 min, Exit 0 = alles bestanden
```

Voraussetzungen, Szenarien, die Firmware-Matrix (`tests/emulator/matrix.py`) und die Laufzeiten stehen in `tests/emulator/README.md` (Englisch).

Eine echte Anmeldung ohne Tailscale-Konto (ein Wegwerf-Headscale auf 127.0.0.1, im Gast über einen umgekehrten SSH-Tunnel erreichbar) und die Werkzeuge für die Bilder und Animationen der README stehen in `tools/headscale/README.md` (Englisch, mit deutschem Teil). Nie einen echten Kindle oder ein echtes Tailnet aufnehmen.

## Sprachen

Jede Sprache ist eine Datei in `package/i18n/`. Die Skripte und die App nutzen dieselbe Datei. Eine neue Sprache braucht nur diese Datei und ein Flaggenbild. Am Code ändert sich nichts.

**Eine Sprache hinzufügen:**

1. Kopiere `package/i18n/en.txt` nach `package/i18n/<code>.txt`. Der Code ist der Sprachcode mit 2 Kleinbuchstaben, zum Beispiel `fr`. Für eine regionale Variante nimm die Form `fr_CA`.
2. Übersetze in der neuen Datei den Text hinter jedem `=`. Ändere die Schlüssel vor dem `=` nicht.
3. Behalte jeden Platzhalter `{1}`, `{2}` im übersetzten Text.
4. Setze `_name` auf den Namen der Sprache in dieser Sprache, zum Beispiel `Français`.
5. Setze `_flag` auf den Namen des Flaggenbilds ohne `.svg`, zum Beispiel `fr`.
6. Die Flaggenbilder gehören zum App-Bausatz, in `package/appkit/web/flags/`. Fehlt die Flagge dort, füge sie in kindle-devkit hinzu und kopiere den Bausatz neu (`tools/sync-appkit.sh`). Der Bausatz braucht auch eine Datei `package/appkit/i18n/<code>.txt` mit seinen Texten; ohne sie bleiben die Texte des Bausatzes englisch, und `tests/check-i18n.sh` meldet das.
7. Führe `sh tests/check-i18n.sh` aus.
8. Korrigiere jede Zeile, die mit `FAIL` beginnt. Wiederhole Schritt 7, bis das Skript „check-i18n: 0 problem(s)“ ausgibt.

Nach der nächsten Installation zeigt der Sprach-Dialog der App die neue Sprache. Mit `lang=auto` nutzt das Paket sie auf jedem Kindle, dessen Systemsprache zum Code passt.

**Was `tests/check-i18n.sh` prüft:**

- Jede Sprachdatei hat `_name` und `_flag`, und das Flaggenbild existiert.
- Jeder Schlüssel aus `en.txt` steht in jeder anderen Sprachdatei, mit denselben Platzhaltern.
- Keine andere Sprachdatei hat einen Schlüssel, der nicht in `en.txt` steht.
- Jeder Schlüssel in `msg KEY` in den Skripten und in `t("KEY")` in `app.js` steht in `en.txt`.
- Die Texte des App-Bausatzes (`package/appkit/i18n/`): Jede Datei des Bausatzes hat jeden Schlüssel seiner `en.txt` mit denselben Platzhaltern, jede Sprache der App hat eine Datei des Bausatzes, und jedes `kt("KEY")` in `appkit.js` existiert.

Eine fehlende Übersetzung ist in der Prüfung ein Fehler. Auf dem Kindle fällt ein fehlender Text auf Englisch zurück.

**Einen Text hinzufügen:** Trage den Schlüssel in `en.txt` und in jede andere Sprachdatei ein. Führe danach `sh tests/check-i18n.sh` aus.

## Bauen

```sh
sh tools/build.sh
```

Das Ergebnis liegt in `dist/`:

- `kindle-tailscale_<version>.kpkg`: das Paket, mit Besitzer 0/0 gepackt, damit kein Benutzername des Build-Rechners darin steht. Die Einträge haben kein `./` vorne (`manifest.json`, nicht `./manifest.json`): KPM 0.2.2, das jb.sh 2.2.1 installiert, lehnt `./manifest.json` ab; der Build bricht ab, wenn ein Eintrag mit `./` oder `/` beginnt. `DIST=<Ordner>` baut in einen anderen Ordner. `tools/build.sh` fügt `LICENSE`, `NOTICE.md` und `THIRD_PARTY.md` aus dem Repository in den obersten Ordner des Pakets ein und bricht ab, wenn eine davon oder `kmod/LICENSE-GPL-2.0` fehlt.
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

Ein Kindle ohne TUN im Kernel braucht ein Modul für seinen genauen Kernel-Build. `tools/kmod/build-tun.sh` baut es aus Amazons GPL-Quellen in einem Container. Der Workflow `build-tun.yml` führt dasselbe Skript auf GitHub aus, siehe „Auf GitHub bauen“ unten.

**Eingaben:**

- der Geräte-Bericht `device-report.tar.gz` vom Kindle, siehe [compatibility.md](compatibility.md), oder ein Bericht aus Amazons Firmware-Paket, siehe „Bericht aus einem Firmware-Paket“ unten. Das Skript liest `proc_version`, `uname_r`, `config.gz` und die Module in `modules/`. Es lehnt einen Bericht mit anderen Dateien, mit Links oder mit mehr als 10 MB ab. Hat der Bericht `firmware` und `version`, liest das Skript daraus den Build, zum Beispiel `5.18.1_4417610025`, und bricht ab, wenn der Quell-Schlüssel zu einem anderen Build gehört.
- der Schlüssel von Amazons GPL-Quellarchiv für die Firmware des Geräts in `tools/kmod/sources.tsv`, zum Beispiel `5.18.1_4417610025`. Die Tabelle enthält die direkte URL auf Amazons Server, die MD5 und die Größe. Statt eines Schlüssels nimmt das Skript auch die URL und die MD5 direkt.

**Die Tabelle `tools/kmod/sources.tsv`:** eine Zeile je Firmware-Build, Spalten durch ein TAB getrennt: `key`, `firmware`, `url`, `md5`, `size`, `devices`. Der Schlüssel ist die Firmware-Version und die Build-Nummer. Die Build-Nummer steht in `/etc/version.txt` des Kindle: `025-juno_1801_moonshine_rex-441761` heißt Build `4417610025`. Amazon listet die Archive unter https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720; die Seite zeigt eine Liste aus dem S3-Bucket `fireos-eink-src`. So kommt eine Zeile dazu:

1. Kopiere den Link des Archivs aus Amazons Liste.
2. Führe `curl -sI <URL>` aus. Das `ETag` ist die MD5, `Content-Length` die Größe.
3. Trage die Zeile ein und führe `sh tests/run.sh` aus. Die Tests prüfen das Format jeder Zeile.

**Braucht:** `docker` oder `podman`, `curl`, `python3`, GNU `nm`, `md5sum`, `sha256sum`. Der Container ist Ubuntu 16.04 mit `gcc-arm-linux-gnueabihf` (GCC 5.4.0) und `gcc-4.9-arm-linux-gnueabihf` (GCC 4.9.3), siehe `tools/kmod/Dockerfile`. Linux 4.1.15 wird mit GCC 5.4.0 gebaut (das mitgelieferte Modul des Paperwhite 4 entsteht byte-gleich neu). Eine Kernel-Quelle mit `include/linux/compiler-gcc4.h`, aber ohne `compiler-gcc5.h` (Linux 3.0.35 und 3.10.53 von Paperwhite 2 und 3, Kindle 7 und 8, Voyage, Oasis 1) baut nicht mit GCC 5; dort nimmt das Skript GCC 4.9, die Hauptversion von Amazons eigenen Kerneln.

> **Achtung:** Ein Modul, das nicht zum Kernel passt, kann den Kindle einfrieren. Bevor ein Modul ins Paket kommt, lade es auf einem Gerät mit diesem Kernel-Build und prüfe, dass die App „Modus: tun“ zeigt. Das Modul des Paperwhite 4 hatte diesen Test, siehe seine `SOURCE.txt`. Ein Modul nur für den Modul-Index (Ordner `kmod/`) braucht mindestens den Emulator-Test `ts_kmod` auf dieser Firmware (siehe „Modul-Index“ unten): `insmod`, TUN-Modus, eine echte Anmeldung und Verkehr über `tailscale0`.

1. Speichere den Geräte-Bericht auf dem Computer, zum Beispiel als `device-report.tar.gz`.
2. Starte das Skript:
   ```sh
   sh tools/kmod/build-tun.sh device-report.tar.gz 5.18.1_4417610025
   ```
3. Warte, bis das Skript „written:“ und den neuen Ordner ausgibt.
4. Lies die 3 Zeilen von `verify-crcs.py` darüber. Jede Zeile mit „different“ muss 0 zeigen.
5. Teste das Modul auf einem Gerät mit diesem Kernel-Build.
6. Trage das Ergebnis des Tests in `SOURCE.txt` im neuen Ordner ein.
7. Führe `sh tests/run.sh` aus.

**Was das Skript tut:**

1. Es prüft den Bericht und entpackt ihn nach `tools/kmod/work/report/`.
2. Es lädt das Quellarchiv nach `tools/kmod/work/src/`, falls es dort noch nicht liegt, und prüft die MD5. Eine falsche MD5 beendet das Skript.
3. Es entpackt das `linux-*.tar.*` aus dem Archiv (`linux-4.1.15.tar.gz`, `linux-3.0.35.tar.gz`; die Archive von 5.10.x nennen es `linux-rex.tar.gz`).
4. Es nimmt `config.gz` aus dem Bericht als `.config` und setzt `CONFIG_TUN=m` mit `scripts/config`.
5. Es baut die Kernel-Objekte im Container mit `make -k`. Das Kernel-Image selbst muss nicht linken, denn Amazons Archiv fehlen einige Dateien. Mit docker läuft der Container mit der Benutzerkennung des Aufrufers. Ein Kernel ohne `CONFIG_MODVERSIONS` (Linux 3.0.35 und 3.10.53) prüft nur die vermagic eines Moduls und hat keine CRCs zum Sammeln: Dort führt das Skript stattdessen `make modules_prepare` aus, wenige Sekunden. Vor Linux 3.7 fehlt `olddefconfig`; das Skript nimmt dann `oldnoconfig`, das für eine vollständige Konfiguration dasselbe tut.
6. `verify-crcs.py symvers` schreibt eine `Module.symvers` aus den `__crc_`-Symbolen der gebauten Objekte.
7. Es baut `tun.c` als externes Modul im Container-Ordner `/tunext` und entfernt die Debug-Daten mit `strip --strip-debug`. Der Pfad landet in `tun.ko`. Mit `/tunext` ergeben derselbe Bericht und dieselben Quellen ein byte-gleiches Modul.
8. `verify-crcs.py check` vergleicht das Modul mit dem Bericht. Ein Unterschied beendet das Skript.
9. Es schreibt den Ordner `package/kmod/<uname -r>_<id>/` mit `tun.ko`, `proc_version`, `sha256`, `config.gz`, `SOURCE.txt` und mit Schlüssel auch `firmware`. `<id>` sind die ersten 8 Hex-Zeichen der SHA-256 des `/proc/version`-Texts mit dem Zeilenende am Schluss. Für den Paperwhite 4 heißt der Ordner `4.1.15-lab126_a45d9def`. Die Variable `KMOD_OUT` setzt einen anderen Zielordner statt `package/kmod/`, `KMOD_WORK` einen anderen Arbeitsordner.

**Was `verify-crcs.py check` prüft:**

- Die vermagic von `tun.ko` gleicht der vermagic eines Moduls aus dem Bericht.
- Jede Symbol-Version (CRC) des Baus, die auch die Module des Berichts nutzen, gleicht dem Wert auf dem Gerät.
- Jeder Import von `tun.ko`, den auch die Module des Berichts importieren, hat dieselbe CRC wie auf dem Gerät.
- Kein Import von `tun.ko` hat die CRC 0.
- `module_layout` ist unter den Importen, die es gegen das Gerät geprüft hat.
- Hat der Bericht `kcrcs` (Berichte aus einem Firmware-Paket): Jeden Import von `tun.ko` exportiert der Kernel mit derselben CRC. Das ist die Prüfung, die `insmod` macht; sie deckt also alle 110 Importe ab, nicht nur die, die auch die Module des Berichts nutzen.
- Ein Kernel ohne `CONFIG_MODVERSIONS`: Weder seine Module noch `tun.ko` haben CRCs; geprüft wird nur die vermagic.

Scheitert eine Prüfung, gibt das Skript „ERROR“ und die Symbole aus und endet mit Exit-Code 1. Es schreibt dann nichts nach `package/kmod/`. Hat der Bericht keine Module, scheitert die Prüfung mit „no reference modules in the report“. `verify-crcs.py vermagic <Modul>` gibt die vermagic eines Moduls aus.

Das Skript arbeitet in `tools/kmod/work/`. Das geladene Quellarchiv bleibt dort für den nächsten Lauf. Committe diesen Ordner nicht.

### Bericht aus einem Firmware-Paket

Amazon bietet die Firmware jedes Kindle als Update-Paket `update_kindle_*.bin` an. Das Paket enthält den Kernel und das Root-Dateisystem mit allen Modulen. Der Bericht kann also daraus kommen statt von einem Gerät. `tools/kmod/report-from-firmware.sh` erstellt ihn:

```sh
sh tools/kmod/build-kindletool.sh          # einmal: baut KindleTool nach tools/kmod/work/
sh tools/kmod/report-from-firmware.sh update_kindle_all_new_paperwhite_v2_5.18.1.bin report.tar.gz
sh tools/kmod/build-tun.sh report.tar.gz 5.18.1_4417610025
```

**Braucht:** `python3`, `lzop`, `debugfs` (e2fsprogs), GNU `tar` und KindleTool. `tools/kmod/build-kindletool.sh` klont KindleTool (<https://github.com/NiLuJe/KindleTool>, GPL-3.0) auf einem festen Commit und baut es; dazu braucht es `git`, `make`, `gcc`, `pkg-config` und unter Debian oder Ubuntu `libarchive-dev nettle-dev zlib1g-dev`. Das Repository nutzt KindleTool nur als externes Programm und enthält keinen Code davon. Das gebaute Programm enthält `user@host` des Rechners, auf dem es gebaut wurde: Committe oder veröffentliche es nicht.

**Was das Skript tut:**

1. KindleTool entpackt das Paket: die Signatur-Hülle `SP01` um das Recovery-Paket `FB03`, dessen Inhalt `boot.img` und `rootfs.img.gz` enthält.
2. `tools/kmod/kimage.py` zerlegt das Android-`boot.img` (oder nimmt das U-Boot-`uImage` der älteren Pakete), entpackt den komprimierten Kernel (gzip, xz oder LZO mit `lzop`) und liest das Banner (`proc_version`) und die eingebaute Konfiguration (`config.gz`, wie `/proc/config.gz`). Mit `CONFIG_MODVERSIONS=y` liest `kimage.py kcrcs` auch die Export-Tabellen des Kernels selbst (`__ksymtab`, `__kcrctab`, `__ksymtab_strings`) und schreibt `kcrcs`: eine Zeile `NAME 0xCRC` je exportiertem Symbol, etwa 8300 bei Linux 4.1.15.
3. `debugfs` liest das Root-Dateisystem, ohne es einzuhängen: die Module aus `/lib/modules/<uname -r>/` (ohne die über 2 MB: Die Pakete von 5.10.x liefern `bcmdhd.ko` mit Debug-Daten, 7 MB, und ein Bericht darf 10 MB haben), die erste Zeile von `/etc/prettyversion.txt` (`firmware`) und die erste Zeile von `/etc/version.txt` (`version`).
4. Es schreibt den Bericht mit sortierten Namen und fester Zeit. Dasselbe Paket ergibt also immer dieselben Bytes. Die letzte Zeile nennt den Build, zum Beispiel `build 4417610025`.

Das Skript kann die i.MX-Pakete: mit einem Android-`boot.img` (Paperwhite 4, Kindle 10, Oasis 2 und 3) oder einem `uImage` (Paperwhite 2 und 3, Kindle 7 und 8, Voyage, Oasis 1). Andere Pakete, etwa von MediaTek-Geräten ab dem Kindle 11, enden mit einem Fehler. Der Platzbedarf liegt in der Spitze bei etwa dem 2,5-Fachen des Pakets. Für den Paperwhite 4 mit 5.18.1 gleicht der Bericht dem Geräte-Bericht: `proc_version`, `config.gz` und die Module des Geräte-Berichts sind byte-gleich, und das daraus gebaute `tun.ko` ist byte-gleich zum mitgelieferten.

**Die Tabelle `tools/kmod/firmware.tsv`:** eine Zeile je Paket, Spalten durch ein TAB getrennt: `key`, `model`, `firmware`, `url`, `sha256`, `size`, `source`. Der Schlüssel ist `<Modell>_<Firmware>`, zum Beispiel `pw4_5.18.1`. `source` ist der Schlüssel der passenden Zeile in `sources.tsv`. `tools/kmod/firmware-of.sh <Schlüssel>` gibt die Zeile aus. So kommt eine Firmware-Version dazu:

1. Lade das Paket einmal herunter, in einen leeren Ordner. Notiere `sha256sum` und `stat -c %s` der Datei.
2. Führe `tools/kmod/report-from-firmware.sh` darauf aus. Die letzte Zeile nennt den Build, zum Beispiel `build 4769680023`; mit der Firmware-Version ergibt das den Quell-Schlüssel `5.18.1.1.1_4769680023`.
3. Hat `sources.tsv` für diesen Schlüssel noch keine Zeile, trage sie zuerst ein, siehe oben.
4. Trage die Zeile in `firmware.tsv` ein und führe `sh tests/run.sh` aus. Die Tests prüfen, dass jede Zeile das richtige Format hat und eine Zeile von `sources.tsv` nennt.
5. Vergleiche den Bericht mit dem der vorigen Version, siehe das Beispiel unten. Nur wenn sich `proc_version` unterscheidet, braucht es einen neuen Eintrag; ein neues Modul nur, wenn sich die CRCs des Kernels für die Importe von `tun.ko` unterscheiden (siehe „Welche Kernel sich ein Modul teilen“ unten).

**Beispiel 5.18.1.1.1:** Das Paket 5.18.1.1.1 des Paperwhite 4 hat dieselbe Kernel-Konfiguration und dieselben 61 Module wie 5.18.1, byte-gleich. Nur die Bauzeit im Banner unterscheidet sich: `#1 SMP PREEMPT Thu May 21 05:14:34 UTC 2026` statt `Fri Mar 14 08:45:24 UTC 2025`. `/proc/version` hat damit eine andere SHA-256, und die App findet das Modul von 5.18.1 nicht mehr: 5.18.1.1.1 braucht einen eigenen Ordner in `package/kmod/` oder einen eigenen Eintrag im Modul-Index, nach einem `insmod`-Test auf einem Gerät mit 5.18.1.1.1. Der Workflow hat das Modul für 5.18.1.1.1 aus dessen eigenem Quellarchiv gebaut: Ordner `4.1.15-lab126_3e4c7426`, alle CRCs gleich den Modulen des Pakets, und das `tun.ko` ist byte-gleich zum Modul von 5.18.1.

### Auf GitHub bauen

Der Workflow `.github/workflows/build-tun.yml` baut das Modul auf `ubuntu-latest` ohne privilegierten Container. Die Eingabe `from` wählt die Herkunft des Berichts: `kmod-reports` (ein Geräte-Bericht) oder `firmware` (ein Paket aus `firmware.tsv`).

**Aus einem Firmware-Paket:** Starte den Workflow mit dem Schlüssel aus `firmware.tsv`; den Quell-Schlüssel nimmt er aus der Tabelle:

```sh
gh workflow run build-tun.yml --ref <Branch> -f from=firmware -f firmware=pw4_5.18.1
```

Der Workflow baut KindleTool mit `tools/kmod/build-kindletool.sh` (nach dem ersten Lauf im Actions-Cache), lädt das Paket, prüft Größe und SHA-256, erstellt den Bericht mit `tools/kmod/report-from-firmware.sh` und löscht das Paket. Danach baut er wie mit einem Geräte-Bericht. Die Zusammenfassung nennt die SHA-256 von Paket und Bericht und die Zeile `version`.

**Aus einem Geräte-Bericht:** Ein Nutzer schickt den Geräte-Bericht als Anhang an ein Issue. Diesen Anhang kann der Workflow nicht lesen: GitHub gibt Anhänge eines privaten Repositorys nur an einen angemeldeten Browser heraus, nicht an das `GITHUB_TOKEN` eines Workflows. Darum legt ein Maintainer den Bericht in den Branch `kmod-reports`:

1. Lade den Bericht aus dem Issue und sieh hinein: `tar -tzvf device-report.tar.gz`. Er darf nur `proc_version`, `uname_r`, `uname_m`, `config.gz`, `firmware`, `version`, `tun_state` und `modules/*.ko` enthalten.
2. Benenne ihn nach dem Modul-Ordner, `<uname -r>_<id>.tar.gz`, zum Beispiel `4.1.15-lab126_a45d9def.tar.gz`. `<id>`: `tar -xzOf device-report.tar.gz ./proc_version | sha256sum | cut -c1-8`.
3. Committe ihn in den Branch `kmod-reports` in den Ordner `reports/` und pushe den Branch. Beim ersten Mal legst du den Branch ohne Historie an: `git switch --orphan kmod-reports`.
4. Suche den Schlüssel der Firmware in `tools/kmod/sources.tsv`. Fehlt er, trage die Zeile zuerst ein, siehe oben.
5. Starte den Workflow: auf GitHub unter „Actions“, „build-tun“, „Run workflow“, oder mit
   ```sh
   gh workflow run build-tun.yml --ref <Branch> -f from=kmod-reports -f report=reports/4.1.15-lab126_a45d9def.tar.gz -f source=5.18.1_4417610025
   ```

Der Workflow prüft die Eingaben, holt den Bericht aus `kmod-reports` (oder erstellt ihn aus dem Firmware-Paket), lädt das Quellarchiv und prüft Größe und MD5, führt `tools/kmod/build-tun.sh` aus und danach noch einmal `verify-crcs.py check`. Das Quellarchiv bleibt unter seiner MD5 im Actions-Cache. Hat das Repository schon ein Modul für diesen Kernel, vergleicht der Workflow beide: Die vermagic muss gleich sein, und die Zusammenfassung sagt, ob die Bytes gleich sind. Das Artefakt `tun-<Ordner>` enthält `tun.ko`, `sha256`, `proc_version`, `config.gz`, `firmware`, `SOURCE.txt` und `verify-crcs.txt`. Es bleibt 30 Tage.

Ein Maintainer testet das Modul und übernimmt es per Pull Request: nach `package/kmod/<Ordner>/` (im Paket) nach einem `insmod`-Test auf einem echten Gerät, oder nach `kmod/<Ordner>/` (nur Modul-Index) nach mindestens dem Emulator-Test `ts_kmod`. Der Workflow vergleicht sein Modul mit dem in `package/kmod/` oder `kmod/`: „byte-identical“ ist die Prüfung, dass das committete Modul das ist, das Amazons Quelle ergibt.

**Alle Firmware-Schlüssel auf einmal** (jeder Lauf baut ein Modul; die Quellarchive bleiben im Actions-Cache):

```sh
for k in $(grep -v '^#' tools/kmod/firmware.tsv | cut -f1); do
    gh workflow run build-tun.yml --ref <Branch> -f from=firmware -f firmware="$k"
done
gh run list --workflow build-tun.yml --branch <Branch>
gh run download <Run-ID> -D <Ordner>     # das Artefakt tun-<Ordner>
```

**Kosten:** Für ein öffentliches Repository sind die Actions-Minuten frei; für ein privates zählen sie gegen die freien Minuten. Der erste Bau für den Paperwhite 4 auf GitHub dauerte 14 Minuten, 12 davon für die Kernel-Objekte. Das Quellarchiv belegt 394 MB im Cache. Ein Bau aus einem Firmware-Paket dauert etwa genauso lange: KindleTool 9 Sekunden, Download und Bericht etwa 20 Sekunden.

### Modul-Index

Jedes Release hat eine Datei `kmod-index.json` und je Modul ein Asset `tun-<Ordner>.ko`. Die App nutzt sie auf einem Kindle, der kein eigenes TUN hat und zu dem kein Modul im Paket passt. `tools/kmod/make-index.sh` schreibt beides:

```sh
bash tools/kmod/make-index.sh -o dist/kmod package/kmod kmod   # das Release
bash tools/kmod/make-index.sh -o dist/kmod pfad/zu/modulen     # aus entpackten Artefakten
```

`package/kmod/` enthält die Module im Paket, `kmod/` die nur für den Modul-Index. Das Skript nimmt jeden Unterordner mit `tun.ko`, `proc_version` und `sha256`, und jeden Unterordner mit `proc_version` und einer Datei `module`: dem Namen eines Modul-Ordners in einem der angegebenen Ordner. So ein Ordner ist ein anderer Kernel-Build, der dasselbe `tun.ko` nimmt; er bekommt einen eigenen Eintrag (damit die App ihn über die genaue `/proc/version` findet) mit dem Asset dieses Moduls. Es bricht ab, wenn `sha256` nicht zu `tun.ko` passt, wenn der Ordnername nicht `<uname -r>_<id>` ist oder wenn zwei Ordner für dieselbe `/proc/version` sind. Ohne `-o` gibt es den Index aus. Mit `-u <URL>` bekommt jeder Eintrag auch `url`. Die Ausgabe hat keinen Zeitstempel, und die Einträge sind nach `proc_version_sha256` sortiert. Dieselben Module ergeben also immer dieselbe Datei. Für `vermagic` und `imports` ruft es `tools/kmod/verify-crcs.py` auf (`python3`).

Format, Version 2 (seit 0.9.0):

```json
{
  "format": 2,
  "modules": [
    {
      "proc_version_sha256": "a45d9defef358fe9501a6b0060345e0d48f8901f888efab8467c429dad3f119a",
      "uname_r": "4.1.15-lab126",
      "firmware": "5.18.1",
      "vermagic": "4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8",
      "imports": "module_layout:d6000be0,register_netdevice:1736da79,...",
      "asset": "tun-4.1.15-lab126_a45d9def.ko",
      "sha256": "00bd15d1b314ad428d0f8bc68f637ccafea817190d9de8878c3fb67a5da5b75a",
      "size": 36044
    }
  ]
}
```

| Feld | Bedeutung |
| --- | --- |
| `format` | Version des Formats. 0.9.0 liest 1 und 2 und bricht bei einem anderen Wert ab; 0.8.0 liest nur 1. |
| `proc_version_sha256` | SHA-256 der Bytes von `/proc/version`, mit dem Zeilenende am Schluss, 64 Hex-Zeichen. Der Schlüssel für die genaue Suche. |
| `uname_r` | Kernel-Release wie `uname -r`. Nur zur Anzeige. |
| `firmware` | Firmware-Version aus `sources.tsv`. Darf leer sein. Nur zur Anzeige. |
| `vermagic` | Format 2: die vermagic von `tun.ko` (`verify-crcs.py vermagic`), ohne das Leerzeichen am Ende. |
| `imports` | Format 2: die Symbole, die `tun.ko` importiert, mit den CRCs des Kernels, für den es gebaut ist, aus seinem Abschnitt `__versions`, in dieser Reihenfolge: `name:crc` mit 8 kleinen Hex-Zeichen, durch Kommas getrennt (`verify-crcs.py imports`). Leer für eine Datei, die keine ELF-Datei ist. |
| `asset` | Dateiname des Moduls. Die Datei liegt im selben Release wie `kmod-index.json`. |
| `url` | Nur mit `-u`: volle URL des Moduls. Ohne sie nimmt die App `asset` relativ zur URL des Index. |
| `sha256` | SHA-256 des Moduls, 64 Hex-Zeichen. |
| `size` | Größe des Moduls in Bytes. |

Was die App damit tut, nur nach einem Knopfdruck des Nutzers:

1. Hat das System selbst TUN, oder steht `tun_module=off`: Ende, nichts wird geladen.
2. `/proc/version` in eine Datei kopieren und davon `sha256_of` bilden. Das Lesen von `/proc/version` liefert genau die Bytes, aus denen `proc_version_sha256` stammt.
3. `kmod-index.json` mit `fetch` laden und den Eintrag mit dieser `proc_version_sha256` suchen. Ohne ihn, und bei Format 2: der erste Eintrag, dessen `vermagic` die der System-Module ist und dessen `imports` zu den CRCs der System-Module passen (`module_layout` darunter), siehe „Welches Modul passt“ in [architecture.md](architecture.md). Kein Eintrag: kein Modul für diesen Kernel.
4. Das Modul laden, Größe und `sha256_of` prüfen. Bei einem Unterschied die Datei löschen und abbrechen; nichts wird geladen. Ein Modul, das über `vermagic` und `imports` gefunden wurde, muss auch selbst `ko_fits` bestehen.
5. Das Modul nach `/var/local/kindle-tailscale/kmod/` legen und erst dann `insmod` ausführen.

Das JSON hat einen Schlüssel und einen Wert je Zeile. Die App kann es also mit `sed` oder `awk` lesen. Die Reihenfolge der Schlüssel in einem Eintrag ist fest wie im Beispiel oben.

### Welche Kernel sich ein Modul teilen

Amazon baut den Kernel für jede Firmware neu, jede Firmware hat also ihre eigene `/proc/version`. Ein Modul passt trotzdem zu mehreren:

- **Linux 4.1.15** (`CONFIG_MODVERSIONS=y`): `insmod` vergleicht die CRC jedes Symbols, das das Modul importiert, mit der Tabelle des Kernels. Zwei Kernel mit derselben vermagic und denselben CRCs für alle Importe von `tun.ko` nehmen dasselbe Modul. Prüfe das mit dem Bericht der anderen Firmware: `python3 -I tools/kmod/verify-crcs.py check kmod/<Ordner>/tun.ko <entpackter Bericht> /nonexistent` muss ohne „ERROR“ enden und „different: 0, not exported: 0“ sagen. Die Paperwhite-4-Builds 5.13.7 bis 5.17.1.0.3 zum Beispiel nehmen alle das Modul von 5.17.1.0.3.
- **Linux 3.0.35 und 3.10.53** (ohne Modversions): Geprüft wird nur die vermagic, und die sagt nichts über den Aufbau der Strukturen des Kernels. Jeder Build bekommt ein Modul aus seiner eigenen Quelle; einen Ordner mit `module` nur, wenn seine eigene Quelle byte-gleich dasselbe `tun.ko` ergibt (Paperwhite 3 5.16.2.1.1 und Paperwhite 2 5.12.2.2).

Für einen geteilten Kernel-Build schreibe `kmod/<uname -r>_<id>/` mit `proc_version` (das Banner aus dem Bericht), `firmware`, `module` (der Name des Modul-Ordners) und einer `SOURCE.txt`, die die Prüfung nennt.

### Test im Emulator: ts_kmod

`tests/emulator/run.sh -m <Zeile> ts_install ts_kmod` (optionales Szenario, braucht podman) testet ein Modul des Index auf Amazons Firmware: Es kopiert den Index und seine Module in den Gast (`kmod_url=file:///...`), öffnet die App, prüft `tun_reason` `no_match`, tippt **Modul suchen** (`/api/kmod-fetch`) und prüft, dass das Modul für diese `/proc/version` gespeichert ist, dass `insmod` ging (`tun_reason` `ok`) und dass tailscaled im TUN-Modus läuft. Dann meldet es sich an einem Wegwerf-Headscale an (`tools/headscale/headscale.sh`) und schickt `tailscale ping`, ICMP und HTTP über `tailscale0` an einen zweiten Knoten im Gast, vermittelt vom DERP-Server des Headscale durch den SSH-Tunnel. Auf Linux 3.0 erlaubt es vorher den alten Kernel.

Der Index kommt aus `KTS_KMOD_SOURCE`: vorgegeben `dist/kmod` des Checkouts (`make-index.sh -o dist/kmod package/kmod kmod`), ohne ihn das Release der Paket-Version (das, was die App liest); für ein anderes veröffentlichtes Release dessen Download-Ordner, zum Beispiel `KTS_KMOD_SOURCE=https://github.com/rorar/kindle-tailscale/releases/download/v0.11.0`. Der Host lädt den Index und die Module (der Gast hat kein Internet). Die Szenario-Sets `kmod` und `oldkmod` von `run.sh` enthalten es, für Zeilen von `firmware.tsv`, die den Download jede Nacht testen.

## Release

1. Version in `package/manifest.json` erhöhen.
2. `CHANGELOG.md` ergänzen. Muss nach diesem Update der Kindle oder die App neu gestartet werden, die Markierung in den Abschnitt der Version setzen (HTML-Kommentare; siehe „Aktionen nach einem Update“ unten).
3. Prüfen, testen, bauen.
4. Die Dateien in `dist/` und das entpackte Paket nach persönlichen Daten durchsuchen: E-Mail-Adressen, Heimatpfade, echte IP-Adressen, Tailnet-Namen.
5. Den Modul-Index schreiben: `bash tools/kmod/make-index.sh -o dist/kmod package/kmod kmod`.
6. Die Release-Dateien prüfen: `cd dist/repo && sha256sum -c SHA256SUMS`. `tools/build.sh` schreibt dorthin, was KPM und die Update-Prüfung der App lesen: `manifest.v2.json`, `kindle-tailscale_<version>.kpkg`, `changes-<version>.txt` (der Abschnitt der Version aus `CHANGELOG.md` als reiner Text, „Was ist neu“ in der App) und `SHA256SUMS`.
7. Commit, Tag `v<version>`, das GitHub-Release zum Tag anlegen und als einzelne Dateien hochladen: jede Datei aus `dist/repo/` (nicht als ZIP: die App liest `releases/latest/download/manifest.v2.json`, und KPM findet die `.kpkg` daneben, weil die URL im Manifest relativ ist), `dist/kts-install.sh` und alle Dateien in `dist/kmod/` (`kmod-index.json` und `tun-*.ko`). Als neuestes Release markieren.
8. Prüfen: `curl -fsSL https://github.com/rorar/kindle-tailscale/releases/latest/download/manifest.v2.json` zeigt die neue Version; auf einem Kindle mit der Version davor bietet **Jetzt prüfen** in **App-Updates** sie an.

Für einen Test ohne Release `dist/repo/` auf den Kindle kopieren und `update_url=file:///mnt/us/ORDNER/manifest.v2.json` setzen; eine `file://`-Quelle braucht kein WLAN. Das Emulator-Szenario `ts_selfupdate` macht genau das (siehe `tests/emulator/README.md`).

### Aktionen nach einem Update

Ein Release kann der App sagen, was nach dem Update zu tun ist (App-Baukasten 3.1 von kindle-devkit, Einzelheiten in dessen `docs/appkit.md`, „Actions after an update“). Im Abschnitt der Version in `CHANGELOG.md`:

```markdown
## [0.12.0] - 2027-01-10

<!-- update-action: restart-device -->
<!-- update-reason: The new tun.ko is loaded only at the start. -->
<!-- update-reason-de: Das neue tun.ko wird erst beim Start geladen. -->
```

- `update-action`: `restart-device` (den Kindle neu starten), `restart-app` (die App schließen und wieder öffnen) oder `none` (wie keine Markierung). Alles andere bricht `tools/build.sh` ab.
- `update-reason` (Englisch) und `update-reason-de` (Deutsch): je eine kurze Zeile, freiwillig; ein Grund ohne Aktion bricht den Build ab. Nur veröffentlichte Abschnitte (`## [X.Y.Z]`) zählen.

`tools/build.sh` setzt einen Kopf vor `changes-VERSION.txt` (`Action: restart-device 0.12.0`, `Reason: …`, `Reason-de: …`, eine Leerzeile), eine `Action:`-Zeile je veröffentlichter Version mit Aktion, die neueste zuerst; ohne Markierung gibt es keinen. Die App nimmt die stärkste Aktion der Versionen, die sie überspringt. Vor dem Installieren zeigt sie einen schwarzen Hinweis („Nach diesem Update den Kindle neu starten.“) und fragt nach; danach steht oben im Banner **Bitte den Kindle neu starten, um das Update auf X abzuschließen.** mit **Neu starten**, und die Kachel in der Bibliothek trägt ein Warnzeichen, bis der Kindle neu gestartet wurde (eine andere Boot-ID) bzw. bei `restart-app` die App neu geöffnet wurde. Nur verwenden, wenn das Update ohne den Neustart nicht vollständig wirkt: Tailscale selbst startet `install.sh` bei Bedarf neu.
