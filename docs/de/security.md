# Sicherheit

**Für wen:** Du willst wissen, welche Daten wo liegen und was das Paket mit root-Rechten tut.
**Was du danach kannst:** Du schätzt die Risiken ein und kennst die Grenzen des Pakets.

## Wo welche Daten liegen

Der USB-Speicher (`/mnt/us`) ist für jeden lesbar, der den Kindle an einen Computer steckt. Darum liegen dort keine Schlüssel.

| Datei | Ort | Lesbar über USB | Inhalt |
| --- | --- | --- | --- |
| Paket-Skripte | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | ja | Shell-Skripte, Sprachdateien, die App-Seite und die Kernel-Module in `kmod/`, keine Geheimnisse |
| Tailscale-Programme | `/mnt/us/kindle-tailscale/bin/` | ja | offizielle Programme von Tailscale |
| Gespeicherte Versionen | `/mnt/us/kindle-tailscale/versions/` | ja | bis zu 2 ältere Versionen der offiziellen Programme |
| `settings.txt` | `/mnt/us/kindle-tailscale/` | ja | Einstellungen, keine Geheimnisse |
| `auth.key` (nur kurz) | `/mnt/us/kindle-tailscale/` | ja | Der Key liegt dort nur bis zum nächsten Verbinden. |
| `login-url.txt` (nur kurz) | `/mnt/us/kindle-tailscale/` | ja | Einmaliger Anmelde-Link. Gelöscht nach der Anmeldung und beim Trennen. |
| Kurzlink (nur solange er läuft) | `/tmp/kindle-tailscale/shortlink/` (Code mit Rechten 600) | nein | Code, WLAN-Adresse, Port, der Anmelde-Link, zu dem er führt. Weg beim Neustart. |
| `login-confirm` (nur nach einer Anmeldung mit dem Kurzlink) | `/var/local/tailscale/` | nein | Dass eine Anmeldung auf deine Bestätigung wartet, mit Konto und Tailnet. Gelöscht bei **Ja, verbinden** und beim Abmelden. |
| KOReader-Sicherungen | `/mnt/us/kindle-tailscale/koreader-backup/` | ja | Bis zu 5 Kopien der KOReader-Einstellungen mit Zeitstempel, und `proxy.prev` mit den 2 alten Proxy-Werten. Die Kopien enthalten alle KOReader-Einstellungen, auch Benutzernamen und Passwörter von OPDS-Katalogen. |
| Geräteschlüssel (`tailscaled.state`) | `/var/local/tailscale/` (Rechte 700, root) | nein | Identität des Kindle im Tailnet |
| Update-Log und Zeit der letzten Prüfung | `/var/local/tailscale/update.log`, `update.checked` | nein | Versionsnummern und Zeiten, keine Geheimnisse |
| App-Seite | `/var/local/mesquite/kindle-tailscale/` | nein | Kopie von HTML, JavaScript, CSS und Texten der App, keine Geheimnisse |
| `session.js` (nur solange die App offen ist) | `/var/local/mesquite/kindle-tailscale/` (Rechte 644) | nein | Port und Token des App-Servers |
| App-Registrierung | `/var/local/appreg.db` | nein | Ein Eintrag für `io.github.rorar.kindletailscale` mit dem Startbefehl der App-Seite |
| Logs, Meldungen der App-Aktionen, Liste der Versionen, Kopie der DNS-Datei des WLANs (`resolv.wifi`) | `/tmp/kindle-tailscale/` | nein | verschwinden beim Neustart |
| Geräte-Bericht (nur, wenn du ihn erstellst) | `/mnt/us/kindle-tailscale/device-report.tar.gz` | ja | Kernel-Version, Kernel-Konfiguration, Firmware-Version, TUN-Zustand, bis zu 5 Kernel-Module des Kindle. Keine Seriennummer. Siehe [compatibility.md](compatibility.md). |
| Autostart-Job (nur wenn eingeschaltet) | `/etc/upstart/kindle-tailscale.conf` | nein | 15 Zeilen Startskript |

