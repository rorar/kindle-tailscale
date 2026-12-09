# Sicherheit

**Für wen:** Du willst wissen, welche Daten wo liegen und was das Paket mit root-Rechten tut.
**Was du danach kannst:** Du schätzt die Risiken ein und kennst die Grenzen des Pakets.

## Wo welche Daten liegen

Der USB-Speicher (`/mnt/us`) ist für jeden lesbar, der den Kindle an einen Computer steckt. Darum liegen dort keine Schlüssel.

| Datei | Ort | Lesbar über USB | Inhalt |
| --- | --- | --- | --- |
| Paket-Skripte | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | ja | Shell-Skripte und die App-Seite, keine Geheimnisse |
| Tailscale-Programme | `/mnt/us/kindle-tailscale/bin/` | ja | offizielle Programme von Tailscale |
| `settings.txt` | `/mnt/us/kindle-tailscale/` | ja | Einstellungen, keine Geheimnisse |
| `auth.key` (nur kurz) | `/mnt/us/kindle-tailscale/` | ja | Der Key liegt dort nur bis zum nächsten Verbinden. |
| `login-url.txt` (nur kurz) | `/mnt/us/kindle-tailscale/` | ja | Einmaliger Anmelde-Link. Gelöscht nach der Anmeldung und beim Trennen. |
| Geräteschlüssel (`tailscaled.state`) | `/var/local/tailscale/` (Rechte 700, root) | nein | Identität des Kindle im Tailnet |
| App-Seite | `/var/local/mesquite/kindle-tailscale/` | nein | Kopie von HTML, JavaScript und CSS der App, keine Geheimnisse |
| `session.js` (nur solange die App offen ist) | `/var/local/mesquite/kindle-tailscale/` (Rechte 644) | nein | Port und Token des App-Servers |
| App-Registrierung | `/var/local/appreg.db` | nein | Ein Eintrag für `io.github.rorar.kindletailscale` mit dem Startbefehl der App-Seite |
| Logs und Meldungen der App-Aktionen | `/tmp/kindle-tailscale/` | nein | verschwinden beim Neustart |
| Autostart-Job (nur wenn eingeschaltet) | `/etc/upstart/kindle-tailscale.conf` | nein | 15 Zeilen Startskript |

Der USB-Speicher nutzt FAT. FAT überschreibt gelöschte Dateien nicht sofort. Ein gelöschter Auth-Key lässt sich deshalb eine Zeit lang wiederherstellen. Nutze nur Einmal-Keys. Der Weg mit QR-Code legt gar keinen Key ab.

Den QR-Code erzeugt die App selbst auf dem Kindle, mit `qrcode.js` von Kazuhiko Arase (MIT-Lizenz). Der Anmelde-Link geht an keinen fremden Dienst.

## Was das Paket als root tut

Scriptlets laufen auf einem Kindle mit Jailbreak als root. Das Paket nutzt diese Rechte für:

- Start und Stopp von tailscaled
- Lesen und Schreiben in `/var/local/tailscale` und `/tmp/kindle-tailscale`
- im Modus `tun`: `modprobe tun`, falls nötig `mknod /dev/net/tun`, und 2 Firewall-Regeln für `tailscale0`, nur im Arbeitsspeicher
- beim Öffnen der App: die App-Seite nach `/var/local/mesquite/kindle-tailscale/` kopieren, sie in `/var/local/appreg.db` eintragen und den App-Server starten
- beim Autostart: Schreiben und Löschen von `/etc/upstart/kindle-tailscale.conf`

## Der Systembereich

KindleModding legt fest, dass Paket-Hooks nicht in den Systembereich (rootfs) schreiben. Das Paket hält sich daran, mit genau einer Ausnahme:

- Autostart **An** in der App und **Tailscale Autostart on** schreiben den Job. Das passiert nur, wenn du es antippst.
- Autostart **Aus** in der App und **Tailscale Autostart off** löschen ihn.
- Die App ändert den Systembereich nicht. App-Seite und Registrierung liegen in `/var/local`.
- **Ausnahme:** Die Deinstallation (`uninstall.sh`) löscht den Job, falls er existiert. Ein verwaister Job im Systembereich wäre schlimmer als dieser Eingriff. Ohne Job berührt die Deinstallation den Systembereich nicht. Ein Upgrade lässt ihn unverändert.

## Der App-Server

Die App ist eine Web-Seite. Eine Web-Seite kann keine Programme starten. Darum startet das Paket beim Öffnen der App einen kleinen HTTP-Server: busybox `tcpsvd` mit dem Skript `app/server.sh`. Der Server läuft mit den Rechten des Scriptlets, also als root.

**Was er annimmt:**

