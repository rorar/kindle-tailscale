# Geräte

Welcher Kindle kindle-tailscale ausführt, und wie. Die README hat die kurze
Liste; hier stehen die Belege. Jeder Eintrag nennt, woher die Aussage stammt:

- **Gerät**: auf einem echten Kindle getestet.
- **Emulator**: im Emulator getestet (`tests/emulator/`): Amazons Firmware,
  mit jb.sh gejailbreakt, in eink-emulator gestartet. Der Emulator führt den
  echten Kernel und das echte System aus, aber nicht das echte WLAN. Die
  automatischen Tests melden sich an keinem Tailnet an: „Läuft“ heißt mit KPM
  installiert, tailscaled gestartet, Zustand `NeedsLogin`, Proxy auf
  127.0.0.1:1055, und im TUN-Modus `tailscale0` aktiv mit Firewall-Regeln und
  dem DNS des Tailnets. Einen Test mit echter Anmeldung gab es von Hand, auf
  Linux 3.0 (siehe „Experimentell“).
- **Firmware**: aus Amazons Update-Paket gelesen (Kernel-Version und
  `CONFIG_TUN`), nicht ausgeführt.

Der TUN-Modus braucht TUN im Kernel oder ein Modul für genau diesen
Kernel-Build. Ohne TUN läuft Tailscale im Modus `userspace`: Nur Programme mit
Proxy-Einstellung (etwa KOReader) erreichen das Tailnet.

Ein Jailbreak mit KPM ist immer nötig. Welcher Jailbreak auf welcher Firmware
geht, zeigt der Jailbreak Wizard von KindleModding; der Emulator wendet jb.sh
an, die Nutzlast der aktuellen Jailbreaks, ohne den Exploit.

## Unterstützt, TUN im Kernel

Der Kernel hat `CONFIG_TUN=y`. Der TUN-Modus geht ohne Modul.

| Modell | Firmware | Kernel | Quelle |
| --- | --- | --- | --- |
| Kindle 11. Gen. (2022) | 5.19.2.0.1 | 4.9.77 | **Emulator**: Installation, userspace, TUN (`builtin`), App, Deinstallation |
| Kindle 11. Gen. (2024) | 5.20.3, 5.17.1.0.2 | 4.9.77 | **Emulator**: ebenso |
| Kindle Colorsoft (2024) | 5.20.3, 5.18.1 | 5.15.41 | **Emulator**: ebenso |
| Kindle Paperwhite 5 (11. Gen., 2021) | 5.19.2 | 4.9.77 | **Emulator**: ebenso |
| Kindle Paperwhite 6 (12. Gen., 2024) | 5.20.3 | 5.15.41 | **Emulator**: ebenso |
| Kindle Scribe (2022) | 5.20.3 | 4.9.77 | **Emulator**: ebenso |
| Kindle Scribe (2024) | 5.20.3 | 4.9.77 | **Emulator**: ebenso |

## Unterstützt, TUN mit einem Modul

Der Kernel hat kein TUN. Das Paket bringt `tun.ko` für einen Kernel-Build mit
(Paperwhite 4, 5.18.1) und lädt es in den Speicher, wenn es zum laufenden
Kernel passt: derselbe Text von `/proc/version`, oder dieselbe vermagic und
dieselben Prüfsummen (CRCs) der Kernel-Funktionen, die es aufruft (seit
0.9.0). Für die anderen Builds hat die Modul-Liste des Releases ein Modul:
**Modul suchen** in der App lädt es, prüft Größe und SHA-256, speichert es und
verbindet neu im TUN-Modus (siehe [compatibility.md](compatibility.md)). Jedes
Modul ist aus Amazons Firmware-Paket und seiner GPL-Quelle gebaut, auf GitHub
und lokal mit denselben Bytes, und jedes Symbol, das es importiert, hat im
Kernel jeder Firmware, für die es gelistet ist, dieselbe CRC. Ohne passendes
Modul läuft das Paket im Modus `userspace`, und die App zeigt den TUN-Hinweis.