Der USB-Speicher nutzt FAT. FAT überschreibt gelöschte Dateien nicht sofort. Ein gelöschter Auth-Key lässt sich deshalb eine Zeit lang wiederherstellen. Nutze nur Einmal-Keys. Der Weg mit QR-Code legt gar keinen Key ab.

**KOReader-Sicherungen:** KOReader legt seine Einstellungen in `/mnt/us/koreader/settings.reader.lua` ab, also ebenfalls im USB-Speicher. Die Sicherungen haben denselben Inhalt und denselben Schutz wie diese Originaldatei. Jeder mit USB-Zugang kann beide lesen. Lösche alte Sicherungen, wenn du sie nicht brauchst. Die Deinstallation löscht sie nicht.

Den QR-Code erzeugt die App selbst auf dem Kindle, mit `qrcode.js` von Kazuhiko Arase (MIT-Lizenz). Der Anmelde-Link geht an keinen fremden Dienst.

## Kurzlink

Der Kurzlink (siehe „Anmelden ohne Kamera“ in [user-guide.md](user-guide.md)) ist der einzige Teil des Pakets, der im WLAN lauscht. Es gibt ihn erst, wenn du auf **Link erstellen** tippst.

- **Wo:** busybox `tcpsvd` auf der WLAN-Adresse des Kindle (nicht `0.0.0.0`), Port 8765 (oder der nächste freie bis 8768), und eine Firewall-Regel `INPUT -i wlan0 -p tcp -s <Subnetz> -d <Adresse> --dport <Port> -j ACCEPT`. Jede Anfrage prüft zusätzlich, ob der Aufrufer im Subnetz ist. Ein Kindle ohne Netfilter (Kindle 8) hat gar keine Firewall; dort begrenzt nur diese Prüfung die Aufrufer.
- **Was er antwortet:** Der Link ist die feste Adresse `http://<WLAN-Adresse>:8765/tslogin`, ohne zufälligen Code. `GET /tslogin` (in beliebiger Schreibweise) antwortet einmal mit `302 Found` zum Anmelde-Link, und nur, wenn dieser Link noch der aktuelle Anmelde-Link ist und auf `login.tailscale.com` oder auf den `--login-server` aus `extra_up_args` zeigt. Jeder andere Pfad bekommt `404 Not Found` und ändert nichts; falsche Pfade werden nicht gezählt. Der Pfad wird nur mit `tslogin` verglichen; er erreicht nie einen Shell-Befehl.
- **Wer ihn nutzen kann:** jeder im selben WLAN-Subnetz, der `/tslogin` öffnet, solange der Link gilt. Die Adresse ist kein Geheimnis. Stattdessen schützen zwei Dinge die Anmeldung: Wer sich anmeldet, meldet sich bei einem Tailscale-Konto an, und der Kindle zeigt dieses Konto und verbindet sich erst nach **Ja, verbinden**. Wer `/tslogin` zuerst öffnet, kann den Kindle also nur bei seinem eigenen Konto anmelden. Der Kindle hält die Verbindung dann fest (siehe unten) und zeigt dieses Konto, und du tippst auf **Nein, abmelden**. Dein Link ist dann verbraucht: Erstelle mit **Neuer Kurzlink** einen neuen.
- **Ende:** erste Nutzung, 5 Minuten, Anmeldung fertig, WLAN gewechselt, App geschlossen, **Link beenden**, **Trennen** (**Ausblenden** beendet ihn nicht), Abmelden. Einen abgeschossenen Steuerprozess räumt der nächste Status der App, die nächste Anfrage an den Link oder **Trennen** auf. Die Regel steht nur im Arbeitsspeicher, der Zustand in `/tmp`: Ein Neustart lässt nichts übrig.
- **Was er nicht schützen kann:** Link und Antwort sind einfaches `http`. Wer den Verkehr im WLAN mitlesen kann (ein offenes WLAN, oder ein WPA2-Netz, dessen Passwort er kennt), sieht den Anmelde-Link und kann sich zuerst damit anmelden. Dann wäre der Kindle bei seinem Konto angemeldet. Deshalb wird eine Anmeldung über den Kurzlink festgehalten: Sobald der Link benutzt wird, bekommt tailscaled `--shields-up` (keine eingehenden Verbindungen); ist die Anmeldung fertig, merkt sich die App Konto und Tailnet und trennt innerhalb von etwa 2 Sekunden (`tailscale down`, die Anmeldung bleibt); das DNS des Tailnets wird nicht benutzt; **Verbinden**, der Autostart und die Quick Action verbinden nicht. Erst **Ja, verbinden**, nachdem du das Konto gesehen hast, verbindet; **Nein, abmelden** meldet ab. Wer den Verkehr verändern kann (etwa per ARP-Spoofing), kann deinen Browser auch zum Anmelde-Link eines anderen Geräts schicken; du würdest dann dieses Gerät in dein Tailnet aufnehmen. Der Kindle verbindet sich dann nicht: Zeigt er nach deiner Anmeldung weiter „Der Link wurde geöffnet“, entferne das neue Gerät in der Admin-Konsole von Tailscale. Nutze den Kurzlink nur in einem WLAN, dem du vertraust. QR-Code und abgetippte Adresse (`https`) haben diese Grenzen nicht.

