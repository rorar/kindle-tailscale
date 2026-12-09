# Architektur

**Für wen:** Entwickler und Mitwirkende.
**Was du danach kannst:** Du verstehst, wie die Teile zusammenspielen, und weißt, warum das Paket so gebaut ist.

## Ablauf beim Öffnen der App

```text
Tippen auf "Tailscale" (documents/kts-app.sh)
  → sh_integration_launcher (Jailbreak) führt das Scriptlet als root aus
  → /var/local/kmc/bin/kpm launch kindle-tailscale app 2>/dev/null
  → launch.sh lädt lib.sh und ruft do_app auf:
      register_waf    kopiert app/waf/* nach /var/local/mesquite/kindle-tailscale/,
                      schreibt i18n.js aus package/i18n/*.txt (write_i18n_js)
                      und trägt io.github.rorar.kindletailscale in /var/local/appreg.db ein
      stoppt einen alten App-Server, löscht Ergebnisse alter Jobs, wenn keiner mehr läuft
      schreibt session.js mit Port (40000-49999) und Token (32 Hex-Zeichen)
      startet tcpsvd -c 4 -E 127.0.0.1 <port> sh app/server.sh
      lipc-set-prop com.lab126.appmgrd stop, dann start app://io.github.rorar.kindletailscale
      startet den Wächter: launch.sh app-watch <Server-PID> <port>
      wartet bis zu 15 s, bis die App vorne ist, dann endet das Scriptlet
  → mesquite zeigt index.html. Sie lädt session.js, i18n.js, qrcode.js, app.js.
    Bis zum ersten Status: Ladebildschirm (icons/app.png, 3 Punkte, ein Schritt alle 600 ms),
    app.js fragt /api/status alle 2 s ab. 10 s keine Antwort: „keine Verbindung“.
    Danach fragt app.js /api/status alle 10 s ab, während einer Aktion oder Anmeldung alle 2,5 s.
    Hat der Status ein anderes onboarding als done, öffnet app.js den Einrichtungs-Assistenten.
  → do_app_watch fragt alle 2 s com.lab126.appmgrd activeApp ab.
    App nicht mehr vorne oder 30 Minuten vorbei: Server stoppen, session.js löschen.
    Hat session.js einen anderen Port, läuft eine neuere Sitzung. Der Wächter
    stoppt dann nur seinen eigenen Server und lässt session.js stehen.
```

`viewState(hadStatus, hasStatus, since, now)` in `app.js` bestimmt, was die Seite zeigt: `status`, wenn ein Status da ist, `loading` vor dem ersten Status für `LOST_AFTER` (10000 ms) nach dem Laden der Seite, sonst `lost`. Der Ladebildschirm ist das Element `#loading` über der Seite. Ein Timer setzt die Klasse von `#ldots` auf `ld1`, `ld2`, `ld3`, so erscheinen die Punkte nacheinander. E-Ink kennt keine flüssige Animation, darum ist jeder Schritt ein Klassenwechsel. `render` blendet den Ladebildschirm am Ende des ersten vollständigen Status aus, oder wenn `viewState` `lost` liefert. Nach einem ersten Status zeigt eine fehlgeschlagene Anfrage sofort den Text `app.lost`.

Kein Teil läuft dauerhaft außer tailscaled selbst. Der App-Server läuft nur, solange die App offen ist.

`config.xml` schaltet keine Kindle-Gesten ein. Mit einem `kindle:gestures`-Block und ohne Gesten-Handler in der Seite brachte ein echtes Tippen mit dem Finger mesquite auf einem Paperwhite 4 zum Absturz. Ohne den Block sendet der Touchscreen normale Maus-Ereignisse. Die App verhindert die Standardaktion von `mousedown` und deaktiviert nie einen Knopf, siehe [CHANGELOG.md](../../CHANGELOG.md) 0.2.3.

WebKit scrollt die Seite bei diesen Maus-Ereignissen nicht. Bei einem Wisch sendet der Touch-Treiber ein Ereignis mehr: einen Schritt des Mausrads. WebKit scrollt für einen Schritt 40 px, egal wie weit der Finger sich bewegt. Darum scrollt `app.js` die Seite selbst: Zwischen `mousedown` und `mouseup` folgt die Seite dem Finger, und der Mausrad-Schritt wird nicht genutzt. Ein Druck, der sich weniger als 30 px bewegt, ist ein Tippen und löst den Knopf bei `mouseup` aus. Ein Druck, der sich weiter bewegt, scrollt und löst nichts aus.

## Ablauf einer Quick Action

```text
Tippen auf "Tailscale Start" (documents/kts-start.sh)
  → sh_integration_launcher (Jailbreak) führt das Scriptlet als root aus
    stdout und stderr gehen an fbink, also auf den Bildschirm
  → /var/local/kmc/bin/kpm launch kindle-tailscale start 2>/dev/null
  → KPM führt launch.sh im Paketordner aus
  → launch.sh lädt lib.sh und ruft do_start auf
  → tailscaled läuft im Hintergrund weiter, mit Ausgabe in /tmp/kindle-tailscale
  → bei "Running": launch.sh auto-update startet im Hintergrund
```

