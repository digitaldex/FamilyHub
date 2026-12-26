# FamilyHub

Ein digitaler Wandkalender für die Familie, den du selbst betreibst: Termine, Wetter, Nachrichten und Gäste-WLAN auf einem hochkant aufgehängten Bildschirm. Ein Docker-Container liefert Verwaltung und Daten, angezeigt wird auf einem Raspberry Pi oder in jedem Browser. Kein Abo, keine Cloud, kein Konto bei einem Anbieter.

<p>
  <img src="docs/bilder/display.jpg" width="300" alt="Display im Hochformat mit Uhr, Wetter, Terminliste, Nachrichten und Monatskalender">
  <img src="docs/bilder/editor.jpg" width="560" alt="Editor: Module per Maus auf dem Bildschirm anordnen und einstellen">
</p>

*Alle Bilder zeigen erfundene Daten.*

> **In English:** FamilyHub is a self-hosted wall calendar for the family: calendars (iCloud, Google, any ICS link), weather, news feeds and a guest Wi-Fi QR code on a portrait screen. A single Docker container serves the admin interface and the data; a Raspberry Pi or any browser shows the screen. Interface and documentation are currently in German only; date and time on the display can be switched to English.

## Was es kann

- **Module frei anordnen:** Uhr, Kalender (Liste, Woche, Monat), Wetter, Nachrichten, Messwerte, Statusleiste, Gäste-WLAN und Text, per Maus auf einem feinen Raster. Speichern wirkt sofort auf dem Display.
- **Kalender aus iCloud, Google und jedem ICS-Link**, mit Serienterminen, Ausnahmen und Zeitumstellung. Nur anzeigen, geändert wird weiter in der eigenen Kalender-App.
- **Mehrere Layouts mit Zeitfenster**, zum Beispiel ein eigenes für den Morgen.
- **Messwerte aus Home Assistant** als kleine Pillen, zum Beispiel Stromverbrauch oder die echte Außentemperatur, auch im Wettermodul.
- **Statusleiste:** offene Fenster, scharfe Alarmanlage, „Waschmaschine fertig“, ebenfalls aus Home Assistant.
- **Hintergründe wechseln über den Tag**, eigene Fotos werden zugeschnitten und farblich angeglichen.
- **Bildschirm schalten per MQTT**, etwa mit einem Bewegungsmelder über Home Assistant. Am Raspberry Pi schaltet FamilyHub den Fernseher per CEC über das HDMI-Kabel. Dazu Verzögerung und Nachtruhe.
- **Läuft weiter, wenn etwas ausfällt:** Ohne Server oder Internet bleibt der letzte Stand sichtbar, die Uhr geht weiter.
- **Alles in der Oberfläche einstellbar**, keine Konfigurationsdateien. Einstellungen lassen sich als verschlüsselte Datei sichern.

## Schnellstart

[`compose.yaml`](compose.yaml) in einen Ordner legen und starten:

```
docker compose up -d
```

Danach `http://<adresse-des-servers>:8090` öffnen und den Zugang anlegen. **Mach das gleich nach dem Start:** Wer die Seite zuerst öffnet, legt den Zugang fest.

> FamilyHub ist für das Heimnetz gedacht und spricht nur HTTP. Stelle es nicht ungeschützt ins Internet, von unterwegs nimm ein VPN.

## Anleitungen

| | |
|---|---|
| [Installation](docs/installation.md) | Docker, Daten, Aktualisieren, Umzug |
| [Bedienung](docs/bedienung.md) | Quellen, Editor, Layouts, Hintergründe, Sicherung |
| [Raspberry Pi](docs/raspberry-pi.md) | Display am Fernseher einrichten, koppeln, Fehlersuche |
| [Bildschirm schalten](docs/bildschirm-schalten.md) | MQTT, CEC, Nachtruhe, Home Assistant |
| [Eigenes Modul schreiben](docs/modul-schreiben.md) | ein Ordner, ein Eintrag, fertig |
| [Aufbau und Technik](docs/architektur.md) | wie alles zusammenhängt, Tests, Bauen |

## Datenschutz

FamilyHub ruft nur ab, was du einträgst: deine Kalender-Links und Feeds, dein Home Assistant sowie, falls eingerichtet, das Wetter bei [Open-Meteo](https://open-meteo.com/). Dorthin gehen nur die Koordinaten des Ortes und bei der Suche der Ortsname. Es gibt keine Statistik und keinen Kontakt zum Entwickler. Links und Passwörter liegen verschlüsselt in der Datenbank.

## Lizenz

Programm: [GNU AGPL 3.0](LICENSE). Bilder: siehe [Bildnachweis](BILDNACHWEIS.md). Schriften: Roboto (Apache License 2.0), Red Hat Text und Red Hat Display (SIL Open Font License 1.1). Wetterdaten: Open-Meteo.com (CC BY 4.0), im kostenlosen Zugang nur für nicht kommerzielle Nutzung.

FamilyHub ist ein privates Projekt ohne Verbindung zu Herstellern gleichnamiger oder ähnlich benannter Produkte.