## Was das Paket als root tut

Scriptlets laufen auf einem Kindle mit Jailbreak als root. Das Paket nutzt diese Rechte für:

- Start und Stopp von tailscaled
- Lesen und Schreiben in `/var/local/tailscale` und `/tmp/kindle-tailscale`
- für den TUN-Modus (`mode=auto` oder `mode=tun`): `modprobe tun`, sonst `insmod` des mitgelieferten Moduls, falls nötig `mknod /dev/net/tun`, und 2 Firewall-Regeln für `tailscale0`, alles nur im Arbeitsspeicher. Siehe „Das Kernel-Modul“ unten.
- im TUN-Modus mit `tun_dns=on`: `/var/run/resolv.conf` (tmpfs) ändern und bei **Trennen** zurückspielen. Siehe „DNS im TUN-Modus“ unten.
- für den Geräte-Bericht: Kernel-Daten lesen und bis zu 5 Kernel-Module in den USB-Speicher kopieren
- beim Öffnen der App: die App-Seite nach `/var/local/mesquite/kindle-tailscale/` kopieren, die Texte dort nach `i18n.js` schreiben, die App-Seite in `/var/local/appreg.db` eintragen und den App-Server starten
- bei einem Update oder Versionswechsel: die Tailscale-Programme laden, prüfen und ersetzen, und die alten nach `versions/` verschieben
- beim automatischen Update: dasselbe, im Hintergrund nach einem Verbinden, ohne Antippen
- beim KOReader-Proxy: `luajit` aus dem KOReader-Ordner mit dem Skript `app/koreader-proxy.lua` ausführen und `settings.reader.lua` schreiben
- beim Test im Einrichtungs-Assistenten: eine HTTP-Anfrage mit `curl` über den lokalen Proxy
- beim Autostart: Schreiben und Löschen von `/etc/upstart/kindle-tailscale.conf`

## Der Systembereich

KindleModding legt fest, dass Paket-Hooks nicht in den Systembereich (rootfs) schreiben. Das Paket hält sich daran, mit genau einer Ausnahme:

- Autostart **An** in der App, **Autostart einschalten** im Einrichtungs-Assistenten und **Tailscale Autostart on** schreiben den Job. Das passiert nur, wenn du es antippst.
- Autostart **Aus** in der App und **Tailscale Autostart off** löschen ihn.
- Die App ändert den Systembereich nicht. App-Seite und Registrierung liegen in `/var/local`.
- **Ausnahme:** Die Deinstallation (`uninstall.sh`) löscht den Job, falls er existiert. Ein verwaister Job im Systembereich wäre schlimmer als dieser Eingriff. Ohne Job berührt die Deinstallation den Systembereich nicht. Ein Upgrade lässt ihn unverändert.

## Der App-Server

Die App ist eine Web-Seite. Eine Web-Seite kann keine Programme starten. Darum startet das Paket beim Öffnen der App einen kleinen HTTP-Server: busybox `tcpsvd` mit dem Skript `appkit/server.sh` des App-Bausatzes, das jede Anfrage an `app/api.sh` weitergibt. Der Server läuft mit den Rechten des Scriptlets, also als root.

