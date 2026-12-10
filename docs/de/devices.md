# Geräte

**Entwurf.** Welcher Kindle kindle-tailscale ausführt, und wie. Jeder Eintrag
nennt, woher die Aussage stammt:

- **Gerät**: auf einem echten Kindle getestet.
- **Emulator**: im Emulator getestet (`tests/emulator/`): Amazons Firmware,
  mit jb.sh gejailbreakt, in eink-emulator gestartet. Der Emulator führt den
  echten Kernel und das echte System aus, aber nicht das echte WLAN; dort hat
  sich darum niemand an einem Tailnet angemeldet. „Läuft“ heißt: mit KPM
  installiert, tailscaled gestartet, Zustand `NeedsLogin`, Proxy auf
  127.0.0.1:1055, und im TUN-Modus `tailscale0` aktiv mit Firewall-Regeln und
  dem DNS des Tailnets.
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

## Unterstützt, TUN mit dem mitgelieferten Modul

Der Kernel hat kein TUN. Das Paket bringt `tun.ko` für einen Kernel-Build mit
und lädt es in den Speicher. Heute findet das Paket ein Modul nur über den
genauen Text von `/proc/version`. Ohne passendes Modul läuft das Paket im
Modus `userspace`, und die App zeigt den TUN-Hinweis (siehe
[compatibility.md](compatibility.md)).

| Modell | Firmware | Kernel | Quelle |
| --- | --- | --- | --- |
| Kindle Paperwhite 4 (10. Gen., 2018) | 5.18.1 | 4.1.15 | **Gerät** und **Emulator** (KPM 0.2.2 und 0.2.4): TUN mit dem mitgelieferten Modul, alle Szenarien |
| Kindle Paperwhite 4 | 5.18.1.1.1 | 4.1.15 | **Emulator**: userspace läuft; TUN `no_match` (anderes Build-Datum), also Proxy-Modus. Das 5.18.1-Modul, von Hand geladen, funktioniert hier: TUN-Modus, `tailscale0` aktiv |
| Kindle Paperwhite 4 | 5.16.2.1.1, 5.16.3 | 4.1.15 | **Emulator**: userspace läuft; TUN `no_match`. Das 5.18.1-Modul wird abgelehnt („disagrees about version of symbol module_layout“) |
| Kindle 10. Gen. (2019) | 5.18.1.1.1, 5.11.1 | 4.1.15 | **Emulator**: userspace läuft; TUN `no_match`, also Proxy-Modus. Auf 5.18.1.1.1 funktioniert das Paperwhite-4-Modul von 5.18.1, von Hand geladen (TUN-Modus, `tailscale0` aktiv); auf 5.11.1 wird es abgelehnt |
| Kindle Oasis 2 (9. Gen.) | 5.16.2.1.1 | 4.1.15 | **Emulator**: userspace läuft; TUN `no_match`, also Proxy-Modus |
| Kindle Oasis 3 (10. Gen.) | 5.18.2.1.1, 5.12.1.1 | 4.1.15 | **Emulator**: ebenso; das 5.18.1-Modul wird abgelehnt |

## Vielleicht, oder später

| Modell | Warum | Quelle |
| --- | --- | --- |
| Kindle 8. Gen. (2016) | Kernel 3.10.53 ohne TUN und ohne Netfilter. userspace läuft; TUN bräuchte ein `tun.ko` für 3.10.53 (das 4.1.15-Modul wird abgelehnt: falsche Version Magic) | **Emulator** (5.16.2.1.1) |
| Kindle Scribe 3, Scribe Colorsoft (2025) | Noch kein Jailbreak. 64-Bit-Kernel 6.6 ohne TUN: Ein Modul müsste für arm64 gebaut werden | Firmware |
| Kindle 2026, Paperwhite 2026, Colorsoft 2026 | Noch kein Jailbreak. Kernel 5.15.41 mit `CONFIG_TUN=y`. Im Emulator (5.20.3) installiert jb.sh 2.2.1 auf Kindle 2026 und Colorsoft 2026 zwar KPM, aber `/mnt/us` bleibt nach einem Neustart ohne exec, die Tailscale-Programme können also nicht laufen; auf Paperwhite 2026 wendet der Emulator jb.sh nicht an | Firmware, **Emulator** (kein funktionierender Jailbreak) |

## Nicht unterstützt

| Modell | Warum | Quelle |
| --- | --- | --- |
| Kindle Paperwhite 2 und 3, Voyage, Kindle 7. Gen., Oasis 1 | Kernel 3.0.35. Tailscale ist in Go geschrieben, und Go nennt Linux 3.2 als Minimum. Das Paket installiert die Programme nicht und startet nicht (install.sh und `launch.sh start` sagen das). Im Emulator lief tailscaled 1.106.4 von Hand gestartet trotzdem bis `NeedsLogin`, der Proxy lauschte; ob eine Verbindung klappt, wurde nicht getestet | **Emulator** (Paperwhite 2 und Kindle 7 5.12.2.2, Voyage 5.13.6, Paperwhite 3 und Oasis 1 5.16.2.1.1) |
| Kindle Touch, Paperwhite 1, Kindle 4 und älter | Kernel 2.6, kein KPM | Firmware |
| Kindle 2, DX | Kein WLAN | Firmware |