Ein Knopf in der App führt dieselbe Funktion aus. Der App-Server startet dafür `launch.sh <aktion>` als Hintergrund-Job.

## Ablauf von Taildrop mit Abbrechen

```text
Tippen auf "Abholen" in der App
  → app.js ruft /api/taildrop auf, server.sh startet launch.sh taildrop als Job
  → do_taildrop:
      BackendState ist nicht "Running": "Tailscale ist nicht verbunden", Ende
      self_tagged (tailscale status --json --peers=false enthält "tag:"):
        "Taildrop geht nicht auf einem Kindle mit ACL-Tag.", Ende
      taildrop.cancel löschen
      tailscale file get --wait --conflict=rename <taildrop_dir> im Hintergrund,
        seine PID in /tmp/kindle-tailscale/taildrop.pid
      ein Zeitgeber beendet diese PID nach 300 s (KTS_TAILDROP_WAIT)
      auf die PID warten, dann Zeitgeber stoppen und taildrop.pid löschen
      taildrop.cancel existiert: löschen, "Das Warten auf Dateien wurde abgebrochen."
      Exit-Code 0: Bibliothek neu einlesen, "Dateien empfangen."
      sonst (Zeitgeber oder Fehler): "Keine Dateien vorhanden."
  → solange der Job läuft, zeigt die App "Abbrechen" auf dem Knopf
Tippen auf "Abbrechen"
  → app.js ruft /api/cancel auf
  → server.sh: nur wenn ein Job läuft und job.name "taildrop" ist:
      touch taildrop.cancel, PID aus taildrop.pid beenden, 1 s warten
  → Antwort: der Zustand als JSON
```

Das Status-Feld `tagged` ist `true`, wenn tailscaled läuft und `self_tagged` gelingt. Die App zeigt dann den Text `app.taildropTagged` und aktiviert **Abholen** nicht.

## TUN-Modus

`start_daemon` in `launch.sh` wählt den Modus. `mode=auto` und `mode=tun` versuchen zuerst TUN:

```text
launch.sh start → do_start → start_daemon
  → kill_daemon: dns_restore, jedes tailscaled beenden
  → Modus auto oder tun: tun_ready
      tun_loaded: /proc/misc enthält "tun"             → weiter
      sonst: modprobe tun
      noch nicht geladen: load_bundled_tun
          für jeden Ordner kmod/<name>/:
            proc_version gleicht /proc/version genau
            SHA-256 von tun.ko gleicht der Datei sha256  (sonst Log "tun.ko checksum wrong")
            insmod tun.ko                                (sonst Log "insmod failed")
      /dev/net/tun fehlt: mknod /dev/net/tun c 10 200
      /dev/net/tun ist ein Zeichengerät, lesbar und schreibbar → TUN bereit
  → TUN bereit: firewall_open (ACCEPT für tailscale0 in INPUT und OUTPUT),
                tailscaled ohne -tun starten, 3 s warten
      läuft:          Modus-Datei "tun", start_dns_keeper, Ende
      läuft nicht:    firewall_close
  → Modus tun ohne TUN: "TUN nicht verfügbar. Nutze Userspace-Modus."
  → tailscaled -tun userspace-networking, Modus-Datei "userspace"
```

Beide Modi starten tailscaled mit `--socks5-server` und `--outbound-http-proxy-listen` auf `proxy`. So läuft der Proxy für KOReader auch im TUN-Modus. Im TUN-Modus ergänzt `up_args` die Schalter `--netfilter-mode=off --accept-dns=false`. Das DNS setzt das Paket selbst, siehe „DNS-Wächter“ unten.

### Der Ordner kmod

```text
package/kmod/<Kernel-Release>_<Kennung>/
  tun.ko         das Modul, ohne Debug-Daten (strip --strip-debug)
  proc_version   der genaue Text von /proc/version des Kernel-Builds
  sha256         SHA-256 von tun.ko, 64 Hex-Zeichen
  config.gz      Kernel-Konfiguration, mit der das Modul gebaut wurde
  firmware       Firmware-Version aus tools/kmod/sources.tsv (optional)
  SOURCE.txt     Quellarchiv und seine MD5, Konfiguration, Compiler, Prüfungen, Lizenz
package/kmod/LICENSE-GPL-2.0   voller Text der GPL-2.0, für jedes tun.ko
```

`<Kennung>` sind die ersten 8 Hex-Zeichen der SHA-256 von `proc_version`. `load_bundled_tun` liest den Ordnernamen nicht; es vergleicht `proc_version` und `sha256`.

Das Paket bringt `kmod/4.1.15-lab126_a45d9def/` für den Kindle Paperwhite 4 mit Firmware 5.18.1 mit. `load_bundled_tun` vergleicht den ganzen Text von `/proc/version`, nicht nur das Kernel-Release. Der Text enthält auch die Build-Nummer und die Build-Zeit. `tools/kmod/build-tun.sh` schreibt neue Ordner, siehe [development.md](development.md).