**Was er annimmt:**

- Er lauscht nur auf `127.0.0.1`. Andere Geräte im WLAN oder im Tailnet erreichen ihn nicht.
- Der Port ist zufällig zwischen 40000 und 49999. Er ist bei jedem Öffnen der App neu.
- Jede Anfrage braucht den Token der Sitzung. Der Token hat 32 Hex-Zeichen aus `/dev/urandom` und ist bei jedem Öffnen der App neu. Das Paket schreibt Port und Token in `session.js`. Nur die App-Seite lädt diese Datei.
- Er nimmt nur `GET` an. Andere Methoden bekommen 405.
- Die Kopfzeile `Host` muss genau `127.0.0.1:<port>` lauten. Sonst antwortet er mit 403. Das wehrt DNS-Rebinding ab.
- Anfragen mit einer Kopfzeile `Origin` lehnt er mit 403 ab. Web-Seiten im Browser des Kindle senden diese Kopfzeile bei Skript-Anfragen an fremde Adressen.
- Seine Antworten haben keine CORS-Kopfzeile. Eine Web-Seite aus dem Internet kann eine Antwort deshalb nicht lesen.
- Der Server nimmt einen Parameterwert nur, wenn alle seine Zeichen Buchstaben, Ziffern oder eines von `. _ , -` sind; sonst ist der Wert leer, und die Aktion antwortet 400. Pfade und Adressen kommen hex-kodiert; der Server lehnt ungerade Längen, andere Zeichen, mehr als 512 Bytes und Steuerzeichen wie einen Zeilenumbruch ab.

**Was er tut:** Er kennt nur eine feste Liste von 21 Aktionen. Jede andere Anfrage bekommt 404.

| Aktion | Wirkung |
| --- | --- |
| `status` | Liefert den Zustand als JSON. |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off` | Startet dieselbe Aktion wie das passende Scriptlet, als Hintergrund-Job. Es läuft immer nur ein Job. Ein zweiter bekommt 409. |
| `cancel` | Beendet das Warten auf Taildrop-Dateien. Sie wirkt nur, wenn der laufende Job `taildrop` ist. Dann legt sie die Markierung `taildrop.cancel` an und beendet das wartende `tailscale file get` mit der PID aus `taildrop.pid`. Andere Jobs ändern Dateien und müssen fertig werden, darum lässt `cancel` sie in Ruhe. Sie liefert den Zustand als JSON. |
| `report` | Schreibt den Geräte-Bericht (keine Seriennummer, keine Netzwerkdaten) nach `kindle-tailscale/device-report.tar.gz`, als Hintergrund-Job. |
| `kmod-fetch` | Sucht ein TUN-Modul für diesen Kernel-Build in der Modul-Liste des Releases, als Hintergrund-Job. Siehe „Geladene TUN-Module“ unten. |
| `koreader-proxy-on`, `koreader-proxy-off` | Trägt den Proxy in KOReader ein oder spielt die alten Werte zurück, als Hintergrund-Job. |
| `rollback` mit v=Version | Installiert diese Tailscale-Version, als Hintergrund-Job. Die Version darf nur Ziffern und Punkte enthalten. Sonst lautet die Antwort 400. |
| `versions` | Liefert die installierte Version, die gespeicherten Versionen, die neueren Versionen von GitHub und die letzten 5 Zeilen des Update-Logs. |
| `catalogs` | Liefert die Adressen der OPDS-Kataloge in KOReader. Siehe unten. |
| `probe` mit u=Adresse | Ruft eine Adresse über den Proxy auf und liefert den HTTP-Statuscode. Siehe unten. |
| `done` | Setzt `onboarding` auf `done`. |
| `quick` mit v=on, v=off oder einer Liste | Setzt `quick_actions` und blendet die Quick Actions ein oder aus. |
| `set` mit k=lang, k=ssh, k=auto_update, k=hostname, k=expiry_note, k=mode oder k=taildrop_note | Setzt `lang`, `ssh`, `auto_update`, `hostname`, `expiry_note`, `mode` oder `taildrop_note`. Für `mode` sind nur `auto`, `tun` und `userspace` erlaubt. Jeder andere Name oder Wert bekommt 400. |
| `set` mit k=taildrop_dir und v=Ordner (hex) | Setzt den Taildrop-Ordner. Nur ein Pfad unter `/mnt/us/` (`valid_taildrop_text`): keine Steuerzeichen, keines von `\ : * ? " < > |`, kein `//`, kein Teil, der mit `.` oder Leerzeichen beginnt oder endet (also kein `..`), höchstens 512 Bytes; Leerzeichen und Umlaute gehen. Der vorhandene Teil muss, auch über Links, zu einem Ordner in `/mnt/us` führen, und kein fehlender Teil darf ein Link oder eine Datei sein (`taildrop_dir_inside`, bei jeder Nutzung neu geprüft). Keine Datei. Jeder andere Wert bekommt 400. Der Pfad steht bei jeder Nutzung in Anführungszeichen und kommt unverändert in `settings.txt` (`set_setting`, Bausatz 2.1). |
| `dirs` mit p=Ordner (hex) | Liefert die Unterordner eines Ordners unter `/mnt/us` für die Ordnerwahl, auch nach dem Auflösen von Links; keine versteckten Ordner, keine Links, höchstens 200. Ein Pfad außerhalb von `/mnt/us` bekommt 400. Es liest nur Namen, keine Dateiinhalte. |

