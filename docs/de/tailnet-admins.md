# Für Tailnet-Verwalter

**Für wen:** Du verwaltest das Tailnet und willst den Kindle sicher einbinden.
**Was du danach kannst:** Du meldest den Kindle mit eigenem Tag an und erlaubst ihm nur die Dienste, die er braucht.

## Empfehlung in Kürze

1. Lege ein Tag `tag:kindle` an.
2. Melde den Kindle mit einem einmaligen, vorab genehmigten Auth-Key mit diesem Tag an. Oder melde ihn per Link an und gib ihm das Tag danach.
3. Erlaube `tag:kindle` nur die Ports deiner Bücher-Server.
4. Erlaube SSH auf den Kindle nur deinen Admins, mit `check`.

Geräte mit Tag gehören keinem Benutzer. Ihr Schlüssel läuft deshalb nicht ab. Aus demselben Grund geht Taildrop auf einem Kindle mit Tag nicht, siehe „Taildrop und Tags“ unten.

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
| Taildrop an den Kindle | nur ohne Tag | nur ohne Tag |

Der Kindle bietet keine Subnetz-Routen und keinen Exit-Node an, solange du das nicht über `extra_up_args` einstellst.

## Taildrop und Tags

Taildrop schickt Dateien nur zwischen Geräten desselben Benutzers. Ein Gerät mit Tag gehört keinem Benutzer. Darum geht Taildrop nicht an einen Kindle mit `tag:kindle` und nicht von ihm. Quellen:

- Tailscale-Dokumentation zu Taildrop: <https://tailscale.com/docs/features/taildrop>
- GitHub-Issue tailscale/tailscale#16612: <https://github.com/tailscale/tailscale/issues/16612>

Auf einem Kindle Paperwhite 4 mit `tag:kindle` scheiterte `tailscale file cp` von einem Computer an den Kindle mit „cannot send files: peer is owned by a different user“.

Das Paket erkennt das Tag. Mit Tag zeigt die App in der Zeile „Taildrop“ „Nicht möglich: Dieser Kindle hat ein ACL-Tag.“ und bietet **Abholen** nicht an.

Wähle eine von 2 Einrichtungen:

| Einrichtung | Vorteil | Nachteil |
| --- | --- | --- |
| Kindle mit `tag:kindle` | Deine Regeln begrenzen den Kindle auf die Dienste, die er braucht. Der Schlüssel läuft nicht ab. | Kein Taildrop |
| Kindle ohne Tag, als Benutzer angemeldet | Taildrop geht. | Der Kindle gehört diesem Benutzer und bekommt dessen Rechte. Der Schlüssel läuft ab wie die Schlüssel anderer Geräte dieses Benutzers. |

Ohne Tag erreicht jeder, der den Kindle in der Hand hat, jedes Gerät, das dieser Benutzer erreicht. Darum empfiehlt diese Anleitung das Tag.

## Gerätename

Den Gerätenamen setzt der Benutzer in der App, als `hostname`. Der Standard ist `kindle`. Bei mehreren Kindles in einem Tailnet gib jedem Kindle einen eigenen Namen, zum Beispiel kindle-anna.

Ein geänderter Gerätename wirkt beim nächsten Verbinden. Er ändert den Gerätenamen in der Verwaltung und den MagicDNS-Namen des Kindle, zum Beispiel von `kindle` auf `kindle-anna`. Hast du den Kindle vorher in der Verwaltung umbenannt, bleibt der Name aus der Verwaltung.

- Regeln mit `tag:kindle` bleiben gültig. Sie nutzen den Namen nicht.
- Die Tailscale-Adresse des Kindle bleibt gleich. Einträge unter `hosts` mit dieser Adresse bleiben gültig.
- Ändere den alten MagicDNS-Namen überall, wo du ihn nutzt, zum Beispiel in einem SSH-Befehl.

## Den Kindle entfernen

1. Entferne den Kindle in der Verwaltung unter *Machines*.
2. Lösche auf dem Kindle per SSH den Ordner `/var/local/tailscale`. Sonst versucht der Kindle weiter, sich mit dem alten Schlüssel zu verbinden.
