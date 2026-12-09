# Umstieg von anderen Tailscale-Lösungen

**Für wen:** Du nutzt auf dem Kindle schon Tailscale, mit tailscale_kual, qingshan/tailscale oder einem KOReader-Plugin.
**Was du danach kannst:** Du wechselst zu kindle-tailscale, ohne dass sich 2 Lösungen in die Quere kommen.

## Warum nur eine Lösung laufen darf

Alle diese Lösungen starten ein eigenes tailscaled. Die meisten nutzen denselben Proxy-Port 1055 und beenden beim Start andere tailscaled-Prozesse. **Verbinden** in der App dieses Pakets beendet ebenfalls jedes laufende tailscaled. Lass deshalb nur eine Lösung installiert.

## Was das Paket übernimmt

- **Programme:** Die Installation übernimmt `tailscale` und `tailscaled` aus diesen Ordnern, wenn die Version zur Paketversion passt. Dann entfällt der Download.
  - `/mnt/us/extensions/tailscale/bin/` (tailscale_kual)
  - `/mnt/us/tailscale/bin/` (qingshan/tailscale)
  - `/mnt/us/koreader/plugins/tailscale.koplugin/bin/` (KOReader-Plugin)
- **Anmeldung:** Das Paket nutzt `/var/local/tailscale/` als Zustandsordner. Lag deine bisherige Anmeldung dort, bleibt sie erhalten. Sonst meldest du den Kindle neu an.

## Von tailscale_kual

1. Tippe in KUAL auf „Stop Tailscaled“, oder starte den Kindle neu.
2. Installiere kindle-tailscale nach [quickstart.md](quickstart.md).
3. Lösche per USB den Ordner `extensions/tailscale` und eigene Scriptlets für Tailscale aus `documents`, samt ihrer `.sdr`-Ordner.
4. Hatte tailscale_kual seinen Zustand in `extensions/tailscale/bin/tailscaled.state`: Die Anmeldung wird nicht übernommen. Melde den Kindle neu an und entferne das alte Gerät in der Tailscale-Verwaltung.

## Von qingshan/tailscale

1. Tippe `;kpm uninstall tailscale` in die Suchleiste. Die Deinstallation entfernt auch den Autostart-Job jenes Pakets.
2. Installiere kindle-tailscale nach [quickstart.md](quickstart.md).
3. Die Anmeldung von qingshan liegt in `/mnt/us/tailscale/var/`. Sie wird nicht übernommen. Melde den Kindle neu an.
4. Lösche danach den Ordner `tailscale` im USB-Speicher. Er enthält den alten Geräteschlüssel.

## Vom KOReader-Plugin

1. Wähle im Plugin „Disconnect and Stop Service“.
2. Lösche den Ordner `koreader/plugins/tailscale.koplugin`.
3. Installiere kindle-tailscale nach [quickstart.md](quickstart.md).
4. Prüfe in KOReader den Proxy. Manche Plugins nutzen Port 1056. Dieses Paket nutzt `http://127.0.0.1:1055`.

## Prüfen

1. Öffne die App **Tailscale**. Dort muss „Verbunden“ stehen.
2. Prüfe in der Tailscale-Verwaltung, dass der Kindle nur einmal unter *Machines* steht. Entferne doppelte Einträge.