Die Werte durchlaufen dieselbe Prüfung wie die Werte aus `settings.txt`. Kein Wert aus einer Anfrage wird als Befehl ausgeführt. Der Server ist also kein allgemeiner Befehlskanal.

**Der Gerätename:** `set` mit k=hostname nimmt nur Buchstaben, Ziffern und „-“ an. Der Name darf nicht mit „-“ beginnen oder enden und höchstens 63 Zeichen haben. Jeder andere Wert bekommt 400, und der Server speichert nichts. Die App prüft dieselben Regeln, bevor sie den Namen schickt. Das Paket gibt den Namen nur als Wert von `--hostname` an `tailscale up` weiter.

**Die Aktion `probe`:** Der Einrichtungs-Assistent nutzt sie für den Test eines Bücher-Servers.

- Die App schickt die Adresse hex-kodiert, zum Beispiel `687474703a2f2f` für `http://`. Die Anfrage braucht so kein Escaping. Der Server nimmt in diesem Parameter nur die Ziffern 0 bis 9 und die Buchstaben a bis f (auch A bis F) an.
- Nach dem Dekodieren muss die Adresse mit `http://` oder `https://` beginnen. Sie darf höchstens 300 Zeichen haben. Sie darf nur Buchstaben, Ziffern und die Zeichen `. _ ~ : / ? # @ ! & * + , = % -` enthalten. Leerzeichen, Anführungszeichen, `;`, `$` und Klammern sind nicht erlaubt. Jede andere Adresse bekommt 400.
- Der Server ruft `curl` mit der Adresse als einem einzigen Argument auf, über den lokalen Proxy von Tailscale, mit einer Grenze von 15 Sekunden. Keine Shell liest die Adresse.
- Die Antwort enthält nur den HTTP-Statuscode, nicht den Inhalt der Seite.

**Die Aktion `catalogs`:** Sie liest die OPDS-Kataloge mit `app/koreader-proxy.lua` aus den KOReader-Einstellungen. Sie liefert nur die Adressen. Benutzernamen und Passwörter bleiben in der Datei. Jede Adresse durchläuft dieselbe Prüfung wie eine Adresse für `probe`.

**Wie lange er läuft:** Ein Wächter prüft alle 2 Sekunden, ob die App noch vorne ist. Verlässt du die App, stoppt er den Server und löscht `session.js`. Solange die App offen ist, läuft der Server weiter (Bausatz 3.2; vorher stoppte er nach 30 Minuten auch bei offener App). Endet er bei offener App, startet ihn der Wächter auf demselben Port mit demselben Token neu (höchstens 5-mal). Nur wenn appmgrd gar nicht antwortet, welche App vorne ist, endet die Sitzung nach 30 Minuten.