### DNS-Wächter

tailscaled kann das DNS auf dem Kindle nicht setzen, weil es eine Sicherung ins schreibgeschützte `/etc` schreibt. `/etc/resolv.conf` ist ein Link auf `/var/run/resolv.conf` auf tmpfs. Mit `tun_dns=on` ändert das Paket diese Datei:

```text
start_daemon, Modus tun → start_dns_keeper
  → dns_apply
  → setsid launch.sh dns-keeper im Hintergrund, PID in /tmp/kindle-tailscale/dns.pid
do_start, bei "Running" → dns_apply noch einmal (jetzt ist die Suchdomain bekannt)

dns_apply:
  /var/run/resolv.conf enthält "nameserver 100.100.100.100":
      Suchdomain unbekannt oder schon da → Ende
  sonst: die Datei nach /tmp/kindle-tailscale/resolv.wifi kopieren
  schreiben: nameserver 100.100.100.100
             die nameserver-Zeilen aus resolv.wifi
             search <MagicDNSSuffix aus tailscale status --json>
             options timeout:2

do_dns_keeper: solange tailscaled läuft und die Modus-Datei "tun" enthält:
  30 s schlafen (KTS_DNS_INTERVAL), dns_apply

kill_daemon (Stopp und jeder Start) → dns_restore:
  die PID aus dns.pid beenden
  die Datei enthält noch 100.100.100.100: resolv.wifi zurückschreiben
  resolv.wifi löschen
```

Nach einem neuen WLAN-Verbinden schreibt der Kindle eine neue `/var/run/resolv.conf` ohne `100.100.100.100`. Das nächste `dns_apply` sichert diese neue Datei als `resolv.wifi` und schreibt den Resolver von Tailscale wieder hinein.

### Geräte-Bericht

`launch.sh report` (`do_report`) schreibt `kindle-tailscale/device-report.tar.gz` in den USB-Speicher. Kein Scriptlet und keine App-Aktion ruft ihn auf. Er sammelt in `/tmp/kindle-tailscale/report/`:

| Datei | Inhalt |
| --- | --- |
| `proc_version` | `/proc/version` |
| `uname_r`, `uname_m` | `uname -r`, `uname -m` |
| `config.gz` | `/proc/config.gz` |
| `firmware` | erste Zeile von `/etc/prettyversion.txt` |
| `tun_state` | „tun loaded“ oder „tun not loaded“ und die Zeilen `CONFIG_TUN`, `CONFIG_MODULES`, `CONFIG_MODVERSIONS`, `CONFIG_MODULE_SIG` der Konfiguration |
| `modules/` | die ersten 5 `*.ko`-Dateien unter 200 KB in `/lib/modules/<uname -r>` |

`tools/kmod/build-tun.sh` liest `proc_version`, `uname_r`, `config.gz` und `modules/`. Der Bericht enthält keine Seriennummer und keine Netzwerkdaten.

### Veraltete PID-Datei

Zwei Starts zur selben Zeit können eine PID-Datei hinterlassen, die einen Prozess nennt, der nicht mehr läuft. Vor 0.6.0 zeigte die App dann „Aus“, obwohl tailscaled lief.

- `daemon_pid` in `lib.sh` liest zuerst `/tmp/kindle-tailscale/tailscaled.pid`. Läuft dieser Prozess nicht, fragt es `pidof tailscaled`. Es nimmt die erste PID und schreibt sie in die PID-Datei.
- `current_mode` liest die Modus-Datei. Fehlt die Datei, liest es `"TUN": true` aus `tailscale status --json --peers=false` und schreibt `tun` oder `userspace` in die Modus-Datei.
- `do_status` und das Feld `mode` von `/api/status` nutzen `current_mode`.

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

Die Funktion `param` liest einen Parameterwert nur bis zum ersten Zeichen, das nicht in `A-Za-z0-9._,-` liegt.

