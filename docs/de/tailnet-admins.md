# Für Tailnet-Verwalter

**Für wen:** Du verwaltest das Tailnet und willst den Kindle sicher einbinden.
**Was du danach kannst:** Du meldest den Kindle mit eigenem Tag an und erlaubst ihm nur die Dienste, die er braucht.

## Empfehlung in Kürze

1. Lege ein Tag `tag:kindle` an.
2. Melde den Kindle mit einem einmaligen, vorab genehmigten Auth-Key mit diesem Tag an. Oder melde ihn per Link an und gib ihm das Tag danach.
3. Erlaube `tag:kindle` nur die Ports deiner Bücher-Server.
4. Erlaube SSH auf den Kindle nur deinen Admins, mit `check`.

Geräte mit Tag gehören keinem Benutzer. Ihr Schlüssel läuft deshalb nicht ab.

## Auth-Keys

| Art | Empfehlung | Grund |
| --- | --- | --- |
| Einmalig („one-off“) | ja | Der Key liegt kurz im USB-Speicher (FAT). Gelöschte Dateien sind dort wiederherstellbar. Ein benutzter Einmal-Key ist wertlos. |
| Vorab genehmigt („pre-approved“) | ja, wenn du Geräte-Freigabe nutzt | Sonst wartet der Kindle auf deine Freigabe. |
| Mit Tag `tag:kindle` | ja | Der Kindle bekommt sofort die richtigen Rechte. |
| Wiederverwendbar („reusable“) | nein | Wer den Key findet, kann weitere Geräte anmelden. |
| Ephemer („ephemeral“) | nein | Der Kindle würde bei jeder längeren Pause aus dem Tailnet fallen. |

## Beispiel-Regeln (HuJSON)

Füge die Teile in deine bestehende Policy ein. Ersetze die Adresse durch die deines Servers.

```hujson
{
  "tagOwners": {
    "tag:kindle": ["autogroup:admin"],
  },

  "hosts": {
    "bookserver": "100.64.0.10",
  },

  "grants": [
    // Der Kindle erreicht nur Komga (25600) und einen OPDS-Dienst (5299).
    {"src": ["tag:kindle"], "dst": ["bookserver"], "ip": ["tcp:25600", "tcp:5299"]},
  ],

  "ssh": [
    // root-SSH auf den Kindle nur für Admins, mit erneuter Anmeldung.
    {
      "action": "check",
      "src":    ["autogroup:admin"],
      "dst":    ["tag:kindle"],
      "users":  ["root"],
    },
  ],

  "tests": [
    {
      "src":    "tag:kindle",
      "accept": ["bookserver:25600", "bookserver:5299"],
      "deny":   ["bookserver:22", "bookserver:443"],
    },
  ],
}
```

Achtung bei einer Regel `"src": ["*"]`: `*` schließt Geräte mit Tag ein. Dann erreicht der Kindle trotzdem alles. Ersetze `*` in dieser Regel durch `autogroup:member`.

## Was der Kindle im Netz kann

| Richtung | Modus `userspace` | Modus `tun` |
| --- | --- | --- |
| Kindle → Tailnet | nur Programme mit Proxy-Einstellung (`127.0.0.1:1055`) | alle Programme |
| Tailnet → Kindle, TCP | ja | ja |
| Tailnet → Kindle, UDP | nein | ja |
| Tailscale-SSH auf den Kindle | wenn `ssh=on` und deine Regeln es erlauben | wenn `ssh=on` und deine Regeln es erlauben |
| Taildrop | ja | ja |

Der Kindle bietet keine Subnetz-Routen und keinen Exit-Node an, solange du das nicht über `extra_up_args` einstellst.

## Den Kindle entfernen

1. Entferne den Kindle in der Verwaltung unter *Machines*.
2. Lösche auf dem Kindle per SSH den Ordner `/var/local/tailscale`. Sonst versucht der Kindle weiter, sich mit dem alten Schlüssel zu verbinden.
