# Plan: KPM-Paket „kindle-tailscale“ für alle jailbreakbaren Kindles

## Kontext

Heute läuft Tailscale auf dem PW4 als Bastellösung:
- die Skripte von `tailscale_kual` in `/mnt/us/extensions/tailscale/`,
- 4 Scriptlets als Bedienung,
- der Zustand in `/var/local/tailscale/`,
- Node `kindle` mit `tag:kindle`.

Daraus soll ein sauberes KPM-Paket werden, ähnlich wie qingshan/tailscale. Entscheidungen des Nutzers vom 8.12.:
- **Für alle Kindle-Modelle.** Die Funktionen bleiben wie heute (Start, Stop, Status, Taildrop), dazu kommen Einstellungen.
- **Autostart als Einstellung.** Erst das Einschalten berührt den Systembereich.
- **Privates GitHub-Repo** in eigenem Ordner außerhalb des Kindle-Projektordners.

Erkenntnisse aus der Analyse von qingshan/tailscale (Quellen im Scratchpad unter `research/`):
- **USB-sichtbarer Paketordner:** KPM entpackt Pakete nach `/mnt/us/kmc/kpm/packages/<id>/`. Schlüssel gehören dort nicht hin.
- **upstart-Job:** qingshans Job startet nur seinen Steuer-Daemon `tsctl`, nie tailscaled. Für die Funktion ist er unnötig.
- **Root-Daemon:** `tsctl` führt jeden per LIPC gesendeten Befehl als root aus, für jeden Absender. Eine WAF-Oberfläche braucht so einen Daemon. **Darum: keine WAF und kein Daemon.** Die Bedienung läuft über Scriptlets, die per gandalf/su schon als root laufen.
- **Privates Repo:** KPM liest Repos auch über `file://` (`KPM/src/index.c:195`), also funktioniert ein lokales Repo auf dem Kindle.
- **Plattformen:**
  - KPM unterscheidet `kindlepw2` (Softfloat) und `kindlehf`.
  - `supported_platforms: ["kindlepw2", "kindlehf"]`. KPM selbst wird nur für diese 2 gebaut.
  - Die Plattform legt KPM beim Kompilieren fest. KPM erkennt das Modell nicht. Darum prüfen `install.sh` und `launch.sh` zur Laufzeit den Kernel: Go ab 1.24, also auch Tailscale, braucht Linux ≥ 3.2 ([go.dev/doc/go1.24](https://go.dev/doc/go1.24)). Ist der Kernel älter, kommt eine klare Meldung, und Start wird verweigert. Ältere `kindlepw2`-Geräte mit 3.0.35 gelten deshalb als „unbekannt/wahrscheinlich nicht“.
  - Tailscales `arm`-Build ist statisch gelinkt. Das Paket enthält nur Shell-Skripte.
- **TUN:** Der PW4-Kernel hat kein TUN. **Standard ist Userspace.** TUN gibt es nur als Einstellung `mode=tun`, mit Rückfall auf Userspace, wenn tailscaled nicht startet.
- **Verifiziert am 8.12.:** Ein Prüf-Agent (Fable 5.2) hat den Plan gegen KPM-, sh_integration- und Hotfix-Quellen geprüft. Seine Korrekturen sind unten eingearbeitet. Die Belege stehen im Abschnitt „Korrekturen aus der Prüfung“.

## Ziel-Repo

`~/Code/kindle-tailscale/`. Git-Identität rorar, GitHub `rorar/kindle-tailscale` (privat). Lizenz MIT. `LICENSE` enthält zusätzlich den vollständigen Copyright- und Erlaubnistext von tailscale_kual (MIT). Code des KOReader-Plugins wird nicht kopiert, weil sein Paket keine Lizenzdatei hat. Das Verfahren dort dient nur als Vorbild, der Code entsteht neu. Hinweis im README: Das Projekt stammt nicht von Tailscale oder Amazon, und die Tailscale-Programme werden nur heruntergeladen.

```
kindle-tailscale/
├── package/                 # Inhalt des .kpkg
│   ├── manifest.json        # id kindle-tailscale, platforms kindlepw2+kindlehf
│   ├── install.sh           # Kernel prüfen, Ordner anlegen, Binaries übernehmen/holen+prüfen, Scriptlets kopieren; endet IMMER mit 0
│   ├── uninstall.sh         # stoppen, Scriptlets+.sdr entfernen; ohne "upgrade": Binaries+Autostart-Job entfernen; endet IMMER mit 0
│   ├── launch.sh            # Verteiler: start|stop|status|taildrop|update|autostart-on|autostart-off|autostart-run
│   ├── lib.sh               # Pfade, Ausgabe (fbink/eips), Moduswahl, Download+SHA-256
│   ├── tailscale.version    # gepinnte Version + SHA-256 (arm), z. B. 1.106.4 / 6ecc5b5f…
│   └── scriptlets/kts-*.sh  # je Aktion ein Scriptlet (Präfix kts-, keine Kollision mit Altlösung) → `kpm launch kindle-tailscale <aktion> 2>/dev/null`
├── tools/build.sh           # packt selbst: tar --owner=0 --group=0 --numeric-owner | gzip; erzeugt Repo neu (manifest.v2.json, Pfad ausdrücklich)
├── tests/                   # Shell-Tests mit Stub-Binaries (busybox sh), shellcheck
├── README.md                # Überblick + Wegweiser zu den Dokumenten (DE)
├── README.en.md             # dasselbe auf Englisch
├── CHANGELOG.md             # Keep-a-Changelog, je Version
├── LICENSE                  # MIT, mit Hinweis auf tailscale_kual
└── docs/
    ├── de/ …                # deutsche Fassung (siehe Abschnitt Dokumentation)
    └── en/ …                # englische Fassung, gleiche Dateinamen
```

## Dokumentation für verschiedene Benutzergruppen

Jede Gruppe bekommt ein eigenes Dokument. Jedes Dokument beginnt mit einem Satz „Für wen“ und „Was du danach kannst“. Alle Dokumente gibt es auf Deutsch und auf Englisch. Die Sprache folgt dem Stil von deutschen Anleitungen: kurze Sätze, nummerierte Schritte, eine Handlung pro Schritt, Warnungen vor dem Schritt. Beispiele nutzen erfundene Werte (`100.64.0.1`, `example.ts.net`, `tskey-auth-XXXX`), nie echte Daten.

| Dokument | Zielgruppe | Inhalt |
| --- | --- | --- |
| `docs/*/quickstart.md` | **Einsteiger**: Kindle gejailbreakt, nie ein Terminal benutzt | Voraussetzungen-Checkliste (Jailbreak mit KPM und Hotfix, WLAN, Tailscale-Konto). Woher man das `.kpkg` bekommt (Release, später öffentliches Repo). Installation per Installations-Scriptlet `kts-install.sh` statt langer `file://`-Pfade in der Suchleiste. Installation in 6 Schritten nur mit USB und Suchleiste. Anmeldung per Auth-Key-Datei. KOReader-Proxy einstellen. „Woran sehe ich, dass es läuft“. Deinstallation. Kein Fachwort ohne Erklärung. |
| `docs/*/user-guide.md` | **Alltagsnutzer** | Jedes Scriptlet mit Zweck und Bildschirmmeldung. Alle Einstellungen in `settings.txt` mit Standardwert und Wirkung. Taildrop. Update der Tailscale-Programme, online und offline. Autostart ein/aus mit Risiko-Kasten und Notschalter `NO_AUTOSTART`. Akku und Standby bei Autostart. Verhalten nach Werksreset (neuer Node) und nach Firmware-Update. |
| `docs/*/troubleshooting.md` | **Nutzer mit Problem** | Tabelle Symptom → Ursache → Lösung: Scriptlets fehlen (Bibliothek neu einlesen), Download scheitert (Offline-Weg mit `.tgz`), Login-URL abgelaufen, Proxy antwortet nicht, WLAN schläft, Kindle bootet nach Autostart nicht sauber (Notschalter, Job über USB-Netz/SSH entfernen). Wo die Logs liegen und was man in einem Issue angibt, ohne Schlüssel zu teilen. |
| `docs/*/tailnet-admins.md` | **Tailnet-Verwalter** | Auth-Key-Arten (einmalig, vorab genehmigt, mit Tag). Tag `tag:kindle` und Ablauf des Schlüssels. Beispiel-Policy in HuJSON mit Grants nur auf Medienserver-Ports, SSH nur mit `check`, Policy-Tests. Was der Kindle im Userspace-Modus erreichen kann und was nicht. Node entfernen. |
| `docs/*/security.md` | **Sicherheitsbewusste Nutzer** | Welche Datei wo liegt und wer sie lesen kann (USB-sichtbar vs. `/var/local` vs. tmpfs). FAT überschreibt gelöschte Dateien nicht, darum Einmal-Auth-Keys. Login-URL-Datei. Tailscale-SSH als root, standardmäßig aus. Log-Upload an Tailscale und `no_logs`. Die eine Hook-Ausnahme im Systembereich (Deinstallation entfernt den Autostart-Job). Was das Paket als root tut. Die einzige Schreibstelle im Systembereich (Autostart) und warum sie aus ist. Prüfung der Downloads per SHA-256. Kein Root-Daemon, keine WAF. Bekannte Grenzen. Wie man Sicherheitsprobleme meldet. |
| `docs/*/compatibility.md` | **Besitzer anderer Modelle** | Tabelle Modell → Plattform (`kindlehf`/`kindlepw2`) → Status (getestet/erwartet/nicht unterstützt) → Modus (TUN/Userspace). Wie man das eigene Gerät prüft: `uname -r` muss ≥ 3.2 sein, wegen Go 1.24. Außerdem `/dev/net/tun` und das Hotfix-Flag `MNTUS_EXEC`. Vorlage für einen Geräte-Bericht. |
| `docs/*/migration.md` | **Umsteiger** von tailscale_kual, qingshan/tailscale oder dem KOReader-Plugin | Alle nutzen Port 1055 und beenden fremde tailscaled-Prozesse. Darum gibt es Schritte zum Entfernen der Altlösung, zur Übernahme von Zustand und Programmen und zum Prüfen danach. |
| `docs/*/architecture.md` | **Entwickler und Mitwirkende** | Ablauf Scriptlet → `kpm launch` → `launch.sh` → tailscaled. Dateiablage-Tabelle. Moduswahl. Lebenszyklus der KPM-Hooks (install, upgrade, uninstall). Abgrenzung zu qingshan/tailscale und tailscale_kual mit Gründen. |
| `docs/*/development.md` | **Entwickler und Mitwirkende** | Werkzeuge (shellcheck, busybox, python3). Tests ausführen. Paket bauen. Lokales `file://`-Repo auf dem Kindle. Release-Ablauf mit Versionsnummer und CHANGELOG. Stilregeln (POSIX-sh, keine Bashismen). |

Zusätzlich:
- **README.md:** 1 Absatz „Was ist das“, die Funktionsliste, eine Kompatibilitäts-Kurzfassung, dann ein Wegweiser „Du bist … → lies …“ zu den Dokumenten oben.
- **Bildschirmtexte:** Die fbink-Meldungen der Scriptlets sind kurz und nennen bei Fehlern den nächsten Schritt und das passende Kapitel in `troubleshooting.md`.
- **settings.txt:** Jede Einstellung hat eine Kommentarzeile mit Bedeutung und Standardwert, damit sie ohne Doku verständlich ist.

Prüfung der Doku: Jeder Befehl und jeder Pfad in den Dokumenten wird gegen das Paket geprüft (Skript `tests/check-docs.sh`: alle in Backticks genannten Paketpfade und Scriptlet-Namen müssen existieren). Den Quickstart spiele ich auf dem PW4 einmal Schritt für Schritt nach.

## Ablage auf dem Kindle

| Was | Wo | Warum |
| --- | --- | --- |
| Paket-Skripte | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | Vorgabe von KPM |
| tailscale, tailscaled | `/mnt/us/kindle-tailscale/bin/` | Etwa 70 MB, für `/var/local` (176 MB frei) zu groß. Ausführbar nur dank Hotfix-Flag `/MNTUS_EXEC`, das ist eine Voraussetzung. Die Binaries bleiben beim Upgrade. |
| Einstellungen ohne Geheimnisse | `/mnt/us/kindle-tailscale/settings.txt` | Per USB editierbar. Wird als `schlüssel=wert` gelesen, nicht per `.` eingebunden. CRLF und BOM werden entfernt. |
| Auth-Key zum Einwerfen | `/mnt/us/kindle-tailscale/auth.key` | Wird beim Start bereinigt (CRLF, BOM), nach `/var/local/tailscale/` verschoben und auf USB gelöscht. Nach erfolgreicher Anmeldung auch dort gelöscht. Übergabe als `--auth-key=file:<pfad>`, falls `tailscale up --help` das bestätigt, sonst nicht in der Befehlszeile sichtbar machen. |
| Zustand | `/var/local/tailscale/` (700, root) | Nicht USB-sichtbar, übersteht Neustarts. Derselbe Ordner wie heute. Ein Werksreset löscht ihn, danach meldet sich der Kindle als neuer Node an (in der Doku genannt). |
| Logs | `/tmp/kindle-tailscale/` (tmpfs) | Nicht in `/var/local`, sonst läuft bei Autostart die Partition mit `appreg.db` voll. Größengrenze 64 KB je Datei bei jedem Start. |
| Login-URL | Bildschirm + `/mnt/us/kindle-tailscale/login-url.txt` | Wird nach erfolgreicher Anmeldung und bei Stop gelöscht. Steht in `security.md`. |
| Autostart-Job (nur nach Einschalten) | `/etc/upstart/kindle-tailscale.conf` | einzige Schreibstelle im Systembereich |

## Verhalten

- **Laufzeitprüfung:** Vor jeder Aktion müssen 3 Bedingungen gelten. Sonst kommt eine Meldung mit Verweis auf `compatibility.md`.
  - Der Kernel ist mindestens 3.2.
  - `/mnt/us` ist ausführbar.
  - Für Download und Update sind mindestens 170 MB frei.
- **Ausgabe:** Die Skripte schreiben nur mit `echo`. Der sh_integration-Launcher leitet stdout und stderr ohnehin an fbink. Die Scriptlets rufen `kpm launch … 2>/dev/null` auf, damit die Kopfzeilen von KPM nicht auf dem Bildschirm landen.
- **Hintergrundprozesse:** tailscaled startet mit `</dev/null >log 2>&1 &`. Sonst bekommt fbink kein Dateiende, und das Scriptlet hängt.
- **Zeitlimits:** Ein eigenes Zeitlimit in `lib.sh` (Hintergrund-`sleep` plus `kill`) ersetzt `timeout`. Ältere busybox-Versionen kennen nur `timeout -t`.
- **Modus:**
  - Standard ist `mode=userspace`.
  - `mode=tun` ist Opt-in: `modprobe tun`, Geräteknoten prüfen und notfalls mit `mknod /dev/net/tun c 10 200` anlegen. Dann starten mit `--netfilter-mode=off` und `--accept-dns=false`. Die iptables-Regeln `INPUT -i`/`OUTPUT -o tailscale0 ACCEPT` kommen mit `-C` vor `-I`. Stop entfernt sie in einer Schleife. Läuft tailscaled nach 3 s nicht, fällt der Start auf Userspace zurück.
  - Der Proxy hört immer auf `127.0.0.1:1055`, SOCKS5 und HTTP auf demselben Port. Laut Tailscale-Doku ist das erlaubt.
- **Start:**
  1. Laufzeitprüfung.
  2. tailscaled starten.
  3. `tailscale up` mit Zeitlimit 30 s, mit gespeichertem Zustand.
  4. Ohne Zustand den Auth-Key nehmen.
  5. Ohne Key die Login-URL mit Zeitlimit aus der Ausgabe von `tailscale up` lesen, anzeigen und speichern.
- **Status:** BackendState, eigene Tailscale-IP, Modus, Proxy-Adresse und Version.
- **Taildrop:** `tailscale file get` in den eingestellten Ordner, danach `lipc-set-prop com.lab126.scanner doFullScan 1`.
- **Update:** Eine Sperrdatei verhindert doppelte Läufe. Die Programme werden in einen Staging-Ordner geladen und gegen die `.sha256` von pkgs.tailscale.com geprüft. Erst danach werden sie getauscht, die alten bleiben als `.bak`. Ohne Netz geht es auch offline: Eine per USB kopierte `tailscale_<ver>_arm.tgz` wird gegen die gepinnte SHA-256 geprüft.
- **install.sh:**
  - Liegen bereits Programme in passender Version vor (`tailscale version`), übernimmt das Skript sie. Das betrifft auch `/mnt/us/extensions/tailscale/bin/` der Altlösung und spart 33 MB Download.
  - Nach dem Anlegen der Ordner endet das Skript **immer** mit 0. Sonst ruft KPM `uninstall.sh` ohne `upgrade` auf und löscht alles (`KPM/src/install.c:584-594`).
- **uninstall.sh:** Das Skript endet immer mit 0. Ein `upgrade`-Lauf fasst Binaries, Einstellungen und Autostart-Job nicht an. Ein normaler Lauf entfernt Scriptlets samt `.sdr`, die Binaries und den Job.
- **SSH:** Standard ist `ssh=off`. Tailscale-SSH öffnet eine root-Shell, darum ist es nur per Einstellung zu haben. Auf dem PW4 stelle ich `ssh=on` ein, passend zur bestehenden Policy.
- **Telemetrie:** Eine Einstellung `no_logs=on` übergibt `--no-logs-no-support` an tailscaled. Der Standard ist aus, die Doku erklärt die Folgen.

## Autostart (Einstellung, standardmäßig aus)

- **Zwei Scriptlets:** „Tailscale Autostart einschalten“ und „Tailscale Autostart ausschalten“, getrennt, damit niemand versehentlich umschaltet.
- **Einschalten:**
  1. Hinweis: „Schreibt /etc/upstart/kindle-tailscale.conf“.
  2. `trap 'mntroot ro' EXIT` setzen.
  3. `mntroot rw`.
  4. Den Job schreiben, ohne Ausgabe und ohne `sleep` dazwischen.
  5. `mntroot ro`.
  6. Den Job lesend prüfen.
- **Job:** minimal, mit `start on framework_ready` und ohne `respawn`. Das Skript endet sofort, wenn `/mnt/us/kindle-tailscale/NO_AUTOSTART` existiert oder `launch.sh` fehlt. Sonst startet es im Hintergrund `sh launch.sh autostart-run`.
- **autostart-run:** Es startet nur tailscaled, ohne `tailscale up` und ohne auf WLAN zu warten. tailscaled nimmt den gespeicherten Zustand selbst auf. Verbindet er sich beim Neustart-Test nicht, folgt `tailscale up` mit Zeitlimit.
- **Upgrade:** Der Job bleibt erhalten, weil `uninstall.sh upgrade` ihn nicht anfasst.
- **Ausnahme von der Rootfs-Regel:** „Ausschalten“ und ein echtes `uninstall.sh` entfernen den Job. `mntroot` läuft nur, wenn die Datei existiert. Damit schreibt **genau ein Hook** in den Systembereich, nämlich die Deinstallation. Das README und `security.md` dokumentieren diese Ausnahme mit Begründung: Ein verwaister Job im Systembereich wäre schlimmer.
- **Rettungswege (troubleshooting.md):**
  1. Datei `NO_AUTOSTART` per USB anlegen.
  2. `/mnt/us/emergency.sh` des Hotfix, das den Job löscht.
  3. SSH.
- **Risiko:** README und Hinweistext nennen die KindleModding-Regel „Hooks MUST NOT write to rootfs“ und die MobileRead-Warnung zu upstart.

## Korrekturen aus der Prüfung (Fable 5.2, 8.12.)

Diese Punkte sind oben eingearbeitet. Die Belege liegen im Scratchpad unter `research/`.
- `install.sh` mit Exit ungleich 0 bedeutet volle Deinstallation, auch mitten im Upgrade (`KPM/src/install.c:588`). `install.sh` und `uninstall.sh` enden deshalb immer mit 0.
- `kpm upgrade` aktualisiert **alle** Pakete. Für Tests nehme ich `kpm -y install kindle-tailscale`, weil KPM bei gleicher oder höherer Version ein Upgrade ausführt (`install.c:994`).
- KPM fragt nach `[Y/n]`. In Skripten und Doku steht deshalb `-y`.
- `supported_platforms` schließt kein Modell aus. Den Ausschluss übernimmt die Kernelprüfung zur Laufzeit.
- `kpm-helper.py` ist CC0, braucht aber Python ≥ 3.12 und packt Benutzernamen des Build-Rechners ins Tar. Darum packt `build.sh` selbst und prüft das Archiv mit `tar -tvzf` auf Besitzer 0/0.
- Unklar ist, ob das libcurl auf dem Kindle `file://` kann. Ich prüfe das mit `kpm -d add-repo`, bevor ich den lokalen Repo-Weg festlege. Rückfall: `kpm install` aus einem lokalen HTTP-Server im LAN.
- Bisher hieß es, der Launcher beende sein Kind. Das stimmt so nicht. Der Launcher wartet auf das Kind und schickt `kill -9` nur, wenn der Nutzer das Scriptlet verlässt. Darum gibt es Zeitlimits, Sperrdatei und Staging.

## Schritte

Ablauf: 9 Schritte, etwa 7–8 Stunden.

1. **Plan ablegen.** Diese Plan-Datei kommt als `docs/plan.md` ins neue Repo und als Kopie in den Kindle-Projektordner.
2. **Repo anlegen.** Ordner `~/Code/kindle-tailscale/` anlegen, `git init` ausführen, die Identität rorar setzen. LICENSE mit beiden MIT-Vermerken.
3. **Paket schreiben.** Den Proxy-Start und den Auth-Ablauf aus `jailbreak/tailscale_kual/tailscale/bin/` (MIT) übernehmen und anpassen. Die SHA-256-Prüfung neu schreiben. Nur POSIX-sh/busybox-ash.
4. **Lokal testen.**
   - `shellcheck -s sh` und `busybox sh -n`.
   - Tests mit Stub-Programmen und umgeleiteten Pfaden (`KT_ROOT`) für:
     - Kernelprüfung und Moduswahl samt TUN-Rückfall,
     - Bereinigung von CRLF und BOM,
     - Key-Verschiebung,
     - fehlgeschlagenen Download (`install.sh` endet trotzdem mit 0),
     - Upgrade (Daten und Job bleiben),
     - Deinstallation (räumt auf, endet mit 0),
     - Log-Größengrenze.
5. **Bauen.** `tools/build.sh` erzeugt das `.kpkg` mit Besitzer 0/0 und ein neues Repo mit `manifest.v2.json` und relativer URL.
6. **Auf dem PW4 installieren.** Per SSH, der Kindle muss wach sein.
   1. Repo nach `/mnt/us/kmc/local-repo/` kopieren.
   2. `kpm -d add-repo file:///mnt/us/kmc/local-repo/manifest.v2.json` aufrufen. Scheitert `file://`, folgt ein HTTP-Rückfall.
   3. `kpm update`, dann `kpm -y install kindle-tailscale`.
   4. Die Altlösung entfernen: `/mnt/us/extensions/tailscale/`, die 4 alten Scriptlets und ihre `.sdr`. `/var/local/tailscale/` bleibt.
7. **Ende-zu-Ende-Test auf dem PW4** (siehe Prüfung).
8. **Dokumentation schreiben.** Erst die deutschen Dokumente, dann die englischen. Danach `tests/check-docs.sh` laufen lassen und den Quickstart auf dem PW4 nachspielen.
9. **GitHub.**
   1. `gh repo create rorar/kindle-tailscale --private`.
   2. Vor dem Push alle Dateien und das entpackte `.kpkg` mit dem grep aus CLAUDE.md prüfen. Keine Mail, kein `/home/`, keine echten IPs, keine Tailnet-Namen, keine Seriennummer. Tests und Doku nutzen nur erfundene Werte.
   3. Pushen und ein Release mit dem `.kpkg` anlegen.

## Prüfung

- **Lokal:** shellcheck ohne Befund, alle Tests grün, `tar -tvzf` zeigt nur Besitzer 0/0.
- **PW4:**
  - `kpm -y install` meldet Erfolg. Die `kts-`-Scriptlets erscheinen in der Bibliothek.
  - Start: Status zeigt `Running` und `tag:kindle`, ohne neue Anmeldung.
  - `curl -x http://127.0.0.1:1055` auf Komga liefert 401.
  - Stop beendet tailscaled, und Port 1055 ist zu.
  - Erneutes `kpm -y install` mit hochgezählter Version: Binaries, Zustand und Einstellungen bleiben, keine neue Anmeldung.
  - USB-Test: Tailscale läuft, USB anstecken und wieder abziehen, Status prüfen.
  - Autostart ein → Neustart → Tailscale läuft. `NO_AUTOSTART` → Neustart → läuft nicht. Autostart aus → der Job ist weg.
  - Upgrade bei eingeschaltetem Autostart → der Job bleibt.
  - `kpm uninstall kindle-tailscale` → Scriptlets, Job und Binaries sind weg. `/var/local/tailscale/` bleibt, und ein Hinweis zeigt, wie man es löscht.
- **Ungetestet:** alle Modelle außer PW4. `compatibility.md` sagt das offen.

## Danach: offene Schritte des Kindle-Hauptplans

- KOReader per KPM installieren.
- Komga-Benutzer für den Kindle mit `KOREADER_SYNC` und API-Schlüssel anlegen.
- KOReader-Kataloge anlegen (LAN und Tailscale) und den Proxy `http://127.0.0.1:1055` setzen.
- LazyLibrarian-OPDS mit Passwort schützen.