| Aktion | Parameter | Antwort | Wirkung |
| --- | --- | --- | --- |
| `status` | keine | 200 mit JSON | Zustand, Adresse, Einstellungen, Sprache, KOReader-Zustand, Anmelde-Link, laufender Job und dessen letzte 4 Zeilen. `mode` ist der Modus in Gebrauch (`tun` oder `userspace`, leer, wenn tailscaled nicht läuft), `mode_setting` ist die Einstellung `mode`. |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `koreader-proxy-on`, `koreader-proxy-off` | keine | 202, oder 409 wenn ein Job läuft | `launch.sh <aktion>` als Hintergrund-Job. PID, Name und Ausgabe in `/tmp/kindle-tailscale/job.*` |
| `cancel` | keine | 200 mit JSON | Nur wenn der laufende Job `taildrop` ist: `touch taildrop.cancel`, PID aus `taildrop.pid` beenden. Andere Jobs laufen weiter. |
| `rollback` | v: Version | 202, 409, oder 400 wenn v nicht aus Ziffern und Punkten besteht | `launch.sh rollback <version>` als Hintergrund-Job |
| `versions` | keine | 200 mit JSON | `current`, `latest`, `kept`, `remote`, `auto_update` und die letzten 5 Zeilen von `update.log`. `remote_versions` läuft mit einer Grenze von 20 s. |
| `catalogs` | keine | 200 mit JSON | OPDS-Adressen aus KOReader (`koreader-proxy.lua catalogs`), jede mit `valid_probe_url` geprüft |
| `probe` | u: Adresse, hex-kodiert | 200 mit JSON, 400 bei ungültiger Adresse | `hex_decode`, `valid_probe_url`, `probe`: `curl -x http://<proxy> -m 15`, nur der Statuscode |
| `done` | keine | 200 mit JSON | `set_setting onboarding done` |
| `quick` | v: `on`, `off` oder eine Liste | 200 mit JSON, 400 bei ungültigem Wert | `set_setting quick_actions`, `install_scriptlets`, Bibliothek neu einlesen |
| `set` | k: `lang`, `ssh`, `auto_update`, `hostname`, `expiry_note` oder `mode`, v: Wert | 200 mit JSON, 400 bei anderem Namen oder ungültigem Wert | `set_setting`. Für `hostname` erlaubt `valid_setting` nur `A-Za-z0-9-`, kein `-` am Anfang oder Ende, höchstens 63 Zeichen. Für `mode`: `auto`, `tun`, `userspace`. Nach `hostname` oder `mode` startet die App den Job `start`, wenn tailscaled lief. |

Antworten haben `Cache-Control: no-store` und keine CORS-Kopfzeile. Die Gründe stehen in [security.md](security.md).

## Dateien des Pakets

| Datei | Aufgabe |
| --- | --- |
| `manifest.json` | KPM-Metadaten: ID, Version, Plattformen |
| `install.sh` | KPM-Hook nach dem Entpacken. Legt Ordner an, kopiert den App-Eintrag und je nach `quick_actions` die Quick Actions, registriert die App-Seite, installiert die Tailscale-Programme. Startet Tailscale nach einem Upgrade neu, wenn es vorher lief. Endet immer mit 0. |
| `uninstall.sh` | KPM-Hook vor dem Löschen. Stoppt Tailscale und den App-Server. Mit `upgrade` merkt es sich, ob Tailscale lief, und lässt alles außer dem Paketordner stehen. Ohne `upgrade` entfernt es Scriptlets, App-Seite und Registrierung, die Programme in `bin/` und den Autostart-Job. Endet immer mit 0. |
| `launch.sh` | Alle Aktionen: `app`, `app-watch`, `quick-on`, `quick-off`, `quick`, `koreader-proxy-on`, `koreader-proxy-off`, `start`, `stop`, `status`, `taildrop`, `update`, `rollback`, `logout`, `auto-update`, `autostart-on`, `autostart-off`, `autostart-run`, `dns-keeper`, `report` |
| `lib.sh` | Pfade, Einstellungen mit `set_setting`, Sprachen mit `msg`, Prüfungen, Downloads, Versionen, KOReader-Funktionen, der Test einer Adresse, App-Registrierung mit `register_waf` und `unregister_waf`, Quick Actions, Hilfsfunktionen |
| `tailscale.version` | Gepinnte Tailscale-Version mit SHA-256 |
| `settings.default` | Vorlage für `settings.txt` |
| `kmod/<name>/` | `tun.ko` für einen Kernel-Build des Kindle, mit `proc_version`, `sha256` und `SOURCE.txt`. Siehe „TUN-Modus“ oben. |
| `kmod/LICENSE-GPL-2.0` | Lizenztext von `tun.ko`. `load_bundled_tun` überspringt ihn, weil er kein Ordner mit `tun.ko` ist. |
| `LICENSE`, `NOTICE.md`, `THIRD_PARTY.md` | Nur im gebauten Paket, siehe „Rechtliche Dateien“ unten |
| `i18n/<code>.txt` | Eine Sprachdatei pro Sprache: Texte der Skripte und der App |
| `scriptlets/kts-app.sh` | Bibliothekseintrag **Tailscale** mit Symbol. Öffnet die App. |
| `scriptlets/kts-*.sh` | die 7 Quick Actions, je eine pro Aktion |
| `app/server.sh` | App-Server: beantwortet eine HTTP-Anfrage der App |
| `app/koreader-proxy.lua` | Liest und ändert den Proxy in den KOReader-Einstellungen. Läuft mit dem luajit von KOReader. |
| `app/waf/` | App-Seite: `index.html`, `app.js`, `app.css`, `config.xml`, `qrcode.js` (Kazuhiko Arase, MIT), der Ordner `flags/` mit einer SVG-Flagge pro Sprache und `none.svg` und der Ordner `icons/` mit den 4 Status-Symbolen `state-ok.svg`, `state-off.svg`, `state-wait.svg`, `state-login.svg` und dem App-Symbol `app.png` |

