# Architektur

**Für wen:** Entwickler und Mitwirkende.
**Was du danach kannst:** Du verstehst, wie die Teile zusammenspielen, und weißt, warum das Paket so gebaut ist.

## Ablauf beim Öffnen der App

```text
Tippen auf "Tailscale" (documents/kts-app.sh)
  → sh_integration_launcher (Jailbreak) führt das Scriptlet als root aus
  → /var/local/kmc/bin/kpm launch kindle-tailscale app 2>/dev/null
  → launch.sh lädt lib.sh (und damit den App-Bausatz appkit/appkit.sh) und ruft do_app auf,
    das app_open des Bausatzes ausführt:
      register_waf    kopiert appkit/web/* und danach app/waf/* nach
                      /var/local/mesquite/kindle-tailscale/, schreibt i18n.js aus
                      appkit/i18n/*.txt und package/i18n/*.txt (write_i18n_js)
                      und trägt io.github.rorar.kindletailscale in /var/local/appreg.db ein
      stoppt einen alten App-Server, löscht Ergebnisse alter Jobs, wenn keiner mehr läuft
      schreibt session.js mit Port (40000-49999) und Token (32 Hex-Zeichen)
      startet tcpsvd -c 4 -E 127.0.0.1 <port> sh appkit/server.sh
      lipc-set-prop com.lab126.appmgrd stop, dann start app://io.github.rorar.kindletailscale
      startet den Wächter: launch.sh app-watch <Server-PID> <port>
      wartet bis zu 15 s, bis die App vorne ist, dann endet das Scriptlet
  → mesquite zeigt index.html. Sie lädt appkit.css, app.css, session.js, i18n.js,
    appkit.js, qrcode.js, app.js.
    Bis zum ersten Status: Ladebildschirm des Bausatzes (icons/app.png, der Name, 3 Punkte,
    ein Schritt alle 600 ms); app.js fragt /api/status jede Sekunde ab.
    10 s keine Antwort: „keine Verbindung“.
    Danach fragt app.js /api/status alle 10 s ab, während einer Aktion oder Anmeldung alle 2,5 s.
    Hat der Status ein anderes onboarding als done, öffnet app.js den Einrichtungs-Assistenten.
  → app_watch (Bausatz) fragt alle 2 s com.lab126.appmgrd activeApp ab.
    App nicht mehr vorne: Server stoppen, session.js löschen (Bausatz 3.2: keine
    Zeitgrenze, solange sie vorne ist). Server endet bei App vorne: auf demselben
    Port mit demselben Token neu starten (höchstens 5-mal).
    Hat session.js einen anderen Port, läuft eine neuere Sitzung. Der Wächter
    stoppt dann nur seinen eigenen Server und lässt session.js stehen.
```

Kein Teil läuft dauerhaft außer tailscaled selbst. Der App-Server läuft nur, solange die App offen ist.

### Der App-Bausatz

