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

**Regel:** Unterstützt ist ein Kindle mit KPM (Plattform `kindlepw2` oder `kindlehf`) und Linux 3.2 oder neuer, dem dokumentierten Minimum von Go. **Linux 3.0 und 3.1 sind experimentell** (Paperwhite 2 und 3, Kindle 7. Gen., Voyage, Oasis 1 mit 3.0.35): `install.sh` installiert die Programme und meldet „Experimentell: Dieser Kindle hat Linux 3.0. Tailscale ist offiziell erst ab 3.2 freigegeben. Es kann laufen, ist aber nicht geprüft.“ Tailscale startet erst, wenn du es einmal erlaubst: in der App (Hinweis „Trotzdem verwenden …“, dann **Erlauben**) oder mit `/var/local/kmc/bin/kpm launch kindle-tailscale allow-old-kernel` (Einstellung `old_kernel=allow`). Mit echter Anmeldung im Emulator getestet (PW3, Firmware 5.16.2.1.1): Verbindung, Bücher-Server über den Proxy (SOCKS5 und HTTP, wie KOReader ihn nutzt), 12 Minuten stabil inkl. einer WLAN-Unterbrechung von 45 Sekunden, sauberes Abmelden. Nicht getestet: echtes Gerät, Standby, mehrstündiger Betrieb, TUN (Linux 3.0.35 hat kein TUN). Ältere Kernel (2.6) werden mit einem klaren Grund abgelehnt, zum Beispiel „Dieser Kindle hat Linux 2.6 – Tailscale braucht mindestens 3.2.“

Die Liste der Modelle mit der Quelle jedes Eintrags (echtes Gerät, Emulator, Firmware-Analyse) steht in der README und in [devices.md](devices.md). Kurz:

| TUN | Modelle | Was das Paket tut |
| --- | --- | --- |
| im Kernel eingebaut | MediaTek-Kindles ab 2021: Paperwhite 5, Kindle 11. Gen. (2022 und 2024), Scribe (2022 und 2024), Paperwhite 6, Colorsoft | nutzt es; kein Modul, kein Download |
| Modul des Pakets oder der Modul-Liste | i.MX-Kindles mit Linux 4.1.15: Paperwhite 4, Kindle 10. Gen., Oasis 2 und 3 | lädt ein `tun.ko`, das zum Kernel passt, nur in den Arbeitsspeicher. Das Paket bringt das Modul des Paperwhite 4 mit 5.18.1 mit; es passt auch zu 5.18.1.1.1. Für andere Firmware-Versionen lädt **Modul suchen** eines aus der Modul-Liste des Releases (die Liste steht in [devices.md](devices.md)) |
| Modul der Modul-Liste, experimentell | Kindle 8. Gen. (Linux 3.10), und mit Linux 3.0 (experimentell, siehe unten) Paperwhite 2 und 3, Kindle 7. Gen., Voyage, Oasis 1 | Proxy-Modus; TUN mit einem Modul, das **Modul suchen** lädt, nur für die Firmware-Versionen der Liste |
| keines, nur Proxy | alles andere mit Linux 3.2 oder neuer, und jede Firmware-Version ohne Modul in der Liste | Proxy-Modus |

**Was „passt“ heißt:** Ein Modul passt zu einem Kernel, wenn der Kernel es annimmt: dieselbe vermagic (Kernel-Version und -Optionen) und für jede Kernel-Funktion, die das Modul aufruft, dieselbe Prüfsumme (CRC) wie der Kernel. Der Text von `/proc/version` enthält auch die Build-Zeit; zwei Firmware-Versionen mit derselben Kernel-Quelle (Paperwhite 4: 5.18.1 und 5.18.1.1.1) haben verschiedene Texte, aber dieselben Prüfsummen. Das Paket liest die Prüfsummen des laufenden Kernels aus den Kernel-Modulen des Systems in `/lib/modules`, vergleicht, und erst dann läuft `insmod`. Der Kernel prüft jede Prüfsumme noch einmal und lehnt ein Modul, das nicht passt, ohne Schaden ab. Im Emulator lehnten die Kernel älterer Paperwhite-4-Firmware und beider Oasis-Modelle das Modul von 5.18.1 ab („disagrees about version of symbol module_layout“), der Kindle 8 ebenso („version magic“), und Paperwhite 4 und Kindle 10. Gen. mit 5.18.1.1.1 luden es und liefen im TUN-Modus (in den Emulator-Tests von Hand eingefügt).

**Unsichere Punkte, nicht auf einem Gerät geprüft:**

- Der Kindle 8. Gen. (Linux 3.10.53) hat kein Netfilter im Kernel. Der TUN-Modus hängt nicht von `iptables` ab: Ohne Netfilter setzt das Paket keine Firewall-Regeln und schreibt eine Zeile ins Log. Mit dem Modul der Liste (5.16.2.1.1) lief im Emulator der TUN-Modus mit Anmeldung, Ping und HTTP; auf einem Gerät nicht getestet.
- Kindle 1, Kindle Keyboard und Kindle 4: Ihre Kernel-Versionen sind nicht bekannt; sie haben kein KPM, das Paket läuft dort ohnehin nicht.
- MediaTek-Kindles: TUN ist laut ihrer Kernel-Konfiguration eingebaut und ging im Emulator; auf einem echten Gerät nicht versucht.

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
4. Zeigt die Ausgabe `CONFIG_TUN=y`, oder gibt es ein `tun.ko` unter `/lib/modules/$(uname -r)/`, geht der TUN-Modus ohne Modul des Pakets; das Paket lädt dann nichts herunter.
5. Eigenes Modul: Hast du ein `tun.ko` für deinen Kernel gebaut, wähle es in der App unter **Einstellungen > Erweitert**. Die App zeigt seine vermagic und ob es passt, bevor sie es nimmt.

## Dein Kindle hat kein TUN und kein mitgeliefertes Modul

Die App zeigt den Hinweis „Kein passendes TUN-Modul für diese Firmware. Proxy-Modus aktiv“, wenn `mode` auf `auto` oder `tun` steht und TUN nicht starten konnte. Dann hat der Kernel kein TUN, das System hat kein eigenes TUN-Modul, und kein Modul des Pakets passt zu diesem Kernel. Tailscale läuft im Modus `userspace`: Nur Programme mit Proxy-Einstellung, etwa KOReader, erreichen das Tailnet.

Der Hinweis hat 2 Knöpfe:

- **Modul suchen** lädt die Modul-Liste (`kmod-index.json`) des Releases deiner Paket-Version von GitHub. Hat die Liste ein Modul für genau deinen Kernel-Build, oder eines, das zu deinem Kernel passt (dieselbe vermagic und Prüfsummen), lädt die App es, prüft Größe und SHA-256 und speichert es in `/var/local/kindle-tailscale/kmod/`. Läuft Tailscale, verbindet es neu und nutzt TUN. Ein Modul mit falscher Prüfsumme wird gelöscht; nichts wird gespeichert oder geladen. Hat die Liste noch kein Modul für deinen Kindle, sagt die Meldung das: Erstelle dann einen Geräte-Bericht. Solange das GitHub-Projekt nicht öffentlich ist oder das Release keine Liste hat, scheitert der Download mit der Adresse in der Meldung, und nichts ändert sich.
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