## Rechtliche Dateien

| Datei | Inhalt | Im Paket |
| --- | --- | --- |
| `LICENSE` | MIT-Lizenz von kindle-tailscale und darunter die MIT-Lizenz von tailscale_kual | oberster Ordner, von `tools/build.sh` eingefügt |
| `NOTICE.md` | Inoffizielle App, Marken von Tailscale Inc. und Amazon, auf Englisch und Deutsch | oberster Ordner, von `tools/build.sh` eingefügt |
| `THIRD_PARTY.md` | Jeder Teil von Dritten mit Urheber, Lizenz und Quelle. Für `tun.ko`: der zugehörige Quellcode (Amazons Archiv, Konfiguration, Build-Skripte) und das schriftliche Angebot | oberster Ordner, von `tools/build.sh` eingefügt |
| `package/kmod/LICENSE-GPL-2.0` | Voller Text der GPL-2.0 für `tun.ko`, von gnu.org | `kmod/LICENSE-GPL-2.0` |

Die Dateien `LICENSE`, `NOTICE.md` und `THIRD_PARTY.md` bleiben im obersten Ordner des Repositorys, damit GitHub sie zeigt. `tools/build.sh` kopiert `package/` und diese 3 Dateien nach `dist/stage/`, packt diesen Ordner und löscht ihn. Fehlt eine der 4 Dateien im Archiv, bricht es ab. Auf dem Kindle entpackt KPM sie nach `/mnt/us/kmc/kpm/packages/kindle-tailscale/`. So reist der GPL-Text mit der Binärdatei `tun.ko`.

Die App zeigt eine Kurzfassung: Der Knopf **Über** am Fuß öffnet `openInfoDialog` in `app.js`. Die Texte sind die Schlüssel `app.info*` in den Sprachdateien. Der Dialog liest keine Datei des Pakets.

## Ablage auf dem Kindle

| Was | Wo | Grund |
| --- | --- | --- |
| Paket | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | von KPM vorgegeben |
| Programme | `/mnt/us/kindle-tailscale/bin/` | Etwa 70 MB, zu groß für `/var/local`. Bleiben beim Upgrade. |
| Gespeicherte Versionen | `/mnt/us/kindle-tailscale/versions/<version>/` | für einen Rollback ohne Download. Bleiben beim Upgrade und nach der Deinstallation. |
| KOReader-Sicherungen | `/mnt/us/kindle-tailscale/koreader-backup/` | neben den originalen KOReader-Einstellungen, über USB lesbar. Bleiben nach der Deinstallation. |
| Einstellungen | `/mnt/us/kindle-tailscale/settings.txt` | über USB bearbeitbar |
| Zustand | `/var/local/tailscale/` | nicht über USB lesbar, übersteht Neustarts |
| Update-Log und Zeit der letzten Prüfung | `/var/local/tailscale/update.log`, `update.checked` | übersteht Neustarts, damit der Wochenrhythmus stimmt |
| App-Seite, `i18n.js` und `session.js` | `/var/local/mesquite/kindle-tailscale/` | mesquite lädt die Seite von dort. Liegt nicht im Systembereich. |
| App-Registrierung | `/var/local/appreg.db` | Register des Kindle-Anwendungsmanagers. Liegt nicht im Systembereich. |
| Logs, PID, Modus, App-Server-PID, Job-Dateien, Taildrop-PID und Abbruch-Markierung, Update-Sperre, Liste der Versionen, PID des DNS-Wächters (`dns.pid`), DNS-Datei des WLANs (`resolv.wifi`) | `/tmp/kindle-tailscale/` | tmpfs, damit `/var/local` nicht vollläuft |
| DNS des Kindle im TUN-Modus | `/var/run/resolv.conf` | tmpfs. `/etc/resolv.conf` zeigt darauf. Nur mit `tun_dns=on` geändert. |
| Geräte-Bericht | `/mnt/us/kindle-tailscale/device-report.tar.gz` | nur nach `launch.sh report`. Der Nutzer kopiert ihn per USB. |
| Autostart-Job | `/etc/upstart/kindle-tailscale.conf` | nur nach Autostart **An** |

## Status-Symbole

Der Ordner `app/waf/icons/` hat 4 SVG-Dateien, 56 × 56 Pixel, schwarz-weiß für E-Ink. `stateIcon(s)` in `app.js` wählt einen Namen:

| Name | Bedingung, in dieser Reihenfolge geprüft | Bild |
| --- | --- | --- |
| `ok` | `state` ist `Running` | schwarzer Kreis mit weißem Häkchen |
| `wait` | ein Job läuft, oder `state` ist `Starting` oder `NoState` | Kreis mit 3 Punkten |
| `login` | `state` ist `NeedsLogin` oder `NeedsMachineAuth` | Kreis mit Ausrufezeichen |
| `off` | alle anderen Fälle, auch ohne Status | Kreis mit X |