- Er lauscht nur auf `127.0.0.1`. Andere Geräte im WLAN oder im Tailnet erreichen ihn nicht.
- Der Port ist zufällig zwischen 40000 und 49999. Er ist bei jedem Öffnen der App neu.
- Jede Anfrage braucht den Token der Sitzung. Der Token hat 32 Hex-Zeichen aus `/dev/urandom` und ist bei jedem Öffnen der App neu. Das Paket schreibt Port und Token in `session.js`. Nur die App-Seite lädt diese Datei.
- Er nimmt nur `GET` an. Andere Methoden bekommen 405.
- Die Kopfzeile `Host` muss genau `127.0.0.1:<port>` lauten. Sonst antwortet er mit 403. Das wehrt DNS-Rebinding ab.
- Anfragen mit einer Kopfzeile `Origin` lehnt er mit 403 ab. Web-Seiten im Browser des Kindle senden diese Kopfzeile bei Skript-Anfragen an fremde Adressen.
- Seine Antworten haben keine CORS-Kopfzeile. Eine Web-Seite aus dem Internet kann eine Antwort deshalb nicht lesen.

**Was er tut:** Er kennt nur eine feste Liste von Aktionen. Jede andere Anfrage bekommt 404.

| Aktion | Wirkung |
| --- | --- |
| `status` | Liefert den Zustand als JSON. |
| `start`, `stop`, `taildrop`, `update`, `autostart-on`, `autostart-off` | Startet dieselbe Aktion wie das passende Scriptlet, als Hintergrund-Job. Es läuft immer nur ein Job. Ein zweiter bekommt 409. |
| `quick` mit v=on oder v=off | Setzt `quick_actions` und blendet die Quick Actions ein oder aus. |
| `set` mit k=lang oder k=ssh | Setzt `lang` oder `ssh`. Jeder andere Name bekommt 400. |

Die Werte durchlaufen dieselbe Prüfung wie die Werte aus `settings.txt`. Kein Wert aus einer Anfrage wird als Befehl ausgeführt. Der Server ist also kein allgemeiner Befehlskanal.

**Wie lange er läuft:** Ein Wächter prüft alle 2 Sekunden, ob die App noch vorne ist. Verlässt du die App, stoppt er den Server und löscht `session.js`. Spätestens nach 30 Minuten passiert das auch bei offener App. Danach meldet die App „Keine Verbindung zur App.“

**Auf dem Gerät geprüft:** Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 bekam eine Anfrage ohne Token 403, eine Anfrage mit `Origin` ebenfalls 403. Nach dem Verlassen der App lief der Server nicht mehr.

**Vergleich:** Andere Kindle-Apps für Tailscale nutzen einen Dienst, der dauerhaft läuft und Befehle von jedem Programm auf dem Kindle als root annimmt. Der App-Server dieses Pakets läuft nur, solange du die App offen hast, und kennt nur die Aktionen oben.

## Prüfung der Downloads

Das Paket lädt die Tailscale-Programme von `https://pkgs.tailscale.com/stable/`.

- **Gepinnte Version:** Das Paket prüft gegen die SHA-256, die in `tailscale.version` im Paket steht.
- **Neuere Version (Update):** Das Paket prüft gegen die `.sha256`-Datei, die Tailscale neben dem Archiv veröffentlicht. Diese Prüfung schützt vor beschädigten Downloads. Gegen einen Angreifer, der pkgs.tailscale.com kontrolliert, schützt sie nicht.

Erst nach bestandener Prüfung ersetzt das Paket die Programme.

## Einstellungen aus dem USB-Speicher

`settings.txt` ist über USB veränderbar, und die Skripte laufen als root. Darum führt das Paket die Datei nie aus. Es liest nur `name=wert`-Zeilen und prüft jeden Wert gegen eine Liste erlaubter Zeichen. Ungültige Werte werden durch den Standard ersetzt. Die App schreibt nur geprüfte Werte in die Datei.

## Tailscale-SSH

`ssh=on` erlaubt Geräten im Tailnet eine root-Shell auf dem Kindle, wenn deine Tailnet-Regeln es zulassen. Darum ist der Standard `off`. Nutze bei `on` Regeln mit `"action": "check"`, siehe [tailnet-admins.md](tailnet-admins.md).

## Logs an Tailscale

tailscaled schickt standardmäßig Diagnose-Logs an Tailscale. Mit `no_logs=on` schaltest du das ab. Dann kann der Tailscale-Support bei Problemen nicht helfen.

## Bekannte Grenzen

- Wer den Kindle in der Hand hat und den Jailbreak nutzt, kommt an `/var/local/tailscale`. Schütze den Kindle wie jedes andere Gerät in deinem Tailnet. Entferne ein verlorenes Gerät sofort in der Tailscale-Verwaltung.
- Solange die App offen ist, kann jedes Programm auf dem Kindle `session.js` lesen, das als root oder als anderer lokaler Benutzer läuft, etwa als Benutzer `framework`. Die Datei hat die Rechte 644. Mit dem Token kann ein solches Programm die Aktionen des App-Servers auslösen, zum Beispiel den Autostart oder Tailscale-SSH einschalten. Andere Befehle kann es darüber nicht ausführen. Installiere darum nur Programme, denen du vertraust.
- Im Modus `userspace` gehen nur Programme mit Proxy-Einstellung über Tailscale. Andere Programme nutzen das normale WLAN.

## Sicherheitsprobleme melden

Melde Sicherheitsprobleme nicht in einem öffentlichen Issue. Nutze die private Meldung über „Security → Report a vulnerability“ im Repository.