**Auf dem Gerät geprüft:** Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 bekam eine Anfrage ohne Token 403, eine Anfrage mit `Origin` ebenfalls 403. Nach dem Verlassen der App lief der Server nicht mehr.

**Vergleich:** Andere Kindle-Apps für Tailscale nutzen einen Dienst, der dauerhaft läuft und Befehle von jedem Programm auf dem Kindle als root annimmt. Der App-Server dieses Pakets läuft nur, solange du die App offen hast, und kennt nur die Aktionen oben.

## Prüfung der Downloads

Das Paket lädt die Tailscale-Programme von `https://pkgs.tailscale.com/stable/`.

- **Gepinnte Version:** Das Paket prüft gegen die SHA-256, die in `tailscale.version` im Paket steht.
- **Neuere Version (Update):** Das Paket prüft gegen die `.sha256`-Datei, die Tailscale neben dem Archiv veröffentlicht.
- **Ältere Version (Download im Versionen-Dialog):** Das Paket prüft ebenso gegen die `.sha256`-Datei, die Tailscale neben dem Archiv veröffentlicht.
- **Gespeicherte Version:** Sie kommt ohne Download und ohne neue Prüfung der Prüfsumme zurück. Es sind die Programme, die der Kindle vorher benutzt hat.

Die Prüfung gegen die `.sha256`-Datei schützt vor beschädigten Downloads. Gegen einen Angreifer, der pkgs.tailscale.com kontrolliert, schützt sie nicht.

Erst nach bestandener Prüfung ersetzt das Paket die Programme. Danach prüft es, ob die neuen Programme laufen. Laufen sie nicht, spielt es die Version davor zurück.

**Liste der Versionen:** Der Versionen-Dialog holt die Liste der neueren Versionen von `https://api.github.com/repos/tailscale/tailscale/releases`. Das Paket nimmt aus dieser Antwort nur die Versionsnummern. Es nutzt eine Version nur, wenn sie nur Ziffern und Punkte enthält. Der Download selbst kommt immer von pkgs.tailscale.com.

## Automatisches Update

Mit `auto_update=weekly` (Standard) installiert das Paket neue Tailscale-Versionen ohne Antippen:

- Es läuft als root, im Hintergrund, nach einem Verbinden mit **Verbinden** oder **Tailscale Start**.
- Es fragt pkgs.tailscale.com höchstens einmal in 7 Tagen.
- Es nutzt dieselbe Prüfung der Prüfsumme und dieselbe Prüfung der neuen Programme wie ein Update von Hand. Scheitert die neue Version, spielt das Paket die Version davor zurück.
- Jeder Wechsel steht in `/var/local/tailscale/update.log`.

Willst du über jede neue Version selbst entscheiden, setze `auto_update=off`. Dann lädt das Paket nichts ohne Antippen.

## Das Kernel-Modul

Das Paket bringt in `kmod/` ein `tun.ko` für bekannte Kernel-Builds des Kindle mit. Das erste ist für den Kindle Paperwhite 4 mit Firmware 5.18.1 (Linux 4.1.15-lab126). Sein Kernel hat kein TUN, nimmt aber Module an.

**Quelle:** Das Modul stammt aus Amazons GPL-Quellen `Kindle_src_5.18.1_4417610025.tar.gz`, gelistet unter https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720. Der Bau nutzt die Kernel-Konfiguration des Geräts (`/proc/config.gz`). Die einzige Änderung ist `CONFIG_TUN=m`. `SOURCE.txt` neben dem Modul nennt die MD5 des Quellarchivs, den Compiler und die Prüfungen. `tools/kmod/` im Repository baut das Modul in einem Container nach, siehe [development.md](development.md).

**Prüfungen vor der Veröffentlichung:**

- Die Versionskennung des Moduls (vermagic) ist gleich der der Module auf dem Gerät.
- 1116 von 1116 Symbol-Versionen (CRCs), die der Bau mit den Modulen auf dem Gerät teilt, sind gleich.
- `module_layout` ist gleich.
- `insmod` funktionierte auf einem Kindle Paperwhite 4 mit Firmware 5.18.1, und tailscaled meldete TUN.

