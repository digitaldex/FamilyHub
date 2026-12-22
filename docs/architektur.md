# Aufbau und Technik

```
 Kalender / Feeds / Wetter / Home Assistant   MQTT-Broker
            |                                |
     +------v--------------------------------v------+
     |  Container (Elixir, Phoenix LiveView, SQLite)|
     |  Quellen > Zwischenspeicher > Layouts        |
     +-----------^----------------------^-----------+
                 | WebSocket            | WebSocket
     +-----------+-----------+   +------+-----------+
     | Raspberry Pi          |   | Browser          |
     | Hilfsdienst > Chromium|   | (angemeldet)     |
     +-----------------------+   +------------------+
```

- **Der Server rechnet, das Display zeichnet nur.** Serientermine, Bildzuschnitt und QR-Code entstehen auf dem Server.
- **Dieselben Web Components** laufen auf dem Fernseher, in der Vorschau und im Editor.
- **Der Pi hält eine einzige Verbindung** zum Server. Chromium lädt nur vom Hilfsdienst auf demselben Gerät, deshalb erscheint nie eine Fehlerseite.

## Ordner

| Pfad | Inhalt |
|---|---|
| `lib/family_hub/` | Quellen, Layouts, Displays, Schalten, Sicherung |
| `lib/family_hub_web/` | Oberfläche und Schnittstelle für die Geräte |
| `module/` | Anzeigemodule, je ein Ordner |
| `priv/anzeige/` | Seite, die auf dem Fernseher läuft |
| `priv/static/` | Oberfläche: Editor, Aussehen, Schriften |
| `pi/` | Hilfsdienst und Einrichtung des Raspberry Pi |
| `werkzeug/` | Tests und Hilfen für die Entwicklung |

## Schnittstelle für Geräte

| Aufruf | Zweck |
|---|---|
| `POST /geraet/koppeln` | liefert `code` (zum Anzeigen) und `geheim` (behält das Gerät), 10 Minuten gültig |
| `POST /geraet/abholen` mit `geheim` | 202 = noch nicht bestätigt, 200 = `schluessel`, 404 = abgelaufen |
| `GET /geraet/verbindung` | WebSocket mit `Authorization: Bearer <schluessel>`; 401 oder Schließcode 4401 = Gerät entfernt |
| `GET /anzeige/<name>` | Dateien der Anzeige: Programmcode, Schriften, Hintergründe |
| `GET /gesund` | `{"ok": true, "version": "…"}` für die Überwachung |

Der Server schickt bei jeder Änderung `{"typ":"stand","stand":{…}}`, darin alle Dateien mit Prüfsumme. Messwerte ändern sich oft und kommen einzeln als `{"typ":"werte","werte":{…}}`; das Gerät schreibt sie nicht auf die SD-Karte. Das Gerät schickt alle 30 Sekunden `{"typ":"lebenszeichen","werte":{…}}`.

## Sicherheit

- Links, Passwörter und geholte Inhalte liegen mit AES-256-GCM verschlüsselt in der Datenbank. Der Hauptschlüssel liegt daneben im Datenordner. Das schützt eine einzeln kopierte Datenbank, nicht den ganzen Ordner.
- Passwörter für den Zugang mit Argon2. Nach 5 Fehlversuchen ist die Anmeldung 5 Minuten gesperrt.
- Jedes Gerät hat einen eigenen Schlüssel, der Server speichert davon nur eine Prüfsumme.
- Die Dateien unter `/anzeige/` sind ohne Anmeldung abrufbar. Eigene Fotos haben Namen, die sich nicht erraten lassen.
- Die Oberfläche spricht nur HTTP und gehört ins Heimnetz.

## Bibliotheken: zwei bewusste Entscheidungen

- **Serientermine:** `rrule` stimmt in 1236 Vergleichsfällen mit `python-dateutil` überein (`test/daten/serienregeln.txt`). `ical` wich in 38 davon ab, z. B. beim 31. jedes Monats. Das Lesen der Dateien, Ausnahmen und Zeitzonen sind eigener Code.
- **MQTT:** `tortoise311` meldet falsche Zugangsdaten nicht und lässt bei Fehlversuchen Verbindungen offen. `FamilyHub.Mqtt` prüft die Anmeldung deshalb vorher selbst und baut nach einem Abbruch neu auf.

## Entwickeln

Gebraucht wird nur Docker:

```
werkzeug/test.sh                   # alle Tests
werkzeug/test.sh browser editor    # Bedienung im echten Browser, Skripte in werkzeug/browser/
python3 -I pi/test_geraet.py       # Schaltlogik des Raspberry Pi
docker build -t familyhub .        # Image bauen, die Tests laufen mit
```

Bezeichner und Texte im Code sind deutsch.