`iconImg(name)` liefert das Tag `<img class="sicon" src="icons/state-<name>.svg">`. Der Hauptbildschirm zeigt es neben dem Zustand, der Einrichtungs-Assistent in Schritt `login`. `setIcon` wechselt das Bild nur, wenn sich der Name ändert. So zeichnet der E-Ink-Bildschirm es nicht bei jedem Status neu.

`icons/app.png` ist das Symbol des Ladebildschirms, 240 × 240 Pixel, Graustufen. Es ist dasselbe Bild wie die Zeile `# Icon:` in `scriptlets/kts-app.sh`. Ein Test prüft, dass beide gleich sind.

`register_waf` kopiert den Ordner mit dem Rest von `app/waf/`.

## Sprachen

Jede Sprache ist eine Datei `package/i18n/<code>.txt`. Der Code hat 2 Kleinbuchstaben, zum Beispiel `de`, oder die Form `de_AT`.

- Jede Zeile hat einen Schlüssel, das Zeichen `=` und den Text, zum Beispiel `app.connect=Verbinden`. Zeilen mit `#` am Anfang sind Kommentare.
- `{1}`, `{2}` und so weiter sind Platzhalter.
- `_name` ist der Name der Sprache in dieser Sprache. `_flag` ist der Name des Flaggenbilds in `app/waf/flags/`, ohne `.svg`.
- Schlüssel ohne Vorsilbe sind Meldungen der Skripte. Schlüssel mit `app.` sind Texte der App.

**Welche Sprache:** `lang` liest die Einstellung `lang`. Bei `lang=auto` liest `system_lang` die Zeile `LANG=` aus `/var/local/system/locale`, zum Beispiel `de_DE`. `resolve_lang` nimmt dann die erste Datei, die es gibt: `de_DE.txt`, `de.txt`, `en.txt`.

**Skripte:** `msg KEY ARG …` gibt eine Meldung aus. Es liest den Text aus der benutzten Sprache, dann aus `en.txt`, sonst nimmt es den Schlüssel selbst. Es ersetzt `{1}`, `{2}` durch die Argumente.

**App:** Bei jedem Start der App schreibt `register_waf` mit `write_i18n_js` alle Sprachdateien in eine Datei `i18n.js`:

```text
var KTS_I18N = {"de":{"_name":"Deutsch",…},"en":{"_name":"English",…}};
```

`write_i18n_js` maskiert Backslashes und Anführungszeichen. Die Funktion `t(key)` in `app.js` liest `app.<key>` aus der Sprache in `status.lang`, dann aus `en`, sonst nimmt sie den Schlüssel. `status.lang` kommt von `lang` auf dem Server. So nutzen App und Skripte immer dieselbe Sprache. Der Sprach-Dialog listet alle Sprachen in `KTS_I18N`, sortiert nach `_name`, jede mit dem Bild `flags/<_flag>.svg`.

`tests/check-i18n.sh` prüft die Dateien, siehe [development.md](development.md).

## Versionen und Updates

Die benutzten Programme liegen in `bin/`. Ältere Versionen liegen in `versions/<version>/`. `KEEP_VERSIONS=2` davon bleiben.

```text
launch.sh update [VERSION]     (App "update", Tailscale Update, rollback, auto-update)
  → mkdir /tmp/kindle-tailscale/update.lock, sonst "Ein Update läuft bereits."
  → ohne VERSION und mit kindle-tailscale/tailscale_<pinned>_arm.tgz:
      install_from_tgz mit der SHA-256 aus tailscale.version
  → sonst:
      ohne VERSION: latest_version (pkgs.tailscale.com/stable/?mode=json, TarballsVersion)
      VERSION = installierte Version: "aktuell", Ende
      tailscaled stoppen, wenn es läuft
      VERSION in versions/:  restore_version (kein Download)
      VERSION = gepinnt:     download_and_install mit der SHA-256 aus tailscale.version
      andere VERSION:        download_and_install mit der veröffentlichten .sha256
      install_pair: als .new kopieren, "tailscale version" prüfen,
                    archive_current verschiebt bin/ nach versions/<alt>/, .new umbenennen
  → health_check:
      "tailscale version" und "tailscaled --version" laufen
      lief tailscaled vorher: starten, BackendState "Running" innerhalb von 45 s
  → ok:     update.log "A -> B ok", prune_versions, "Installiert: B"
  → Fehler: update.log "A -> B failed, back to A", tailscaled stoppen, B löschen,
            restore_version A, tailscaled starten, wenn es vorher lief,
            "Tailscale B lief nicht. Zurück auf A."
```

`prune_versions` löscht die benutzte Version aus `versions/`, behält die 2 höchsten Versionsnummern, löscht die anderen und löscht alte `.bak`-Dateien.

**Rollback:** `launch.sh rollback VERSION` führt `do_update VERSION` aus. Ist die neueste Version aus `latest_version_cached` höher als VERSION, setzt es `auto_update=off` und meldet „Das automatische Update ist pausiert, damit diese Version bleibt.“