**Prüfungen auf dem Kindle vor jedem Laden:**

- `/proc/version` des Kindle muss genau dem Text in der Datei `proc_version` neben dem Modul entsprechen. Dieser Text enthält die Kernel-Version und die Build-Zeit. Eine andere Firmware hat einen anderen Text, also lädt das Paket das Modul dort nicht.
- Die SHA-256 von `tun.ko` muss der Datei `sha256` daneben entsprechen.
- Der Kernel prüft selbst die Symbol-Versionen des Moduls (`CONFIG_MODVERSIONS=y`) und lehnt ein unpassendes Modul ab.

**Nur im Arbeitsspeicher:** Das Paket lädt das Modul mit `insmod` in den Arbeitsspeicher. Es schreibt nichts in den Systembereich. Ein Neustart entfernt das Modul. Das nächste Verbinden lädt es wieder.

**Risiko:** Ein Modul, das nicht zum Kernel passt, kann den Kindle einfrieren. Die Prüfungen oben machen das unwahrscheinlich, schließen es aber nicht aus. Ein Neustart des Kindle beendet das Problem, weil das Modul nur im Arbeitsspeicher liegt. Setze danach `mode=userspace` und schicke einen Geräte-Bericht, siehe [troubleshooting.md](troubleshooting.md).

**Grenze der Prüfsumme:** Die SHA-256 schützt vor einer beschädigten Datei. Gegen jemanden mit USB-Zugang schützt sie nicht: Modul und Prüfsumme liegen im Paket-Ordner im USB-Speicher, wie die Skripte des Pakets, die ebenfalls als root laufen.

### Geladene TUN-Module

Auf einem Kindle ohne passendes Modul kann **Modul suchen** in der App eines laden (`launch.sh kmod-fetch`). Nur nach diesem Tippen, nie von selbst.

- Die Liste `kmod-index.json` kommt aus dem GitHub-Release der installierten Version, über HTTPS (oder aus der Einstellung `kmod_url`: nur `https://` oder `file:///`, ohne Leerzeichen und Shell-Zeichen). Die App nimmt nur den Eintrag, dessen `proc_version_sha256` der SHA-256 der genauen Bytes von `/proc/version` gleicht.
- Jeder Wert des Eintrags wird vor dem Gebrauch geprüft: der Dateiname nur `tun-<A-Z a-z 0-9 . _ + ->.ko` (kein Pfad), die SHA-256 64 Hex-Zeichen, die Größe eine Zahl bis 4 MB, eine optionale URL wie `kmod_url`. Ein anderes Format der Liste beendet die Suche.
- Das Modul muss genau diese Größe und SHA-256 haben. Sonst wird die Datei gelöscht, nichts gespeichert, nichts geladen.
- Es wird in `/var/local/kindle-tailscale/kmod/<name>/` gespeichert (nicht über USB lesbar), mit einer Kopie von `/proc/version` und seiner SHA-256. Danach behandelt der normale Lader es wie ein Modul des Pakets, mit denselben Prüfungen vor jedem Laden.
- **Vertrauen:** Die SHA-256 in der Liste schützt gegen einen kaputten oder veränderten Download, nicht gegen eine veränderte Liste: Wer das Release ändern kann, kann beides ändern. Die Liste kommt vom selben Ort wie das Paket selbst. Ein Modul kommt erst nach einem `insmod`-Test auf einem Gerät mit diesem Kernel-Build in die Liste, siehe [development.md](development.md).

## DNS im TUN-Modus

tailscaled kann die DNS-Server auf dem Kindle nicht setzen. Es versucht, eine Sicherung nach `/etc/resolv.pre-tailscale-backup.conf` zu schreiben, aber `/etc` ist schreibgeschützt. Darum startet das Paket tailscaled im TUN-Modus mit `--accept-dns=false` und setzt das DNS selbst, wenn `tun_dns=on`:

