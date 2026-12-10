# Kompatibilität

**Für wen:** Du hast einen anderen Kindle als den getesteten und willst wissen, ob das Paket darauf läuft.
**Was du danach kannst:** Du prüfst dein Gerät selbst und meldest das Ergebnis.

## Voraussetzungen

| Voraussetzung | Grund | Prüfung |
| --- | --- | --- |
| Moderner Jailbreak mit KPM | Das Paket ist ein KPM-Paket. | In der Suchleiste `;kpm update` eingeben. Es erscheint Text am oberen Rand. |
| Hotfix mit Ausführung im USB-Speicher (`/MNTUS_EXEC`) | Die Tailscale-Programme liegen im USB-Speicher. | Die Installation meldet es, wenn es fehlt. |
| Linux-Kernel 3.2 oder neuer | Tailscale ist in Go geschrieben. Go braucht ab Version 1.24 Linux 3.2. | per SSH: `uname -r` |
| Plattform `kindlehf` oder `kindlepw2` | Nur dafür gibt es KPM. | KPM installiert das Paket nur auf diesen Plattformen. |
| optional: TUN im Kernel oder ein Modul, das das Paket mitbringt | für den TUN-Modus: Jedes Programm erreicht das Tailnet. Ohne TUN nutzt das Paket den Modus `userspace`. | per SSH: `zcat /proc/config.gz \| grep CONFIG_TUN`. `# CONFIG_TUN is not set` heißt: kein TUN im Kernel. |
| optional: KOReader in `/mnt/us/koreader` mit `luajit` und `frontend/dump.lua` | Der KOReader-Proxy ändert die KOReader-Einstellungen mit dem luajit und dem Serializer von KOReader selbst. Ohne beide Dateien zeigt die App „KOReader ist nicht installiert“. | per SSH: `ls -l /mnt/us/koreader/luajit /mnt/us/koreader/frontend/dump.lua` |
| optional: `curl` | Der Test eines Bücher-Servers im Einrichtungs-Assistenten nutzt `curl`. Ohne `curl` zeigt der Test „HTTP 000“. | per SSH: `command -v curl` |

## Modelle

| Modell | Plattform | Kernel (nach Wissen der Community) | Status | TUN |
| --- | --- | --- | --- | --- |
| Kindle Paperwhite 4 (10. Gen., 2018) | `kindlehf` | 4.1.15, ohne TUN | **getestet** (Firmware 5.18.1) | Firmware 5.18.1: **mitgeliefertes Modul, getestet**. Andere Firmware: Geräte-Bericht nötig |
| Kindle Oasis 2 und 3 (9./10. Gen.) | `kindlehf` | 4.1.15 | erwartet | Geräte-Bericht nötig |
| Kindle 10. Gen. (2019) | `kindlehf` | 4.1.x | erwartet | Geräte-Bericht nötig |
| Kindle Paperwhite 5, Kindle 11. Gen., Scribe | `kindlehf` | 4.9 oder neuer | erwartet | Geräte-Bericht nötig |
| Kindle Paperwhite 6 (12. Gen., 2024) | `kindlehf` | neuer, mit TUN | erwartet, wenn jailbreakbar | kein Modul nötig (erwartet) |
| Kindle Colorsoft, Kindle 12. Gen. | `kindlehf` | neuer | erwartet, wenn jailbreakbar | Geräte-Bericht nötig |
| Kindle Paperwhite 2 und 3, Voyage, Kindle 7./8. Gen. | `kindlepw2` | 3.0.35 | **wahrscheinlich nicht** (Kernel unter 3.2) | – |
| Kindle 5, Paperwhite 1 und älter | – | 2.6.x | **nicht unterstützt** | – |

„Erwartet“ heißt: gleiche Plattform und ausreichender Kernel, aber kein Test. Der Kernel steht nur nach Wissen der Community in der Tabelle. Prüfe ihn auf deinem Gerät mit `uname -r`.