**Automatisches Update:** Erreicht `do_start` „Running“, startet es `launch.sh auto-update` mit `setsid` im Hintergrund. `do_auto_update` macht nur weiter, wenn alle diese Bedingungen gelten:

- `auto_update=weekly`
- die Zeit in `update.checked` liegt 604800 Sekunden (7 Tage) oder mehr zurück, oder die Datei fehlt
- `latest_version` antwortet

Dann schreibt es die aktuelle Zeit in `update.checked`. Ist die neueste Version höher als die installierte, führt es damit `do_update` aus. `do_autostart_run` startet nur tailscaled. Der Autostart beim Booten prüft also nicht auf Updates.

**Liste der Versionen:** `remote_versions` liest `https://api.github.com/repos/tailscale/tailscale/releases?per_page=12`. Es nimmt die Tags `v<Ziffern und Punkte>`, behält nur stabile Versionen (gerade Minor-Nummer) und davon die ersten 8. Die Liste liegt 60 Minuten lang in `/tmp/kindle-tailscale/remote-versions`. Der Versionen-Dialog zeigt zuerst die gespeicherten Versionen, danach entfernte Versionen, die weder gespeichert noch installiert sind, zusammen höchstens 5. Die Beschriftung des Knopfs „Auf … aktualisieren“ ist die erste entfernte Version. Das Update selbst fragt pkgs.tailscale.com nach der neuesten Version.

## Das KOReader-Skript

`app/koreader-proxy.lua` ändert die KOReader-Einstellungen mit den Werkzeugen von KOReader selbst. `ko_lua` ruft es so auf:

```text
cd /mnt/us/koreader && ./luajit <paket>/app/koreader-proxy.lua settings.reader.lua AKTION …
```

Das Skript setzt `package.path` auf `frontend/?.lua;common/?.lua`. So lädt `require("dump")` die Datei `frontend/dump.lua`, den Serializer von KOReader.

| Aktion | Wirkung |
| --- | --- |
| `status` | Gibt 2 Zeilen aus, „enabled“ und „proxy“, mit den Werten von `http_proxy_enabled` und `http_proxy` |
| `set PROXY PREVFILE` | Nimmt nur `http://127.0.0.1:<port>` an. Schreibt die alten Werte nach PREVFILE, wenn es PREVFILE noch nicht gibt. Setzt `http_proxy` und `http_proxy_enabled`. |
| `restore PREVFILE` | Spielt die Werte aus PREVFILE zurück. Ein Wert, der vorher fehlte, wird entfernt. Löscht PREVFILE. |
| `catalogs` | Gibt die `url` jedes Eintrags in `opds_servers` aus, eine pro Zeile. Keine Benutzernamen, keine Passwörter. |

**Schreiben:** Das Skript schreibt `return <dump>` nach `settings.reader.lua.tmp`. Es lädt diese Datei mit `dofile` erneut und vergleicht jeden einfachen Wert mit den Daten. Erst dann benennt es die Datei auf `settings.reader.lua` um. Scheitert ein Schritt, löscht es die Zwischendatei und endet mit 1.

**PREVFILE:** `proxy.prev` hat 2 Zeilen, „enabled“ und „proxy“, jede mit dem Zeichen `=` und einem Wert. Ein Wert ist `nil`, `true`, `false` oder `s:` mit einem Text dahinter.

**Shell-Seite:** `do_koreader_proxy on|off` in `launch.sh` macht der Reihe nach:

1. `koreader_installed`: `/mnt/us/koreader/luajit` ist ausführbar und `frontend/dump.lua` existiert. Sonst: „KOReader ist nicht installiert.“
2. `koreader_running`: `ps w` zeigt `reader.lua`. Wenn ja: „Schließe zuerst KOReader.“
3. `koreader_backup`: Kopie mit Zeitstempel nach `koreader-backup/`, 5 bleiben.
4. `set` oder `restore`. Nach `set` muss `koreader_proxy_state` den Wert `on` liefern.

`koreader_proxy_state` liefert der App ein Wort: `missing`, `on` (der Proxy dieses Pakets ist eingetragen und an), `other` (ein anderer Proxy ist an) oder `off`.

## Der Einrichtungs-Assistent

Der Einrichtungs-Assistent ist der Abschnitt „onboarding“ in `app.js`. Er läuft ganz in der App-Seite und nutzt nur Aktionen des App-Servers.