- `/etc/resolv.conf` ist ein Link auf `/var/run/resolv.conf`. Diese Datei liegt auf tmpfs, also nur im Arbeitsspeicher. Das Paket ändert nur diese Datei.
- Vor der ersten Änderung kopiert das Paket die Datei des WLANs nach `/tmp/kindle-tailscale/resolv.wifi`.
- Die neue Datei hat zuerst `nameserver 100.100.100.100`, dann die DNS-Server des WLANs, dann die Suchdomain des Tailnets.
- Ein Hintergrundprozess prüft die Datei alle 30 Sekunden. Nach einem neuen WLAN-Verbinden sichert er die neue Datei des WLANs und schreibt den Resolver von Tailscale wieder hinein.
- **Trennen** beendet diesen Prozess und spielt die Datei des WLANs zurück. Jedes Verbinden tut dasselbe, bevor es tailscaled startet.
- Auch ein Neustart des Kindle entfernt die Änderung, weil die Datei im Arbeitsspeicher liegt.

Mit `tun_dns=off` ändert das Paket die Datei nicht.

## Einstellungen aus dem USB-Speicher

`settings.txt` ist über USB veränderbar, und die Skripte laufen als root. Darum führt das Paket die Datei nie aus. Es liest nur `name=wert`-Zeilen und prüft jeden Wert gegen eine Liste erlaubter Zeichen. Ungültige Werte werden durch den Standard ersetzt. Die App schreibt nur geprüfte Werte in die Datei.

Auch die Sprachdateien in `package/i18n/` werden nur gelesen, nie ausgeführt. Das Paket liest sie mit `sed` und `awk`, und die App bekommt sie als JavaScript-Zeichenketten in `i18n.js`.

## Tailscale-SSH

`ssh=on` erlaubt Geräten im Tailnet eine root-Shell auf dem Kindle, wenn deine Tailnet-Regeln es zulassen. Darum ist der Standard `off`. Nutze bei `on` Regeln mit `"action": "check"`, siehe [tailnet-admins.md](tailnet-admins.md).

## Logs an Tailscale

tailscaled schickt standardmäßig Diagnose-Logs an Tailscale. Mit `no_logs=on` schaltest du das ab. Dann kann der Tailscale-Support bei Problemen nicht helfen.

## Bekannte Grenzen

- Wer den Kindle in der Hand hat und den Jailbreak nutzt, kommt an `/var/local/tailscale`. Schütze den Kindle wie jedes andere Gerät in deinem Tailnet. Entferne ein verlorenes Gerät sofort in der Tailscale-Verwaltung.
- Solange die App offen ist, kann jedes Programm auf dem Kindle `session.js` lesen, das als root oder als anderer lokaler Benutzer läuft, etwa als Benutzer `framework`. Die Datei hat die Rechte 644. Mit dem Token kann ein solches Programm die Aktionen des App-Servers auslösen, zum Beispiel den Autostart oder Tailscale-SSH einschalten oder den Gerätenamen ändern. Mit `probe` kann es den Kindle Adressen im Tailnet aufrufen lassen und den Statuscode erfahren. Mit `catalogs` kann es die Adressen deiner OPDS-Kataloge lesen. Andere Befehle kann es darüber nicht ausführen. Installiere darum nur Programme, denen du vertraust.
- Der KOReader-Proxy führt das Programm `luajit` aus dem KOReader-Ordner als root aus. Dieser Ordner liegt im USB-Speicher. Wer USB-Zugang hat, kann dieses Programm ersetzen. KOReader selbst läuft ebenfalls aus diesem Ordner.
- Im Modus `userspace` gehen nur Programme mit Proxy-Einstellung über Tailscale. Andere Programme nutzen das normale WLAN.
- Im TUN-Modus erreicht jedes Programm auf dem Kindle das Tailnet. Deine Tailnet-Regeln legen fest, was der Kindle erreicht, siehe [tailnet-admins.md](tailnet-admins.md).

## Sicherheitsprobleme melden

Melde Sicherheitsprobleme nicht in einem öffentlichen Issue. Nutze die private Meldung über „Security → Report a vulnerability“ im Repository.