Die Teile, die nicht von Tailscale abhängen, kommen aus dem App-Bausatz (app kit) von [kindle-devkit](https://github.com/rorar/kindle-devkit), Ordner `package/appkit/`: die Sitzung (`app_open`, `app_watch`), der HTTP-Server mit seinen Prüfungen (`appkit/server.sh`), Einstellungen, Texte, JSON, der Registereintrag, Autostart und Quick Actions (`appkit/appkit.sh`) und in der Seite die Touch-Bedienung, die Knöpfe, der Ladebildschirm, die Dialoge, der Sprach- und der Quick-Actions-Dialog und die Ordnerwahl (`appkit/web/appkit.js`, `appkit.css`). Die eigene Doku des Bausatzes ist `docs/appkit.md` in kindle-devkit.

Das Paket nutzt den Bausatz unverändert. `tools/sync-appkit.sh` kopiert ihn aus einem Commit von kindle-devkit und schreibt `tools/appkit.sha256`; `tests/run.sh` schlägt fehl, wenn eine kopierte Datei abweicht. Eine Korrektur am Bausatz gehört nach kindle-devkit. `lib.sh` setzt die Namen des Bausatzes (`AK_APP`, `AK_WAF_ID`, `AK_DEFAULTS`, `AK_QUICK_ACTIONS`, `AK_AUTOSTART_NOTE`) und prüft die Tailscale-Einstellungen in `app_valid_setting`. `app/api.sh` enthält die Aktionen der App (`app_route`), `app.js` nur die Tailscale-Seite.

**Ladebildschirm:** `app.js` ruft `AK.init` mit dem Namen und `icons/app.png` auf. Der Bausatz zeigt einen normalen Block und blendet die Seite mit der Klasse `ak-busy` an `<body>` aus. Bis 0.7 zeigte die App ein festes Overlay; WebKit 534 zeichnete es während des Ladens nicht, und die Seite schien durch. Jede gute Antwort ruft `AK.online()` auf; eine fehlgeschlagene fragt `AK.offline()`, das in den ersten 10 s `false` liefert. Die App versucht es dann erneut und zeigt noch keinen Fehler.

**Touch:** `config.xml` schaltet keine Kindle-Gesten ein. Mit einem `kindle:gestures`-Block und ohne Gesten-Handler in der Seite brachte ein echtes Tippen mit dem Finger mesquite auf einem Paperwhite 4 zum Absturz. Ohne den Block sendet der Touchscreen normale Maus-Ereignisse. WebKit scrollt die Seite dabei nicht; bei einem Wisch sendet der Touch-Treiber einen Schritt des Mausrads, und WebKit scrollt dafür nur 40 px. Darum scrollt der Bausatz die Seite selbst: Zwischen `mousedown` und `mouseup` folgt die Seite dem Finger, und der Mausrad-Schritt wird nicht genutzt. Knöpfe hängen an `AK.bindPress`: Ein Druck, der sich weniger als 30 px bewegt, ist ein Tippen und löst den Knopf nach `mouseup` aus; ein Druck, der sich weiter bewegt, scrollt und löst nichts aus. Kein Knopf ist je `disabled`, siehe [CHANGELOG.md](../../CHANGELOG.md) 0.2.3. `app.js` hat keine eigenen Ereignis-Handler; ein Test prüft das.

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
  → app.js ruft /api/taildrop auf, app/api.sh startet launch.sh taildrop als Job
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
      Exit-Code 0, taildrop_dir in /mnt/us/documents: Bibliothek neu einlesen, "Dateien empfangen."
      Exit-Code 0, anderer Ordner: "Dateien empfangen in <Ordner>." (kein Einlesen)
      sonst (Zeitgeber oder Fehler): "Keine Dateien vorhanden."
  → solange der Job läuft, zeigt die App "Abbrechen" auf dem Knopf
Tippen auf "Abbrechen"
  → app.js ruft /api/cancel auf
  → app/api.sh: nur wenn ein Job läuft und job.name "taildrop" ist:
      touch taildrop.cancel, PID aus taildrop.pid beenden, 1 s warten
  → Antwort: der Zustand als JSON
```

Das Status-Feld `tagged` ist `true`, wenn tailscaled läuft und `self_tagged` gelingt. Die App zeigt dann den Text `app.taildropTagged` und aktiviert **Abholen** nicht.

### Taildrop-Ordner

Die Einstellung `taildrop_dir` ist der Ordner für empfangene Dateien. Neue Installationen nutzen `/mnt/us/taildrop` (aus `settings.default`). Installationen vor 0.8.0 haben `taildrop_dir=/mnt/us/documents` in ihrer `settings.txt` und behalten das; `install.sh` schreibt diese Zeile, wenn sie in einer vorhandenen `settings.txt` fehlt. So verschiebt eine fehlende Zeile nie die Dateien einer alten Installation.

- `valid_taildrop_dir` in `lib.sh` (0.9.1) erlaubt Pfade unter `/mnt/us/`, deren Teile den Regeln für Ordnernamen des Bausatzes folgen (`ak_valid_name`): Leerzeichen und Umlaute gehen; keine Steuerzeichen, keines von `\ : * ? " < > |`, kein Teil, der mit `.` oder Leerzeichen beginnt oder endet, kein `//`, höchstens 512 Bytes (`valid_taildrop_text`); und der Pfad muss auf der Platte in `/mnt/us` bleiben, Links aufgelöst (`taildrop_dir_inside`). `get` prüft ihn bei jeder Nutzung und nimmt sonst den Standard. `do_taildrop` setzt den Pfad für `mkdir` und `tailscale file get` in Anführungszeichen.
- Die App-Zeile **Zielordner** zeigt den Pfad und ob die Bibliothek die Dateien zeigt (`taildrop_in_library`: der Ordner ist `/mnt/us/documents` oder liegt darin). Der Dialog hat ein Textfeld und **Ordner wählen …**, die Ordnerwahl des Bausatzes (`AK.folderPicker` mit `edit: true`, Server-Aktionen `dirs`, `mkdir` und `rename`): **Neuer Ordner** und **Umbenennen** in der Ordnerwahl, siehe die Ordnerwahl in `docs/appkit.md` von kindle-devkit. **Diesen Ordner wählen** und **Abbrechen** führen über die Rückrufe des Bausatzes (`onPick`, `onCancel`) zurück in den Dialog. Er schickt den Pfad hex-kodiert (`AK.hex`): `set?k=taildrop_dir&v=<hex>`. Der Server dekodiert ihn mit `param_hex`, entfernt ein `/` am Ende, prüft ihn mit `valid_taildrop_dir`, lehnt eine Datei ab (`notdir`), speichert ihn und setzt `taildrop_note=done`.
- `taildrop_note` (`show`, `done` oder `again`): Solange es `show` ist und der Ordner `/mnt/us/documents` ist, zeigt die App einmal einen Hinweis mit **Ordner wählen …** (öffnet denselben Dialog wie **Ändern**, mit `/mnt/us/taildrop` eingetragen) und einem Schließen-Knopf (setzt `done`, der Ordner bleibt). Ein gespeicherter Ordner setzt ebenfalls `done`. `again` (Aktion `hints-reset`, Knopf **Hinweise wieder anzeigen** in den Einstellungen, `launch.sh hints-reset`; setzt auch `expiry_note=show`) zeigt den Hinweis für jeden Ordner: den Ordner und ob die Bibliothek seine Dateien zeigt; **Ordner wählen …** beginnt dann beim benutzten Ordner.

## TUN-Modus

`start_daemon` in `launch.sh` wählt den Modus. `mode=auto` und `mode=tun` versuchen zuerst TUN. `tun_ready` und die Modul-Prüfungen stehen in `lib.sh`. Das System kommt zuerst: Ein Modul des Pakets wird nur geladen, wenn der Kindle kein eigenes TUN hat.

```text
launch.sh start → do_start → start_daemon
  → kill_daemon: dns_restore, jedes tailscaled beenden
  → Modus auto oder tun: tun_ready
      ein Modul dieses Pakets ist geladen (/tmp/kindle-tailscale/tun_loaded) und die
        Einstellung tun_module erlaubt es nicht mehr: rmmod tun (geht nur, solange unbenutzt)
      1. /proc/misc enthält "tun":
           nicht in /proc/modules                      → Grund builtin
           seit dem Start von diesem Paket geladen     → Grund bleibt (ok, compatible, custom)
           von kindle-tailscale 0.8 geladen (Grund ok) → Grund ok
           sonst                                       → Grund system_module
      2. CONFIG_TUN=y in /proc/config.gz               → Grund builtin
      3. tun.ko unter /lib/modules/<uname -r>/: modprobe tun, sonst insmod dieser Datei
                                                       → Grund system_module
      4. load_tun_module (erst jetzt ein Modul des Pakets):
           tun_module=off                              → Grund off
           Ordner: auto = kmod/<name>/ und /var/local/kindle-tailscale/kmod/<name>/
                   custom = nur /var/local/kindle-tailscale/kmod/custom/
                   (keiner: custom_missing oder no_match)
           Durchgang 1, genau: proc_version gleicht /proc/version
           Durchgang 2, passt: ko_fits tun.ko = ok (vermagic und CRCs, siehe unten)
           jeweils: SHA-256 von tun.ko gleicht der Datei sha256 (sonst Log, Grund checksum)
                    insmod tun.ko → Grund ok (Durchgang 1), compatible (2), custom (eigenes Modul)
                    insmod abgelehnt → Meldung des Kernels ins Log, Grund insmod_failed
           nichts passt                                → Grund no_match
      /dev/net/tun fehlt: mknod /dev/net/tun c 10 200
      /dev/net/tun ist ein Zeichengerät, lesbar und schreibbar → TUN bereit
  → TUN bereit: firewall_open (ACCEPT für tailscale0 in INPUT und OUTPUT; ein Kernel
                ohne iptables, wie Kindle 8 mit Linux 3.10: keine Regeln, eine Zeile im Log),
                tailscaled ohne -tun starten, 3 s warten
      läuft:          Modus-Datei "tun", start_dns_keeper, Ende
      läuft nicht:    firewall_close
  → Modus tun ohne TUN: "TUN nicht verfügbar. Nutze Userspace-Modus."
  → tailscaled -tun userspace-networking, Modus-Datei "userspace"
  (Modus userspace: Grund not_tried)
```

Der Grund steht in `/tmp/kindle-tailscale/tun_reason`; das Status-Feld `tun_reason` meldet ihn (`not_tried`, wenn die Datei fehlt). Die Einstellungen der App zeigen ihn in einfachen Worten. Steht `mode` auf `auto` oder `tun` und ist der Grund `no_match`, `checksum` oder `insmod_failed`, zeigt die App einen Hinweis mit **Geräte-Bericht erstellen** (Job `report`) und, bei `no_match`, **Modul suchen** (Job `kmod-fetch`, siehe „Modul-Index“ unten). Mit `tun_module=custom` verweist der Hinweis stattdessen auf die Einstellungen.

### Welches Modul passt: vermagic und CRCs

Ein Modul passt zu einem Kernel, wenn der Kernel es annimmt: Mit `CONFIG_MODVERSIONS` (in jedem geprüften Kindle-Kernel) vergleicht der Kernel beim `insmod` die vermagic des Moduls (Kernel-Version und -Optionen, zum Beispiel `4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8`) und für jedes Symbol, das das Modul importiert, die CRC in seinem Abschnitt `__versions` mit der CRC des Kernels. Der Text von `/proc/version` enthält auch die Build-Zeit. Eine andere Firmware mit derselben Kernel-Quelle (Paperwhite 4: 5.18.1 und 5.18.1.1.1) hat darum eine andere `/proc/version`, aber dieselben CRCs.

Der Kindle hat keine Liste seiner CRCs: `/proc/kallsyms` des Kernels 4.1.15 enthält keine `__crc_`-Symbole (im Emulator geprüft, `CONFIG_KALLSYMS_ALL=y`), und es gibt kein `/proc/kcore`. Die Module des Systems in `/lib/modules/<uname -r>/` kennen sie: Ihre `__versions` enthalten die CRCs der Symbole, die sie importieren.

- `ko_versions DATEI`: „NAME 0xCRC“ für jeden Eintrag von `__versions`, gelesen mit `od`, `tail`, `head` und `awk` von busybox (ELF-Kopf, Abschnittstabelle, Abschnittsnamen, der Abschnitt). Nur 32-Bit-Little-Endian-ARM-Objektdateien (`ko_is_elf`).
- `ko_vermagic DATEI`: die vermagic aus `.modinfo`.
- `kernel_modinfo`: einmal pro Start, aus den 40 kleinsten Modulen des Systems: ihre vermagic (`/tmp/kindle-tailscale/kernel.vermagic`) und die Vereinigung ihrer CRCs (`kernel.crcs`; ein Symbol mit zwei CRCs fällt weg). Eine Kopie für diese `/proc/version` bleibt in `/var/local/kindle-tailscale/kmod/kernel/`, so liest ein Neustart die Module nicht noch einmal (14 s im Emulator, weniger auf dem Gerät).
- `ko_fits DATEI`: `ok`, wenn die vermagic die der System-Module ist (ohne Module: wenigstens das Release ist `uname -r`) und jeder Import, den auch die System-Module importieren, dieselbe CRC hat, `module_layout` darunter (es beschreibt den Aufbau von `struct module`). Sonst `notelf`, `vermagic` oder `crc`.

Die Prüfung deckt einen Teil der Importe ab (PW4: 63 von 110 mit den 40 kleinsten Modulen). Der Kernel prüft beim `insmod` alle und lehnt ein Modul mit einer falschen CRC ohne Schaden ab. Im Emulator mit dem PW4-Modul und je einer geänderten CRC geprüft: `printk`, `module_layout` und `register_netdevice` (ein Symbol, das kein Modul des Systems importiert) wurden abgelehnt („disagrees about version of symbol …“), eine geänderte vermagic („version magic … should be …“) ebenso; nichts stürzte ab. Eine vermagic, die sich nur im Release unterscheidet, nähme der Kernel an; `ko_fits` lehnt sie trotzdem ab.

### Modul-Index

`do_kmod_fetch` (`launch.sh kmod-fetch`) läuft nur nach einem Tippen auf **Modul suchen**:

```text
system_tun ist builtin, loaded oder module: „Dieser Kindle hat TUN schon selbst“, nichts geladen, Ende
tun_module=off: „Module sind ausgeschaltet“, Ende
/proc/version nach /tmp/kindle-tailscale/kmod-fetch/proc_version kopieren, SHA-256 davon
Basis = Einstellung kmod_url, sonst https://github.com/rorar/kindle-tailscale/releases/download/v<Version>
fetch <Basis>/kmod-index.json                (file:///… wird kopiert; Fehler: Meldung mit der Adresse)
kmod_index_entries: "format" muss 1 oder 2 sein; eine Zeile je Modul
kmod_pick: der Eintrag mit dieser proc_version_sha256 (genau),
           sonst (Format 2) der erste Eintrag, dessen vermagic und imports passen (Regeln von ko_fits)
  keiner: „Noch kein Modul für diese Firmware …“, Ende
asset prüfen (tun-<name>.ko, Name nur A-Z a-z 0-9 . _ + -), sha256 (64 Hex), size (≤ 4 MB),
  url (optional, https:// oder file:///)
fetch url, sonst <Basis>/<asset>
Größe oder SHA-256 anders: löschen, „falsche Größe oder Prüfsumme“, nichts gespeichert
passender Eintrag: ko_fits auf der geladenen Datei muss ok sagen, sonst nichts gespeichert
speichern: /var/local/kindle-tailscale/kmod/<name>/ tun.ko, proc_version (die Kopie), sha256
tailscaled läuft und Modus ist nicht userspace: do_start (tun_ready → load_tun_module findet es)
```

Das Format von `kmod-index.json` (Version 2, geschrieben von `tools/kmod/make-index.sh`; Version 1 wird weiter gelesen) steht in [development.md](development.md), „Modul-Index“. Das gespeicherte Modul bleibt über Neustarts; `load_tun_module` behandelt es wie ein Modul des Pakets. Seine `proc_version` ist die dieses Kindle, darum nimmt der nächste Start es im Durchgang 1; nach einem Firmware-Update prüft Durchgang 2 es neu.

### Eigenes Modul (Einstellungen > Erweitert)

Die Einstellungen der App (Zahnrad oben rechts) wählen `tun_module`: `auto`, `custom` oder `off`. **tun.ko-Datei wählen …** öffnet die Ordnerwahl des Bausatzes; die Server-Aktion `kofiles?p=<hex>` listet die `.ko`-Dateien des Ordners (höchstens 20, keine Links, keine versteckten Namen) mit Name, Größe, vermagic und dem Ergebnis von `ko_fits`. Die Seite zeigt die vermagic der Datei und die des Kernels. Nur eine Datei mit `ok` bietet **Dieses Modul verwenden**: `kouse?p=<hex>` prüft den Pfad unter `/mnt/us` (`ak_resolve`) und den Namen (`*.ko`) und ruft `kmod_custom_store` auf: noch einmal `ko_fits`, Kopie nach `/var/local/kindle-tailscale/kmod/custom/` mit `sha256`, `proc_version` (dieses Kindle), `vermagic` und `source` (der Pfad), SHA-256 mit dem Original vergleichen, `tun_module=custom` setzen. Eine abgelehnte Datei bekommt den Grund (`notelf`, `vermagic`, `crc`, `failed`) als HTTP 400. Läuft Tailscale, verbindet die App neu.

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

`<Kennung>` sind die ersten 8 Hex-Zeichen der SHA-256 von `proc_version`. `load_tun_module` liest den Ordnernamen nicht; es vergleicht `proc_version` und `sha256` und prüft dann vermagic und CRCs.

Das Paket bringt `kmod/4.1.15-lab126_a45d9def/` für den Kindle Paperwhite 4 mit Firmware 5.18.1 mit. Auf 5.18.1 lädt es im Durchgang 1 (`/proc/version` ist derselbe Text). Auf 5.18.1.1.1 unterscheidet sich `/proc/version` nur in der Build-Zeit; das Modul passt nach vermagic und CRCs und lädt im Durchgang 2 ohne Download (Grund `compatible`). `tools/kmod/build-tun.sh` schreibt neue Ordner, siehe [development.md](development.md).

### DNS-Wächter

tailscaled kann das DNS auf dem Kindle nicht setzen, weil es eine Sicherung ins schreibgeschützte `/etc` schreibt. `/etc/resolv.conf` ist ein Link auf `/var/run/resolv.conf` auf tmpfs. Mit `tun_dns=on` ändert das Paket diese Datei:

```text
start_daemon, Modus tun → start_dns_keeper
  → dns_apply
  → ak_spawn sh launch.sh dns-keeper: setsid im Hintergrund, stdin, stdout und
    stderr /dev/null; der Wächter schreibt seine PID nach /tmp/kindle-tailscale/dns.pid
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

**Warum `ak_spawn`:** Der Bibliotheks-Starter des Jailbreaks liest die Ausgabe einer Kachel wie **Tailscale Start** bis zum Ende. Bis 0.8.0 startete der Wächter mit `sys setsid sh launch.sh dns-keeper … &`. `sys` ist eine Shell-Funktion, darum zweigte busybox ash dafür eine Shell ab, die auf den Wächter wartete; diese Shell hielt noch eine Kopie der Ausgabe des Aufrufers (ash hebt den ursprünglichen Deskriptor auf, wenn es einen Funktionsaufruf umleitet). Die Ausgabe blieb offen, solange der Wächter lief, und eine Kachel konnte minutenlang warten. `ak_spawn` (App-Bausatz 2.1) zweigt eine Subshell ab, die die Deskriptoren 3 bis 19 schließt, stdin, stdout und stderr auf `/dev/null` setzt und sich durch `setsid` ersetzt. So bleibt keine Shell des Pakets zurück, und kein Deskriptor des Aufrufers erreicht den Wächter (busybox 1.28 reicht gesicherte Deskriptoren sogar an `prog >/dev/null 2>&1 &` weiter). Das automatische Update und `tailscale up` für den Anmelde-Link starten genauso. `tests/run.sh` lässt `launch.sh start` im TUN-Modus mit busybox ash durch eine Pipe laufen und prüft, dass es endet, während der Wächter läuft; es prüft auch, dass kein Skript des Pakets eine Shell-Funktion im Hintergrund startet.

### Geräte-Bericht

`launch.sh report` (`do_report`) schreibt `kindle-tailscale/device-report.tar.gz` in den USB-Speicher. Die App ruft ihn mit **Geräte-Bericht erstellen** im TUN-Hinweis auf (Server-Aktion `report`). Er sammelt in `/tmp/kindle-tailscale/report/`:

| Datei | Inhalt |
| --- | --- |
| `proc_version` | `/proc/version` |
| `uname_r`, `uname_m` | `uname -r`, `uname -m` |
| `config.gz` | `/proc/config.gz` |
| `firmware` | erste Zeile von `/etc/prettyversion.txt` |
| `version` | erste Zeile von `/etc/version.txt`: die Build-Nummer, die Amazons Quellarchiv benennt |
| `tun_state` | „tun loaded“ oder „tun not loaded“ und die Zeilen `CONFIG_TUN`, `CONFIG_MODULES`, `CONFIG_MODVERSIONS`, `CONFIG_MODULE_SIG` der Konfiguration |
| `modules/` | die ersten 5 `*.ko`-Dateien unter 200 KB in `/lib/modules/<uname -r>` |

`tools/kmod/build-tun.sh` liest `proc_version`, `uname_r`, `config.gz` und `modules/`. Der Bericht enthält keine Seriennummer und keine Netzwerkdaten.

### Veraltete PID-Datei

Zwei Starts zur selben Zeit können eine PID-Datei hinterlassen, die einen Prozess nennt, der nicht mehr läuft. Vor 0.6.0 zeigte die App dann „Aus“, obwohl tailscaled lief.

- `daemon_pid` in `lib.sh` liest zuerst `/tmp/kindle-tailscale/tailscaled.pid`. Läuft dieser Prozess nicht, fragt es `pidof tailscaled`. Es nimmt die erste PID und schreibt sie in die PID-Datei.
- `current_mode` liest die Modus-Datei. Fehlt die Datei, liest es `"TUN": true` aus `tailscale status --json --peers=false` und schreibt `tun` oder `userspace` in die Modus-Datei.
- `do_status` und das Feld `mode` von `/api/status` nutzen `current_mode`.

## Regeln des App-Servers

`tcpsvd` startet `appkit/server.sh` (den Server des App-Bausatzes) einmal pro Verbindung, mit höchstens 4 Verbindungen gleichzeitig. Das Skript liest die Anfrage von stdin und schreibt die Antwort nach stdout. Es lädt `app/api.sh`, das `lib.sh` lädt und `app_route` festlegt. Es prüft in dieser Reihenfolge:

| Prüfung | Bei Fehler |
| --- | --- |
| Methode ist `GET` | 405 |
| `Host` ist genau `127.0.0.1:<port>` | 403 |
| keine Kopfzeile `Origin` | 403 |
| Parameter t ist der Token der Sitzung | 403 |
| Pfad beginnt mit `/api/`, die Aktion hat nur `a-z 0-9 -` | 404 |
| `app_route` in `app/api.sh` kennt die Aktion | 404 |

Die Funktion `param` liefert einen Parameterwert nur, wenn alle seine Zeichen in `A-Za-z0-9._,-` liegen; sonst liefert sie nichts, und die Aktion antwortet 400. Bis 0.7 schnitt sie den Wert beim ersten anderen Zeichen ab. Pfade und Adressen kommen hex-kodiert und werden mit `param_hex` gelesen, das ungerade Längen, andere Zeichen, mehr als 512 Bytes und Steuerzeichen ablehnt.

| Aktion | Parameter | Antwort | Wirkung |
| --- | --- | --- | --- |
| `status` | keine | 200 mit JSON | Zustand, Adresse, Einstellungen, Sprache, KOReader-Zustand, Anmelde-Link, laufender Job und dessen letzte 4 Zeilen. `mode` ist der Modus in Gebrauch (`tun` oder `userspace`, leer, wenn tailscaled nicht läuft), `mode_setting` ist die Einstellung `mode`. |
| `start`, `restart`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off`, `koreader-proxy-on`, `koreader-proxy-off`, `logout`, `report`, `kmod-fetch` | keine | 202, oder 409 wenn ein Job läuft | `launch.sh <aktion>` als Hintergrund-Job. PID, Name und Ausgabe in `/tmp/kindle-tailscale/job.*` |
| `cancel` | keine | 200 mit JSON | Nur wenn der laufende Job `taildrop` ist: `touch taildrop.cancel`, PID aus `taildrop.pid` beenden. Andere Jobs laufen weiter. |
| `shortlink` | keine | 200 mit JSON | Erstellt den Kurzlink der Anmeldung: `launch.sh shortlink-serve app` im Hintergrund (ak_spawn), wartet bis zu 8 s auf `short.state` `ready` oder `error` (mit `short.reason`: `nowifi`, `nologin`, `firewall`, `port`, `listen`). Der Link ist immer `http://<WLAN-Adresse>:8765/tslogin` (der nächste freie Port bis 8768, wenn 8765 belegt ist); das Feld `short` des Status hat `state`, `link`, `id` (die Endzeit dieses Links, damit die Seite zwei Links unter derselben Adresse unterscheidet), `left`, `host`, `reason`. 409 `confirm`, solange eine Anmeldung auf die Bestätigung wartet. Siehe „Kurzlink“ in [security.md](security.md). |
| `shortlink-close` | keine | 200 mit JSON | Beendet den Kurzlink (Listener, Firewall-Regel, das Ticket für seine eine Nutzung). |
| `login-confirm` | v: `yes` oder `no` | 202, 409 oder 400 | Job: die Antwort auf „Ist das dein Tailscale-Konto?“. `yes` löscht `/var/local/tailscale/login-confirm` und verbindet (`launch.sh restart`), `no` meldet ab. |
| `rollback` | v: Version | 202, 409, oder 400 wenn v nicht aus Ziffern und Punkten besteht | `launch.sh rollback <version>` als Hintergrund-Job |
| `versions` | keine | 200 mit JSON | `current`, `latest`, `kept`, `remote`, `auto_update` und die letzten 5 Zeilen von `update.log`. `remote_versions` läuft mit einer Grenze von 20 s. |
| `catalogs` | keine | 200 mit JSON | OPDS-Adressen aus KOReader (`koreader-proxy.lua catalogs`), jede mit `valid_probe_url` geprüft |
| `probe` | u: Adresse, hex-kodiert | 200 mit JSON, 400 bei ungültiger Adresse | `param_hex`, `valid_probe_url`, `probe`: `curl -x http://<proxy> -m 15`, nur der Statuscode |
| `dirs` | p: Ordner, hex-kodiert (Standard `/mnt/us`) | 200 mit JSON, 400 für einen Pfad außerhalb von `/mnt/us` | `reply_dirs` des Bausatzes: die Unterordner für die Ordnerwahl, ohne versteckte Ordner und Links, höchstens 200 |
| `mkdir`, `rename` | p: Ordner, n: Name, beide hex-kodiert | 200 mit JSON; 400, 403, 409 oder 500 mit Grund | `reply_mkdir` und `reply_rename` des Bausatzes (App-Bausatz 2): **Neuer Ordner** und **Umbenennen** in der Ordnerwahl, nur unter `/mnt/us` |
| `kofiles` | p: Ordner, hex-kodiert | 200 mit JSON, 400 für einen Pfad außerhalb von `/mnt/us` | die `.ko`-Dateien des Ordners mit Name, Größe, vermagic und `fit` (`ok`, `notelf`, `vermagic`, `crc`) und `kernel_vermagic`; siehe „Eigenes Modul“ oben |
| `kouse` | p: Datei, hex-kodiert | 200 mit JSON, 400 mit dem Grund | `kmod_custom_store`: prüfen, nach `/var/local/kindle-tailscale/kmod/custom/` kopieren, `tun_module=custom` |
| `done` | keine | 200 mit JSON | `set_setting onboarding done` |
| `hints-reset` | keine | 200 mit JSON | `hints_reset`: `taildrop_note=again`, `expiry_note=show` (Knopf **Hinweise wieder anzeigen**) |
| `quick` | v: `on`, `off` oder eine Liste | 200 mit JSON, 400 bei ungültigem Wert | `set_setting quick_actions`, `install_scriptlets kts-` mit den gewählten Aktionen, Bibliothek neu einlesen |
| `set` | k: `lang`, `ssh`, `auto_update`, `hostname`, `expiry_note`, `mode`, `taildrop_note` oder `tun_module`, v: Wert | 200 mit JSON, 400 bei anderem Namen oder ungültigem Wert | `set_from_query` des Bausatzes, dann `set_setting`. Für `hostname` erlaubt `valid_setting` nur `A-Za-z0-9-`, kein `-` am Anfang oder Ende, höchstens 63 Zeichen. Für `mode`: `auto`, `tun`, `userspace`. Nach `hostname`, `ssh`, `mode` oder `tun_module` startet die App den Job `restart`, wenn tailscaled lief (`start` lässt ein verbundenes Tailscale, wie es ist). |
| `set` mit k=`taildrop_dir` | v: Ordner, hex-kodiert | 200 mit JSON, 400 `value` oder `notdir` | siehe „Taildrop-Ordner“ oben |

Antworten haben `Cache-Control: no-store` und keine CORS-Kopfzeile. Die Gründe stehen in [security.md](security.md).

## Dateien des Pakets

| Datei | Aufgabe |
| --- | --- |
| `manifest.json` | KPM-Metadaten: ID, Version, Plattformen |
| `install.sh` | KPM-Hook nach dem Entpacken. Legt Ordner an, kopiert den App-Eintrag und je nach `quick_actions` die Quick Actions, registriert die App-Seite, installiert die Tailscale-Programme. In einer vorhandenen `settings.txt` ohne `taildrop_dir` schreibt es `/mnt/us/documents`. Startet Tailscale nach einem Upgrade neu, wenn es vorher lief. Endet immer mit 0. |
| `uninstall.sh` | KPM-Hook vor dem Löschen. Stoppt Tailscale und den App-Server. Mit `upgrade` merkt es sich, ob Tailscale lief, und lässt alles außer dem Paketordner stehen. Ohne `upgrade` entfernt es Scriptlets, App-Seite und Registrierung, die Programme in `bin/` und den Autostart-Job. Endet immer mit 0. |
| `launch.sh` | Alle Aktionen: `app`, `app-watch`, `quick-on`, `quick-off`, `quick`, `koreader-proxy-on`, `koreader-proxy-off`, `start`, `restart`, `stop`, `status`, `hints-reset`, `taildrop`, `update`, `rollback`, `logout`, `auto-update`, `autostart-on`, `autostart-off`, `autostart-run`, `dns-keeper`, `report`, `kmod-fetch` |
| `lib.sh` | Setzt die Namen des App-Bausatzes und lädt `appkit/appkit.sh`. Pfade, die Tailscale-Einstellungen (`app_valid_setting`, `valid_taildrop_dir`), Prüfungen, TUN (`tun_ready`, `load_tun_module`, die Modul-Prüfungen `ko_*`, `kernel_modinfo`, `kmod_custom_store`), `spawn`, Downloads, Versionen, KOReader-Funktionen, der Test einer Adresse |
| `appkit/` | Der App-Bausatz von kindle-devkit, unverändert: `appkit.sh` (Einstellungen, Texte, JSON, App-Registrierung, Sitzung, Autostart, Quick Actions), `server.sh` (HTTP-Prüfungen, Jobs), `web/` (`appkit.js`, `appkit.css`, Status- und Aktionssymbole, Flaggen), `i18n/` (Texte `kit.*`) |
| `tailscale.version` | Gepinnte Tailscale-Version mit SHA-256 |
| `settings.default` | Vorlage für `settings.txt` |
| `kmod/<name>/` | `tun.ko` für einen Kernel-Build des Kindle, mit `proc_version`, `sha256` und `SOURCE.txt`. Siehe „TUN-Modus“ oben. |
| `kmod/LICENSE-GPL-2.0` | Lizenztext von `tun.ko`. `load_tun_module` überspringt ihn, weil er kein Ordner mit `tun.ko` ist. |
| `LICENSE`, `NOTICE.md`, `THIRD_PARTY.md` | Nur im gebauten Paket, siehe „Rechtliche Dateien“ unten |
| `i18n/<code>.txt` | Eine Sprachdatei pro Sprache: Texte der Skripte und der App |
| `scriptlets/kts-app.sh` | Bibliothekseintrag **Tailscale** mit Symbol. Öffnet die App. |
| `scriptlets/kts-*.sh` | die 7 Quick Actions, je eine pro Aktion |
| `app/api.sh` | Die Aktionen der App (`app_route`), siehe „Regeln des App-Servers“ |
| `app/shortlink-http.sh` | Eine Anfrage an den Kurzlink der Anmeldung (busybox `tcpsvd` auf der WLAN-Adresse, gestartet von `launch.sh shortlink-serve`): Subnetz, nur `GET /tslogin` (beliebige Schreibweise), einmal, 302 zum Anmelde-Link; jeder andere Pfad 404 |
| `app/koreader-proxy.lua` | Liest und ändert den Proxy in den KOReader-Einstellungen. Läuft mit dem luajit von KOReader. |
| `app/waf/` | App-Seite: `index.html`, `app.js`, `app.css`, `config.xml`, `qrcode.js` (Kazuhiko Arase, MIT) und das App-Symbol `icons/app.png`. Flaggen, Status-Symbole und der Stift kommen aus `appkit/web/`. |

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
| Taildrop-Dateien | `taildrop_dir`: `/mnt/us/taildrop` (neue Installationen) oder `/mnt/us/documents` (Installationen vor 0.8.0) | über USB lesbar; nur Dateien in `documents/` zeigt die Bibliothek |
| Zustand | `/var/local/tailscale/` | nicht über USB lesbar, übersteht Neustarts |
| Update-Log und Zeit der letzten Prüfung | `/var/local/tailscale/update.log`, `update.checked` | übersteht Neustarts, damit der Wochenrhythmus stimmt |
| App-Seite, `i18n.js` und `session.js` | `/var/local/mesquite/kindle-tailscale/` | mesquite lädt die Seite von dort. Liegt nicht im Systembereich. |
| App-Registrierung | `/var/local/appreg.db` | Register des Kindle-Anwendungsmanagers. Liegt nicht im Systembereich. |
| Logs, PID, Modus, App-Server-PID, Job-Dateien, Taildrop-PID und Abbruch-Markierung, Update-Sperre, Liste der Versionen, PID des DNS-Wächters (`dns.pid`), DNS-Datei des WLANs (`resolv.wifi`) | `/tmp/kindle-tailscale/` | tmpfs, damit `/var/local` nicht vollläuft |
| DNS des Kindle im TUN-Modus | `/var/run/resolv.conf` | tmpfs. `/etc/resolv.conf` zeigt darauf. Nur mit `tun_dns=on` geändert. |
| Geräte-Bericht | `/mnt/us/kindle-tailscale/device-report.tar.gz` | nur nach `launch.sh report` oder **Geräte-Bericht erstellen**. Der Nutzer kopiert ihn per USB. |
| Geladene TUN-Module | `/var/local/kindle-tailscale/kmod/<name>/` | nur nach **Modul suchen**; geprüft, bevor es gespeichert wird. Nicht über USB lesbar. |
| Eigenes TUN-Modul | `/var/local/kindle-tailscale/kmod/custom/` | nur nach **Dieses Modul verwenden** in den Einstellungen; geprüft, bevor es gespeichert wird |
| CRCs des Kernels | `/var/local/kindle-tailscale/kmod/kernel/` (`crcs`, `vermagic`, `proc_version`); pro Start auch `/tmp/kindle-tailscale/kernel.*` | aus den Modulen des Systems gelesen, wenn ein Modul des Pakets nicht genau zu `/proc/version` passt |
| Modul dieses Pakets geladen | `/tmp/kindle-tailscale/tun_loaded` | `package <name>` oder `custom`; tmpfs, wie das Modul |
| TUN-Grund | `/tmp/kindle-tailscale/tun_reason` | tmpfs, bei jedem Start von tailscaled geschrieben |
| Autostart-Job | `/etc/upstart/kindle-tailscale.conf` | nur nach Autostart **An**. Geschrieben von `ak_autostart_on` des Bausatzes; der Text ist Byte für Byte der Job von 0.7 und früher (`tests/fixtures/kts-autostart.conf`), und ein vorhandener Job wird nicht neu geschrieben. Er führt `launch.sh autostart-run` bei jedem `framework_ready` aus, auch nach einem Neustart der Oberfläche; `do_autostart_run` lässt ein laufendes tailscaled mit BackendState Running oder Starting weiterlaufen (und startet im TUN-Modus den DNS-Wächter neu, falls er fehlt) und startet es nur sonst. |

## Status-Symbole

Der Ordner `appkit/web/icons/` des Bausatzes hat 4 Status-Symbole, 56 × 56 Pixel, schwarz-weiß für E-Ink. `stateIcon(s)` in `app.js` wählt einen Namen:

| Name | Bedingung, in dieser Reihenfolge geprüft | Bild |
| --- | --- | --- |
| `ok` | `state` ist `Running` | schwarzer Kreis mit weißem Häkchen |
| `wait` | ein Job läuft, oder `state` ist `Starting` oder `NoState` | Kreis mit 3 Punkten |
| `login` | `state` ist `NeedsLogin` oder `NeedsMachineAuth` | Kreis mit Ausrufezeichen |
| `off` | alle anderen Fälle, auch ohne Status | Kreis mit X |

`AK.iconImg(name)` liefert das Tag `<img class="sicon" src="icons/state-<name>.svg">`. Der Hauptbildschirm zeigt es neben dem Zustand, der Einrichtungs-Assistent in Schritt `login`. `AK.setIcon` wechselt das Bild nur, wenn sich der Name ändert. So zeichnet der E-Ink-Bildschirm es nicht bei jedem Status neu.

Der Stift `icons/edit.svg` des Bausatzes markiert die Knöpfe, die einen Bearbeiten-Dialog öffnen: den Gerätenamen, den Taildrop-Ordner und **Gerätenamen ändern** im Einrichtungs-Assistenten. Die Kindle-Schrift hat kein Stift-Zeichen (U+270E), darum ist es ein SVG.

**App-Symbol:** `tools/make-icon.py` (aus kindle-devkit) zeichnet beide Bilder der App aus einem Symbol, `tools/icons/tailscale.svg` (drei verbundene Knoten in einem Rahmen; eigene Arbeit, nicht das Tailscale-Logo, siehe [NOTICE.md](../../NOTICE.md)):

```sh
python3 tools/make-icon.py --symbol tools/icons/tailscale.svg --name Tailscale \
    --scriptlet package/scriptlets/kts-app.sh --square package/app/waf/icons/app.png
```

- die Bibliothekskachel in der Zeile `# Icon:` von `scriptlets/kts-app.sh`: 477 × 729 Pixel, das Symbol und der Name „Tailscale“ in DejaVu Serif Bold, wie die Kachel von Jobman
- `icons/app.png` für den Ladebildschirm: 240 × 240 Pixel, nur das Symbol

Beide sind Graustufen mit den 16 Stufen des Bildschirms. Dasselbe Symbol und dieselben Werkzeug-Versionen ergeben byte-gleiche Dateien; `tests/run.sh` prüft das, wenn Pillow, `rsvg-convert` und DejaVu Serif da sind.

`register_waf` kopiert zuerst `appkit/web/`, dann `app/waf/` in den Seiten-Ordner.

## Sprachen

Jede Sprache ist eine Datei `package/i18n/<code>.txt`. Der Code hat 2 Kleinbuchstaben, zum Beispiel `de`, oder die Form `de_AT`.

- Jede Zeile hat einen Schlüssel, das Zeichen `=` und den Text, zum Beispiel `app.connect=Verbinden`. Zeilen mit `#` am Anfang sind Kommentare.
- `{1}`, `{2}` und so weiter sind Platzhalter.
- `_name` ist der Name der Sprache in dieser Sprache. `_flag` ist der Name des Flaggenbilds in `appkit/web/flags/`, ohne `.svg`.
- Schlüssel ohne Vorsilbe sind Meldungen der Skripte. Schlüssel mit `app.` sind Texte der App.

**Welche Sprache:** `lang` liest die Einstellung `lang`. Bei `lang=auto` liest `system_lang` die Zeile `LANG=` aus `/var/local/system/locale`, zum Beispiel `de_DE`. `resolve_lang` nimmt dann die erste Datei, die es gibt: `de_DE.txt`, `de.txt`, `en.txt`.

**Skripte:** `msg KEY ARG …` gibt eine Meldung aus. Es liest den Text aus der benutzten Sprache, dann aus `en.txt`, sonst nimmt es den Schlüssel selbst. Es ersetzt `{1}`, `{2}` durch die Argumente.

Der Bausatz bringt eigene Texte in `appkit/i18n/<code>.txt` mit (Schlüssel `kit.*`, zum Beispiel die Ordnerwahl). Ein Schlüssel, der der App fehlt, kommt von dort; ein Schlüssel in der Datei der App gewinnt.

**App:** Bei jedem Start der App schreibt `register_waf` mit `write_i18n_js` alle Sprachdateien in eine Datei `i18n.js`, die Texte des Bausatzes zuerst:

```text
var AK_I18N = {"de":{"kit.cancel":"Abbrechen",…,"_name":"Deutsch",…},"en":{…}};
```

`write_i18n_js` maskiert Backslashes und Anführungszeichen. `AK.t(key, …)` in der Seite liest `app.<key>` aus der Sprache in `status.lang` (`AK.setLang`), dann aus `en`, sonst nimmt es den Schlüssel, und füllt `{1}`, `{2}`. `status.lang` kommt von `lang` auf dem Server. So nutzen App und Skripte immer dieselbe Sprache. Der Sprach-Dialog des Bausatzes listet alle Sprachen in `AK_I18N`, sortiert nach `_name`, jede mit dem Bild `flags/<_flag>.svg`.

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
- Der Assistent zeichnet sich in den Dialog des Bausatzes (`AK.dialog`). Er zeichnet sich bei jedem neuen Status neu, damit Anmeldung und Jobs sich aktualisieren, während er offen ist; dasselbe HTML zeichnet er nicht noch einmal.
- Er öffnet sich einmal pro Laden der Seite, wenn `status.onboarding` nicht `done` ist. **Schließen** in Schritt 1 und **Fertig** in Schritt 9 rufen `done` auf. Der Server setzt dann `onboarding` auf `done`.
- Der Sprach-Dialog, der Gerätenamen-Dialog, der Netzwerkmodus-Dialog und der Quick-Actions-Dialog kehren beim Schließen zum Assistenten zurück. Der Bausatz hat einen Dialog zur Zeit, darum wartet `subDialog` in `app.js`, bis der andere Dialog zu ist, und zeichnet dann den Assistenten neu. Der Dialog für den Taildrop-Ordner kommt nach der Ordnerwahl genauso zurück.
- Schritt `mode` zeigt die Einstellung (`mode_setting`) und den Modus in Gebrauch (`mode`) mit dem Knopf **Netzwerkmodus wählen**. Er ist immer erledigt. Der Dialog `openModeDialog` ist derselbe wie im Hauptbildschirm: Eine andere Wahl ruft `set?k=mode` auf und, wenn tailscaled lief, den Job `start`.
- Schritt `login` zeigt das Status-Symbol, den Gerätenamen mit dem Knopf **Gerätenamen ändern** (mit dem Stift) und den Text `app.qrMaking`, solange der Job `start` ohne Anmelde-Link läuft.
- Schritt `test` ruft einmal `catalogs` auf. Für jeden Test kodiert `AK.hex` die Adresse als UTF-8 und ruft `probe?u=<hex>` auf. Der Server lehnt eine Adresse mit Zeichen außerhalb von `valid_probe_url` ab (400), und die App zeigt den Code 000. Ein Code außer 000, der nicht mit 5 beginnt, zählt als Erfolg.

## Lebenszyklus mit KPM

| Ereignis | KPM ruft auf | Wirkung |
| --- | --- | --- |
| Installation | `install.sh` | Ordner, App-Eintrag, App-Seite, Programme |
| Upgrade (`kpm install` mit höherer Version) | `uninstall.sh upgrade`, Paketordner löschen, entpacken, `install.sh upgrade` | Programme, gespeicherte Versionen, Einstellungen, Zustand und Autostart bleiben. Seit 0.10.0 läuft tailscaled weiter (es läuft aus seiner Kopie in `/var/local`); nur der DNS-Wächter hält an, und das neue Paket startet seinen eigenen. `install.sh upgrade` startet tailscaled nur neu, wenn sich die Programme oder die Start-Logik geändert haben (siehe [App-Updates](#app-updates)). Bis 0.9.1 hat `uninstall.sh upgrade` es angehalten, darum startet das erste Upgrade von so einer Version es noch neu (Marke `restart-after-upgrade`). |
| `install.sh` endet mit Fehler | `uninstall.sh` **ohne** `upgrade`, dann Paket löschen | Deshalb endet `install.sh` immer mit 0. Während eines Selbst-Updates der App verhält sich das vollständige `uninstall.sh` wie `upgrade` (`ak_update_keep_on_uninstall`), und der Updater installiert die Version davor wieder. Während eines Selbst-Updates der App verhält sich das vollständige `uninstall.sh` wie `upgrade` (`ak_update_keep_on_uninstall`), und der Updater installiert die Version davor wieder. |
| Deinstallation | `uninstall.sh`, dann Paketordner löschen | Scriptlets, App-Seite und Registrierung, Programme in `bin/` und Autostart-Job sind weg. Einstellungen, Zustand, `versions/` und `koreader-backup/` bleiben. KOReader wird nicht geändert. |
| Nach der Deinstallation und nach einer Änderung der Quick Actions | `lipc-set-prop com.lab126.scanner doFullScan 1` | Die Bibliothek wird neu eingelesen. Das dauert 1 bis 2 Minuten. |

## App-Updates

Die App aktualisiert sich selbst über KPM mit dem App-Kit (Kit 3; Prüfung, Kachel in der Bibliothek, Updater und Rückfall stehen unter „Updates“ in `docs/appkit.md` von kindle-devkit). Quelle: `https://github.com/rorar/kindle-tailscale/releases/latest/download/manifest.v2.json` (`AK_UPDATE_URL` in `lib.sh`, `update_url` für eine andere). Das ist getrennt von den Tailscale-Programmen (`auto_update`, [Versionen und Updates](#versionen-und-updates)).

Was davon Tailscale ist:

- **tailscaled gehört nicht zum App-Update.** `start_daemon` schreibt `/tmp/kindle-tailscale/tsd.stamp`: eine MD5-Summe aus Größe und Zeit von `bin/tailscale` und `bin/tailscaled`, den SHA-256-Dateien der tun-Module des Pakets und dem Text der Start-Logik (die Funktionen `TSD_START_FUNCS` in `launch.sh` und `lib.sh`: `start_daemon`, `kill_daemon`, `firewall_open`, `firewall_close`, `tun_ready`, `load_tun_module`, `kmod_dirs`, `kmod_insmod`, `kmod_sha_ok`, `ko_fits`, `crcs_fit`, `run_copy`, `up_args`, `netfilter_present`, `system_tun`). `install.sh upgrade` ruft `launch.sh upgrade-resume`: Dieselbe Summe im neuen Paket heißt, tailscaled läuft mit seiner PID weiter, nur der DNS-Wächter startet neu (TUN-Modus); eine andere Summe heißt `do_start restart` im selben Modus. Vor 0.10.0 hat jedes App-Update Tailscale angehalten und neu gestartet (etwa 25 s ohne Tailnet).
- **Hooks:** `app_update_busy` (ein Update der Tailscale-Programme läuft: `update.lock`), `app_update_snapshot` (PID, Modus, BackendState, Summe von tailscaled vor dem Update), `app_update_health` (ein tailscaled, das vorher lief, läuft nach dem Update im selben Modus und ist wieder `Running`, wenn es das war, binnen 45 s; ob es seine PID behalten hat, steht im Log).
- **Anstöße:** Das Kit prüft beim Öffnen der App; Tailscale prüft zusätzlich nach einem Verbinden (`do_start`), beim Autostart (`autostart-run`) und etwa alle 10 Minuten im DNS-Wächter.

## Warum diese Web-Oberfläche keinen root-Dienst braucht

qingshan/tailscale zeigt ebenfalls eine Web-Oberfläche (WAF). Eine WAF kann keine Shell-Befehle ausführen. qingshan nutzt darum einen LIPC-Dienst, der dauerhaft läuft und Befehle als root annimmt, und zwar von jedem Programm auf dem Kindle. qingshan startet diesen Dienst über einen eigenen Job im Systembereich.

Dieses Paket löst das anders:

- **Nur solange die App offen ist:** Den App-Server startet das Scriptlet, das du antippst. Das Scriptlet läuft ohnehin als root. Es braucht keinen Job im Systembereich und keinen dauerhaften Dienst. Der Wächter stoppt den App-Server, wenn du die App verlässt, spätestens nach 30 Minuten. Die Tailscale-Verbindung (tailscaled) läuft dabei weiter. Nur die Knöpfe der App brauchen den App-Server.
- **Feste Aktionen:** Der Server kennt 21 Aktionen. Werte prüft er wie die Werte aus `settings.txt`. Es gibt keinen allgemeinen Befehlskanal.
- **Token und Prüfungen:** Zufälliger Port, zufälliger Token, nur `127.0.0.1`, Prüfung von `Host` und `Origin`, keine CORS-Kopfzeile.

Die verbleibende Grenze steht in [security.md](security.md): Ein Programm, das auf dem Kindle läuft, kann `session.js` lesen, solange die App offen ist.

## Warum nicht tailscale_kual

tailscale_kual braucht KUAL. KUAL läuft mit modernen Jailbreaks ab Firmware 5.19.4 nicht mehr. tailscale_kual legt außerdem den Geräteschlüssel in den USB-Speicher. Dieses Paket übernimmt die Startlogik von tailscale_kual (MIT-Lizenz) und ändert die Ablage.

## Ausgabe auf dem Bildschirm

Der Launcher leitet stdout und stderr an fbink. Die Skripte schreiben deshalb nur mit `msg` oder `echo`. Die Scriptlets verwerfen stderr von `kpm`, weil KPM dort Kopfzeilen ausgibt. Hintergrundprozesse bekommen `</dev/null >datei 2>&1`. Sonst bekommt fbink kein Dateiende, und das Scriptlet endet nicht.

In der App gehen die Meldungen eines Jobs nach `/tmp/kindle-tailscale/job.out`. Die App zeigt die letzten 4 Zeilen davon.