- `OB_STEPS` hat 9 Schritte: `lang`, `check`, `programs`, `login`, `mode`, `koreader`, `test`, `quick`, `autostart`.
- Der Assistent zeichnet sich in das Overlay. Er zeichnet sich bei jedem neuen Status neu, damit Anmeldung und Jobs sich aktualisieren, während er offen ist.
- Er öffnet sich einmal pro Laden der Seite, wenn `status.onboarding` nicht `done` ist. **Schließen** in Schritt 1 und **Fertig** in Schritt 9 rufen `done` auf. Der Server setzt dann `onboarding` auf `done`.
- Der Sprach-Dialog, der Gerätenamen-Dialog, der Netzwerkmodus-Dialog und der Quick-Actions-Dialog kehren beim Schließen zum Assistenten zurück.
- Schritt `mode` zeigt die Einstellung (`mode_setting`) und den Modus in Gebrauch (`mode`) mit dem Knopf **Netzwerkmodus wählen**. Er ist immer erledigt. Der Dialog `openModeDialog` ist derselbe wie im Hauptbildschirm: Eine andere Wahl ruft `set?k=mode` auf und, wenn tailscaled lief, den Job `start`.
- Schritt `login` zeigt das Status-Symbol, den Gerätenamen mit dem Knopf **Gerätenamen ändern** und den Text `app.qrMaking`, solange der Job `start` ohne Anmelde-Link läuft.
- Schritt `test` ruft einmal `catalogs` auf. Für jeden Test kodiert die Funktion `hex` die Adresse und ruft `probe?u=<hex>` auf. Bei einem Zeichen über Code 126 liefert `hex` nichts, und die App zeigt ohne Anfrage den Code 000. Ein Code außer 000, der nicht mit 5 beginnt, zählt als Erfolg.

## Lebenszyklus mit KPM

| Ereignis | KPM ruft auf | Wirkung |
| --- | --- | --- |
| Installation | `install.sh` | Ordner, App-Eintrag, App-Seite, Programme |
| Upgrade (`kpm install` mit höherer Version) | `uninstall.sh upgrade`, Paketordner löschen, entpacken, `install.sh upgrade` | Programme, gespeicherte Versionen, Einstellungen, Zustand und Autostart bleiben. Lief Tailscale vorher, startet `install.sh upgrade` es wieder. |
| `install.sh` endet mit Fehler | `uninstall.sh` **ohne** `upgrade`, dann Paket löschen | Deshalb endet `install.sh` immer mit 0. |
| Deinstallation | `uninstall.sh`, dann Paketordner löschen | Scriptlets, App-Seite und Registrierung, Programme in `bin/` und Autostart-Job sind weg. Einstellungen, Zustand, `versions/` und `koreader-backup/` bleiben. KOReader wird nicht geändert. |
| Nach der Deinstallation und nach einer Änderung der Quick Actions | `lipc-set-prop com.lab126.scanner doFullScan 1` | Die Bibliothek wird neu eingelesen. Das dauert 1 bis 2 Minuten. |

## Warum diese Web-Oberfläche keinen root-Dienst braucht

qingshan/tailscale zeigt ebenfalls eine Web-Oberfläche (WAF). Eine WAF kann keine Shell-Befehle ausführen. qingshan nutzt darum einen LIPC-Dienst, der dauerhaft läuft und Befehle als root annimmt, und zwar von jedem Programm auf dem Kindle. qingshan startet diesen Dienst über einen eigenen Job im Systembereich.

Dieses Paket löst das anders:

- **Nur solange die App offen ist:** Den App-Server startet das Scriptlet, das du antippst. Das Scriptlet läuft ohnehin als root. Es braucht keinen Job im Systembereich und keinen dauerhaften Dienst. Der Wächter stoppt den App-Server, wenn du die App verlässt, spätestens nach 30 Minuten. Die Tailscale-Verbindung (tailscaled) läuft dabei weiter. Nur die Knöpfe der App brauchen den App-Server.
- **Feste Aktionen:** Der Server kennt 17 Aktionen. Werte prüft er wie die Werte aus `settings.txt`. Es gibt keinen allgemeinen Befehlskanal.
- **Token und Prüfungen:** Zufälliger Port, zufälliger Token, nur `127.0.0.1`, Prüfung von `Host` und `Origin`, keine CORS-Kopfzeile.

Die verbleibende Grenze steht in [security.md](security.md): Ein Programm, das auf dem Kindle läuft, kann `session.js` lesen, solange die App offen ist.

## Warum nicht tailscale_kual

tailscale_kual braucht KUAL. KUAL läuft mit modernen Jailbreaks ab Firmware 5.19.4 nicht mehr. tailscale_kual legt außerdem den Geräteschlüssel in den USB-Speicher. Dieses Paket übernimmt die Startlogik von tailscale_kual (MIT-Lizenz) und ändert die Ablage.

## Ausgabe auf dem Bildschirm

Der Launcher leitet stdout und stderr an fbink. Die Skripte schreiben deshalb nur mit `msg` oder `echo`. Die Scriptlets verwerfen stderr von `kpm`, weil KPM dort Kopfzeilen ausgibt. Hintergrundprozesse bekommen `</dev/null >datei 2>&1`. Sonst bekommt fbink kein Dateiende, und das Scriptlet endet nicht.

In der App gehen die Meldungen eines Jobs nach `/tmp/kindle-tailscale/job.out`. Die App zeigt die letzten 4 Zeilen davon.