„Download-Test“ unten: das Emulator-Szenario `ts_kmod` (Amazons Firmware,
Jailbreak, der eigene Download der App aus einer Kopie der Modul-Liste), dann
`insmod`, TUN-Modus, eine echte Anmeldung an einem Wegwerf-Headscale (Adresse
aus 100.64.0.0/10 auf `tailscale0`) und `tailscale ping`, ICMP-Ping und HTTP
über `tailscale0` an einen zweiten Knoten.

| Modell | Firmware | Kernel | Quelle |
| --- | --- | --- | --- |
| Kindle Paperwhite 4 (10. Gen., 2018) | 5.18.1 | 4.1.15 | **Gerät** und **Emulator** (KPM 0.2.2 und 0.2.4): TUN mit dem mitgelieferten Modul, alle Szenarien |
| Kindle Paperwhite 4 | 5.18.1.1.1 | 4.1.15 | **Emulator**: Nur die Build-Zeit in `/proc/version` ist anders; das 5.18.1-Modul passt nach vermagic und CRCs und lädt ohne Download (TUN-Grund `compatible`, `tailscale0` aktiv) |
| Kindle 10. Gen. (2019) | 5.18.1.1.1 | 4.1.15 | **Emulator**: ebenso; das Paperwhite-4-Modul von 5.18.1 passt zu seinem Kernel und lädt ohne Download |
| Kindle Paperwhite 4 | 5.13.7 bis 5.17.1.0.3 (5.13.7, 5.14.2, 5.15.1, 5.16.2.1.1, 5.16.3, 5.16.9, 5.16.21, 5.17.1, 5.17.1.0.3) | 4.1.15 | **Emulator**: Download-Test bestanden auf 5.13.7, 5.16.3 und 5.17.1.0.3 (ein Modul für alle neun Builds: ihre Kernel haben dieselben CRCs) |
| Kindle 10. Gen. (2019) | 5.11.1 | 4.1.15 | **Emulator**: Download-Test bestanden (Modul von Paperwhite 4 5.10.2: dieselben CRCs) |
| Kindle Paperwhite 4 | 5.10.2, 5.10.3 | 4.1.15 | **Firmware**: Modul aus der Quelle von 5.10.2, die CRCs des Kernels gleichen denen von Kindle 10. Gen. 5.11.1, wo der Download-Test bestanden ist. Der Emulator startet diese Versionen nicht |
| Kindle Oasis 2 (9. Gen.) | 5.16.2.1.1 | 4.1.15 | **Emulator**: Download-Test bestanden |
| Kindle Oasis 3 (10. Gen.) | 5.12.1.1, 5.18.2.1.1 | 4.1.15 | **Emulator**: Download-Test auf beiden bestanden (je ein Modul) |

Gebaut, aber nicht in der Modul-Liste, weil der Emulator diese Firmware nicht
ausführen kann (Startschleife, oder das Paket lässt sich nicht importieren):
Paperwhite 4 5.10.1.2 und Oasis 2 5.9.2. Ihre Module passen zur CRC-Tabelle des
Kernels selbst; sie warten auf einen Test.

## Experimentell: TUN auf dem Kindle 8 und auf Linux 3.0

Derselbe Download, für Kernel ohne `CONFIG_MODVERSIONS`: Der Kernel prüft nur
die Versionszeichenkette eines Moduls. Darum ist jedes Modul aus der GPL-Quelle
genau dieser Firmware gebaut und nur für diese `/proc/version` gelistet (der
Paperwhite 3 5.16.2.1.1 nimmt das Modul des Paperwhite 2, weil seine eigene
Quelle dieselben Bytes ergibt). Nicht auf einem Gerät getestet.

