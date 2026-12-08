# Sicherheit

**Für wen:** Du willst wissen, welche Daten wo liegen und was das Paket mit root-Rechten tut.
**Was du danach kannst:** Du schätzt die Risiken ein und kennst die Grenzen des Pakets.

## Wo welche Daten liegen

Der USB-Speicher (`/mnt/us`) ist für jeden lesbar, der den Kindle an einen Computer steckt. Darum liegen dort keine Schlüssel.

| Datei | Ort | Lesbar über USB | Inhalt |
| --- | --- | --- | --- |
| Paket-Skripte | `/mnt/us/kmc/kpm/packages/kindle-tailscale/` | ja | Shell-Skripte, keine Geheimnisse |
| Tailscale-Programme | `/mnt/us/kindle-tailscale/bin/` | ja | offizielle Programme von Tailscale |
| `settings.txt` | `/mnt/us/kindle-tailscale/` | ja | Einstellungen, keine Geheimnisse |
| `auth.key` (nur kurz) | `/mnt/us/kindle-tailscale/` | ja | Der Key liegt dort nur bis zum nächsten **Tailscale Start**. |
| `login-url.txt` (nur kurz) | `/mnt/us/kindle-tailscale/` | ja | Einmaliger Anmelde-Link. Gelöscht nach der Anmeldung und bei Stop. |
| Geräteschlüssel (`tailscaled.state`) | `/var/local/tailscale/` (Rechte 700, root) | nein | Identität des Kindle im Tailnet |
| Logs | `/tmp/kindle-tailscale/` | nein | verschwinden beim Neustart |
| Autostart-Job (nur wenn eingeschaltet) | `/etc/upstart/kindle-tailscale.conf` | nein | 15 Zeilen Startskript |

Der USB-Speicher nutzt FAT. FAT überschreibt gelöschte Dateien nicht sofort. Ein gelöschter Auth-Key lässt sich deshalb eine Zeit lang wiederherstellen. Nutze nur Einmal-Keys. Der Weg mit Anmelde-Link legt gar keinen Key ab.

## Was das Paket als root tut

Scriptlets laufen auf einem Kindle mit Jailbreak als root. Das Paket nutzt diese Rechte für:

- Start und Stopp von tailscaled
- Lesen und Schreiben in `/var/local/tailscale` und `/tmp/kindle-tailscale`
- im Modus `tun`: `modprobe tun`, falls nötig `mknod /dev/net/tun`, und 2 Firewall-Regeln für `tailscale0`, nur im Arbeitsspeicher
- beim Autostart: Schreiben und Löschen von `/etc/upstart/kindle-tailscale.conf`

## Der Systembereich

KindleModding legt fest, dass Paket-Hooks nicht in den Systembereich (rootfs) schreiben. Das Paket hält sich daran, mit genau einer Ausnahme:

- **Autostart on** schreibt den Job. Das passiert nur, wenn du es antippst.
- **Autostart off** löscht ihn.
- **Ausnahme:** Die Deinstallation (`uninstall.sh`) löscht den Job, falls er existiert. Ein verwaister Job im Systembereich wäre schlimmer als dieser Eingriff. Ohne Job berührt die Deinstallation den Systembereich nicht. Ein Upgrade lässt ihn unverändert.

## Kein Hintergrund-Dienst mit root-Rechten

Andere Kindle-Apps für Tailscale nutzen eine Web-Oberfläche. Die braucht einen Dienst, der Befehle von der Oberfläche als root ausführt. Ein solcher Dienst nimmt Befehle von jedem Programm auf dem Kindle an. Dieses Paket hat keine Web-Oberfläche und keinen solchen Dienst. Es läuft nur, wenn du ein Scriptlet antippst.

## Prüfung der Downloads

Das Paket lädt die Tailscale-Programme von `https://pkgs.tailscale.com/stable/`.

- **Gepinnte Version:** Das Paket prüft gegen die SHA-256, die in `tailscale.version` im Paket steht.
- **Neuere Version (Update):** Das Paket prüft gegen die `.sha256`-Datei, die Tailscale neben dem Archiv veröffentlicht. Diese Prüfung schützt vor beschädigten Downloads. Gegen einen Angreifer, der pkgs.tailscale.com kontrolliert, schützt sie nicht.

Erst nach bestandener Prüfung ersetzt das Paket die Programme.

## Einstellungen aus dem USB-Speicher

`settings.txt` ist über USB veränderbar, und die Skripte laufen als root. Darum führt das Paket die Datei nie aus. Es liest nur `name=wert`-Zeilen und prüft jeden Wert gegen eine Liste erlaubter Zeichen. Ungültige Werte werden durch den Standard ersetzt.

## Tailscale-SSH

`ssh=on` erlaubt Geräten im Tailnet eine root-Shell auf dem Kindle, wenn deine Tailnet-Regeln es zulassen. Darum ist der Standard `off`. Nutze bei `on` Regeln mit `"action": "check"`, siehe [tailnet-admins.md](tailnet-admins.md).

## Logs an Tailscale

tailscaled schickt standardmäßig Diagnose-Logs an Tailscale. Mit `no_logs=on` schaltest du das ab. Dann kann der Tailscale-Support bei Problemen nicht helfen.

## Bekannte Grenzen

- Wer den Kindle in der Hand hat und den Jailbreak nutzt, kommt an `/var/local/tailscale`. Schütze den Kindle wie jedes andere Gerät in deinem Tailnet. Entferne ein verlorenes Gerät sofort in der Tailscale-Verwaltung.
- Im Modus `userspace` gehen nur Programme mit Proxy-Einstellung über Tailscale. Andere Programme nutzen das normale WLAN.

## Sicherheitsprobleme melden

Melde Sicherheitsprobleme nicht in einem öffentlichen Issue. Nutze die private Meldung über „Security → Report a vulnerability“ im Repository.