**Die Spalte TUN:** Ohne TUN läuft das Paket auf jedem Modell oben mit „erwartet“ im Modus `userspace`. Dann erreichen nur Programme mit Proxy-Einstellung das Tailnet.

- **Mitgeliefertes Modul, getestet:** Der Kernel hat kein TUN. Das Paket bringt `tun.ko` für genau diesen Kernel-Build mit und lädt es in den Arbeitsspeicher. Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 lud das Modul, und tailscaled meldete TUN.
- **Kein Modul nötig (erwartet):** Der Kernel hat TUN schon. Der Kindle Paperwhite 6 (12. Generation) hat TUN im Kernel, laut dem Projekt [kindle-wireguard](https://github.com/PinguIntel/kindle-wireguard). Dieses Paket ist darauf nicht getestet.
- **Geräte-Bericht nötig:** Noch weiß niemand, ob der Kernel TUN hat. Hat er kein TUN, muss jemand ein Modul für seinen Kernel-Build bauen. Siehe „Dein Kindle hat kein TUN und kein mitgeliefertes Modul“ unten.

Ein Modul passt nur zu einem Kernel-Build. Ein Firmware-Update kann einen neuen Kernel-Build bringen. Dann lädt das Paket das alte Modul nicht, und Tailscale läuft im Modus `userspace`, bis es ein Modul für den neuen Build gibt.

## Getestet mit Version 0.3.0

Auf einem Kindle Paperwhite 4 mit Firmware 5.18.1 und KOReader v2026.07.1:

- **Trennen** und **Verbinden** funktionieren mit einem echten Finger. Version 0.3.0 schaltet keine Kindle-Gesten mehr ein. Vor dieser Änderung brachte ein Tippen mit dem Finger die App zum Absturz.
- Der KOReader-Proxy wurde mit dem luajit und dem Serializer von KOReader gesetzt und zurückgespielt.
- Der Test im Einrichtungs-Assistenten erreichte eine Komga-OPDS-Adresse über den Proxy. Der Server antwortete mit 401.
- Der Weg zurück auf Tailscale 1.104.2 mit Download dauerte 88 Sekunden und erreichte „Verbunden“.
- Der Weg zurück auf die gespeicherte Version 1.106.4 dauerte 24 Sekunden ohne Download.

Andere KOReader-Versionen sind nicht getestet. Der KOReader-Proxy braucht ein KOReader, das `luajit` und `frontend/dump.lua` in seinem Ordner hat und den Proxy in den Schlüsseln `http_proxy` und `http_proxy_enabled` von `settings.reader.lua` ablegt.

## Dein Gerät prüfen

1. Öffne eine SSH-Verbindung zum Kindle, zum Beispiel mit Jobman.
2. Führe diese Befehle aus:
   ```sh
   uname -r
   ls -l /dev/net/tun
   zcat /proc/config.gz | grep CONFIG_TUN
   ls -l /MNTUS_EXEC
   ```
3. Ist der Kernel 3.2 oder neuer, sollte das Paket im Modus `userspace` laufen.
4. Zeigt die Ausgabe `CONFIG_TUN=y` oder `CONFIG_TUN=m`, sollte der TUN-Modus ohne mitgeliefertes Modul funktionieren.

## Dein Kindle hat kein TUN und kein mitgeliefertes Modul

Die App zeigt den Hinweis „Kein passendes TUN-Modul für diese Firmware. Proxy-Modus aktiv“, wenn `mode` auf `auto` oder `tun` steht und TUN nicht starten konnte. Dann hat der Kernel kein TUN, und das Paket hat kein Modul für diesen Kernel-Build (`/proc/version`). Tailscale läuft im Modus `userspace`: Nur Programme mit Proxy-Einstellung, etwa KOReader, erreichen das Tailnet.

Der Hinweis hat 2 Knöpfe:

- **Modul suchen** lädt die Modul-Liste (`kmod-index.json`) des Releases deiner Paket-Version von GitHub. Hat die Liste ein Modul für genau deinen Kernel-Build, lädt die App es, prüft Größe und SHA-256 und speichert es in `/var/local/kindle-tailscale/kmod/`. Läuft Tailscale, verbindet es neu und nutzt TUN. Ein Modul mit falscher Prüfsumme wird gelöscht; nichts wird gespeichert oder geladen. Hat die Liste noch kein Modul für deinen Kindle, sagt die Meldung das: Erstelle dann einen Geräte-Bericht. Solange das GitHub-Projekt nicht öffentlich ist oder das Release keine Liste hat, scheitert der Download mit der Adresse in der Meldung, und nichts ändert sich.
- **Geräte-Bericht erstellen** schreibt den Bericht, siehe unten. Mit dem Bericht kann ein Entwickler ein Modul für deinen Kernel-Build bauen, siehe [development.md](development.md).

**Den Bericht schicken:**

1. Tippe im Hinweis auf **Geräte-Bericht erstellen**. Warte, bis das Meldungsfeld „Geräte-Bericht geschrieben: kindle-tailscale/device-report.tar.gz im USB-Speicher. Er enthält keine Seriennummer.“ zeigt. Ohne App: Führe per SSH `/var/local/kmc/bin/kpm launch kindle-tailscale report` aus.
2. Verbinde den Kindle per USB mit dem Computer.
3. Kopiere die Datei `kindle-tailscale/device-report.tar.gz` auf den Computer.
4. Eröffne ein Issue auf <https://github.com/rorar/kindle-tailscale/issues> mit dem Titel „Geräte-Bericht: <Modell>“.
5. Hänge die Datei `device-report.tar.gz` an das Issue an.
6. Nenne im Issue das Modell und die Firmware-Version.

Ist das Modul in einem Release, aktualisiere das Paket und tippe auf **Modul suchen**.

Sagt der Hinweis „Das TUN-Modul für diese Firmware ließ sich nicht laden (checksum)“ oder „(insmod_failed)“, gibt es ein Modul für diesen Kernel-Build, aber es ist beschädigt oder der Kernel lehnt es ab. Schicke einen Geräte-Bericht und die Datei `/tmp/kindle-tailscale/kindle-tailscale.log`.

**Was der Bericht enthält:**

- den Text von `/proc/version`: Kernel-Version und Build-Zeit
- die Ausgabe von `uname -r` und `uname -m`
- die Kernel-Konfiguration `/proc/config.gz`
- die erste Zeile von `/etc/prettyversion.txt`: die Firmware-Version
- die erste Zeile von `/etc/version.txt`: die Build-Nummer der Firmware, die Amazons Quellarchiv benennt
- den TUN-Zustand: TUN geladen oder nicht, und die Zeilen `CONFIG_TUN`, `CONFIG_MODULES`, `CONFIG_MODVERSIONS` und `CONFIG_MODULE_SIG` der Kernel-Konfiguration
- bis zu 5 Kernel-Module des Kindle, jedes kleiner als 200 KB. Der Bau vergleicht die Symbol-Versionen des neuen Moduls mit ihnen.

Der Bericht enthält keine Seriennummer, keine Tailscale-Adresse, keinen Gerätenamen und keine Daten über deine Netzwerke.

## Geräte-Bericht

Melde dein Ergebnis als Issue mit dem Titel „Geräte-Bericht: <Modell>“. Kopiere diese Vorlage:

```text
Modell:
Firmware-Version:
Ausgabe von uname -r:
Ausgabe von ls -l /dev/net/tun:
Paket-Version:
Tailscale-Version:
KOReader-Version (wenn installiert):
Modus (App Tailscale, Zeile Modus):
Funktioniert: ja / nein
Wenn nein, Meldung am Bildschirm:
```

Teile keine Seriennummer, keine Tailscale-Adressen und keine Gerätenamen.