| Modell | Firmware | Kernel | Quelle |
| --- | --- | --- | --- |
| Kindle 8. Gen. (2016) | 5.16.2.1.1 | 3.10.53 | **Emulator**: Download-Test bestanden. Der Kernel hat kein Netfilter: Das Paket setzt keine Firewall-Regeln, TUN geht ohne sie |
| Kindle Paperwhite 2, Kindle 7. Gen. | 5.12.2.2 (derselbe Kernel) | 3.0.35 | **Emulator**: Download-Test bestanden auf dem Paperwhite 2 und auf dem Kindle 7. Gen. (nachdem der alte Kernel erlaubt ist, siehe unten) |
| Kindle Paperwhite 3 | 5.16.2.1.1 | 3.0.35 | **Emulator**: Download-Test bestanden |
| Kindle Voyage | 5.13.6 | 3.0.35 | **Emulator**: Download-Test bestanden |
| Kindle Oasis 1 | 5.16.2.1.1 | 3.0.35 | **Emulator**: Download-Test bestanden (der erste Lauf scheiterte: unter Last war die App noch mit Verbinden beschäftigt und lehnte den Download mit 409 ab; das Szenario wartet jetzt auf den Auftrag) |

Gebaut, aber nicht in der Modul-Liste (der Emulator kann das Paket nicht
importieren oder vorbereiten): Kindle 8. Gen. 5.8.2.1 und Oasis 1 5.7.4.

## Vielleicht, oder später

| Modell | Warum | Quelle |
| --- | --- | --- |
| Kindle Scribe 3, Scribe Colorsoft (2025) | Noch kein Jailbreak. 64-Bit-Kernel 6.6 ohne TUN: Ein Modul müsste für arm64 gebaut werden | Firmware |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | Noch kein Jailbreak. Kernel 5.15.41 mit `CONFIG_TUN=y`. Im Emulator (5.20.3) installiert jb.sh 2.2.1 auf Kindle 2026 und Colorsoft 2026 zwar KPM, aber `/mnt/us` bleibt nach einem Neustart ohne exec, die Tailscale-Programme können also nicht laufen; auf Paperwhite 2026 wendet der Emulator jb.sh nicht an | Firmware, **Emulator** (kein funktionierender Jailbreak) |

## Experimentell: Linux 3.0

Kernel 3.0.35, unter 3.2, dem Minimum, das Go nennt. Das Paket installiert die
Programme mit der Warnung „Experimentell: Dieser Kindle hat Linux 3.0.
Tailscale ist offiziell erst ab 3.2 freigegeben. Es kann laufen, ist aber
nicht geprüft.“ Tailscale startet erst, wenn du es einmal erlaubst: in der App
(**Trotzdem verwenden …**, zwei Schritte) oder mit `launch.sh allow-old-kernel`
(Einstellung `old_kernel=allow`). Der Kernel hat kein TUN: Proxy-Modus, und TUN-Modus mit einem geladenen Modul (siehe oben).

| Modell | Firmware | Kernel | Quelle |
| --- | --- | --- | --- |
| Kindle Paperwhite 2 und 3, Kindle 7. Gen., Voyage, Oasis 1 | 5.12.2.2 (Paperwhite 2, Kindle 7), 5.13.6 (Voyage), 5.16.2.1.1 (Paperwhite 3, Oasis 1) | 3.0.35 | **Emulator**: tailscaled 1.106.4 läuft auf allen fünf bis `NeedsLogin`, der Proxy lauscht. Mit 0.9.0 (Paperwhite 3 5.16.2.1.1, Paperwhite 2 5.12.2.2): Installation mit der Warnung, Start abgelehnt bis zur Erlaubnis, dann Modus `userspace`. Mit echter Anmeldung getestet (Paperwhite 3, Firmware 5.16.2.1.1): Verbindung, Bücher-Server über den Proxy, 12 Minuten stabil inkl. WLAN-Unterbrechung. Nicht getestet: echtes Gerät, Standby, mehrstündiger Betrieb |

## Nicht unterstützt

| Modell | Warum | Quelle |
| --- | --- | --- |
| Kindle Touch, Paperwhite 1 | Linux 2.6.31, kein KPM | Firmware |
| Kindle 4, Kindle Keyboard, Kindle 1 | Kein KPM; Kernel nicht bekannt | – |
| Kindle 2, DX | Kein WLAN, Linux 2.6.22 | Firmware |
