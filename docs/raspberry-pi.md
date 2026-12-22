# Raspberry Pi als Display

Erprobt mit einem **Raspberry Pi 3 Model B** (1 GB) und Raspberry Pi OS Lite 64-bit an einem Fernseher mit 1920 × 1080, hochkant. Ein Pi 4 oder 5 hat mehr Reserven. Nimm ein kräftiges Netzteil (beim Pi 3: 5,1 V und 2,5 A).

**Richte den Pi am Schreibtisch ein** und bau ihn erst danach ein.

## 1. SD-Karte beschreiben

Mit dem [Raspberry Pi Imager](https://www.raspberrypi.com/software/): dein Modell, dann „Raspberry Pi OS (other)“ → **Raspberry Pi OS Lite (64-bit)**. In den Einstellungen Rechnername, Benutzer, WLAN mit Land, Zeitzone und SSH eintragen. Ein Pi 3 Model B kann nur WLAN mit 2,4 GHz.

## 2. FamilyHub einrichten

Per SSH am Pi anmelden, dann mit der Adresse deines Servers:

```
sudo apt update && sudo apt install -y git
git clone --depth 1 https://github.com/digitaldex/FamilyHub
sudo bash FamilyHub/pi/einrichten.sh 192.168.1.20:8090
sudo reboot
```

Das Skript installiert Chromium und einen schlanken Fenstermanager und startet die Anzeige künftig von selbst. Was es sonst ändert, steht [unten](#was-das-skript-ändert).

## 3. Koppeln

Nach dem Neustart zeigt der Bildschirm einen sechsstelligen Code. Gib ihn unter „Displays“ → „Raspberry Pi koppeln“ ein. Drehung, Name, Layout und Schaltverhalten stellst du danach nur noch in der Oberfläche ein. Steht das Bild auf dem Kopf, nimm 270 statt 90 Grad.

## Wenn etwas ausfällt

| Ausfall | Was passiert |
|---|---|
| Server oder WLAN weg | Der letzte Stand bleibt sichtbar, die Uhr läuft weiter. Nach einer Minute erscheint ein Hinweis. War der Bildschirm aus, geht er nach 5 Minuten an |
| Alles wieder da | Der Pi verbindet sich von selbst neu |
| Strom weg | Der Pi startet von selbst und zeigt sofort den letzten Stand |
| Pi hängt | Die eingebaute Überwachung startet ihn neu |

## Fehlersuche

| Beobachtung | Prüfen |
|---|---|
| Protokoll des Hilfsdienstes | `journalctl -t familyhub` |
| Kein Code auf dem Bildschirm | Vom Pi aus: `curl http://<server>:8090/gesund` muss antworten |
| Unterspannung | `vcgencmd get_throttled`: alles außer `0x0` spricht für ein zu schwaches Netzteil oder Kabel |
| Ruckeln oder hohe Last | Scrollen im Nachrichtenmodul abschalten. Alle 5 Minuten stehen Last, freier Speicher und Temperatur in `~/.local/share/familyhub/messwerte.csv` |

## Serveradresse ändern

`/etc/familyhub/server` bearbeiten und neu starten.

## Hilfsdienst aktualisieren

Seite, Module und Bilder holt sich der Pi selbst vom Server. Nur für Änderungen am Hilfsdienst: `git -C FamilyHub pull`, dann `einrichten.sh` erneut ausführen und neu starten.

## Was das Skript ändert

- Anmeldung des Benutzers am Bildschirm ohne Passwort, danach startet direkt die Anzeige
- Programm in `/opt/familyhub`, Serveradresse in `/etc/familyhub/server`, beides gehört dem Benutzer
- `sudo systemctl reboot` geht ohne Passwort, sonst nichts
- automatischer Neustart, wenn das System hängt (Watchdog)
- WLAN ohne Stromsparen, damit der Pi erreichbar bleibt
- Protokoll bleibt nach einem Neustart erhalten, höchstens 50 MB
