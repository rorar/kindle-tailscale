# Geräte

**Entwurf.** Welcher Kindle kindle-tailscale ausführt, und wie. Jeder Eintrag
nennt, woher die Aussage stammt:

- **Gerät**: auf einem echten Kindle getestet.
- **Emulator**: im Emulator getestet (`tests/emulator/`): Amazons Firmware,
  mit jb.sh gejailbreakt, in eink-emulator gestartet. Der Emulator führt den
  echten Kernel und das echte System aus, aber nicht das echte WLAN. Eine
  Anmeldung an einem Tailnet wurde dort darum nicht getestet: „läuft“ heißt
  installiert, tailscaled gestartet, `NeedsLogin`, Proxy auf 127.0.0.1:1055,
  und im TUN-Modus `tailscale0` aktiv.
- **Firmware**: aus Amazons Update-Paket gelesen (Kernel-Version und
  `CONFIG_TUN`), nicht ausgeführt.

Der TUN-Modus braucht TUN im Kernel oder ein Modul für genau diesen
Kernel-Build. Ohne TUN läuft Tailscale im Modus `userspace`: Nur Programme mit
Proxy-Einstellung (etwa KOReader) erreichen das Tailnet.

## Unterstützt, TUN im Kernel

TABLE_NATIVE

## Unterstützt, TUN mit dem mitgelieferten Modul

TABLE_PATCH

## Vielleicht, oder später

TABLE_MAYBE

## Nicht unterstützt

TABLE_NOT
