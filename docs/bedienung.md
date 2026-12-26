# Bedienung

In dieser Reihenfolge kommst du am schnellsten zu einem fertigen Display: **Quellen** eintragen, im **Editor** anordnen, unter **Displays** anzeigen.

## Quellen

![Seite „Quellen“ mit drei Kalendern](bilder/quellen.jpg)

Eine Quelle legst du einmal an und nutzt sie in beliebig vielen Modulen. Beim Hinzufügen prüft FamilyHub den Link und sagt, was nicht stimmt. Links und Passwörter werden danach nicht mehr angezeigt, nur noch ersetzt.

| Quelle | So kommst du an den Link |
|---|---|
| iCloud-Kalender | Kalender-App: beim Kalender auf das Info-Symbol, „Öffentlicher Kalender“ einschalten, Link teilen. Wer den Link kennt, kann mitlesen |
| Google Kalender | am PC: Einstellungen des Kalenders, „Privatadresse im iCal-Format“ |
| Andere Kalender | jeder Link im ICS-Format, z. B. Abfallkalender oder Vereinsplan |
| Nachrichten | Adresse eines RSS- oder Atom-Feeds |
| Wetter | Ort suchen und auswählen |
| Gäste-WLAN | Netzname und Passwort. Der QR-Code enthält das Passwort, nimm deshalb nur das Gästenetz |

Kalender werden alle 15, Nachrichten alle 10 und das Wetter alle 20 Minuten abgerufen. Klappt ein Abruf nicht, bleiben die alten Daten stehen und der Grund erscheint hier.

### Home Assistant

1. In Home Assistant auf das eigene Profil gehen, Reiter „Sicherheit“, dort unter „Langlebige Zugriffstoken“ einen Schlüssel erstellen. Am besten für einen **eigenen Benutzer ohne Administratorrechte**: Home Assistant kennt keine reinen Leseschlüssel, FamilyHub liest aber nur.
2. Unter „Quellen“ Adresse (z. B. `http://homeassistant.local:8123`) und Schlüssel eintragen.
3. Nach Werten suchen und sie anklicken. Name, Symbol, Nachkommastellen und eine Farbe ab einem Grenzwert lassen sich je Wert einstellen.
4. Im Editor das Modul **Messwerte** einfügen. Im Modul **Wetter** kann „Aktuelle Temperatur von“ statt des Wetterdienstes ein eigener Fühler sein.

**Zustände für die Statusleiste** stehen darunter und werden genauso gesucht. FamilyHub schlägt Text, Symbol und Art vor:

| Art | Erscheint in der Leiste |
|---|---|
| Fenster | solange der Kontakt „on“ meldet, zusammengefasst als „Offen: Bad, Küche“ |
| Alarmanlage | solange sie scharf ist |
| Gerät | wenn Wasch- oder Spülmaschine fertig ist. Wähle dafür den Betriebszustand des Geräts oder den Leistungssensor der Steckdose |
| Zustand | solange etwas anderes „on“ oder „open“ meldet |

Meldet ein Gerät seinen Betriebszustand selbst (z. B. über Home Connect), zählt der Wechsel von „run“ auf „finished“. Bei einem Leistungssensor gilt es als gestartet, wenn es eine Minute lang mehr als 40 W zieht, und als fertig, wenn es danach 10 Minuten unter 10 W bleibt. Die Meldung verschwindet beim nächsten Start, spätestens nach 2 Stunden. Startet FamilyHub mitten im Programm neu, erkennt es ein Gerät mit Betriebszustand sofort wieder, eines mit Leistungssensor erst, wenn es erneut heizt oder schleudert.

Das Modul **Statusleiste** zeigt links die Zustände und rechts auf Wunsch Messwerte. Sind vier oder mehr Fenster offen, nennt es nur die Anzahl. Antwortet ein Kontakt nicht, steht dort „Fenster: unbekannt“ statt „Alle Fenster zu“.

Abgefragt werden nur die gewählten Werte und Zustände, alle 10 Sekunden. Kurze Aussetzer eines Sensors überbrückt FamilyHub bis zu 2 Minuten mit dem letzten Wert. Kommt 5 Minuten nichts Neues, erscheint ein Strich statt eines veralteten Werts, und das Wettermodul nimmt wieder den Wetterdienst.

**Symbole nach Stichwort:** Kommt ein Wort wie „Abfall“ im Titel eines Termins vor, steht das passende Symbol davor.

## Editor

![Editor mit ausgewähltem Kalendermodul](bilder/editor.jpg)

- **Hinzufügen:** ohne ausgewähltes Modul rechts unten. Jedes Modul darf mehrfach vorkommen, je mit eigenen Einstellungen.
- **Verschieben und Größe ändern:** ziehen, am roten Punkt vergrößern. Am Handy das Modul erst antippen.
- **Tasten:** Pfeile verschieben, mit Umschalt ändern sie die Größe, Entf löscht, Strg+Z macht rückgängig, Strg+S speichert.
- **Speichern:** Erst dann ändert sich das Display.

Fehlt eine Quelle, zeigt der Editor Beispieldaten und das Display einen kurzen Hinweis.

**Zwei getrennte Kalender:** das Kalendermodul zweimal einfügen und in jedem unten auswählen, welche Kalender es zeigt.

**Größe der Termine:** Im Kalendermodul gibt es dafür einen eigenen Regler. Datum und Wochentage behalten ihre Größe.

**Nachrichten** scrollen langsam, wenn nicht alle in die Fläche passen. Das lässt sich im Modul abschalten, was schwache Geräte entlastet.

## Layouts und Zeiten

Unter „Displays“. Ein Layout ohne Zeitfenster gilt immer. Eins mit Zeitfenster hat in dieser Zeit Vorrang, auch über Mitternacht. Voraussetzung: Das Display steht auf „Automatisch nach Uhrzeit“.

## Hintergründe

![Galerie der Hintergründe](bilder/bilder.jpg)

Bilder wechseln im gewählten Abstand, auf Wunsch passend zur Tageszeit (Morgen 5 bis 10, Tag 10 bis 17, Abend 17 bis 22 Uhr, danach Nacht). Eigene Fotos werden aus der Mitte auf 1080 × 1920 zugeschnitten und verlieren dabei alle Zusatzangaben, auch den Aufnahmeort. „Farblich angleichen“ passt Fotos an die ruhige Stimmung der Serie an, 0 % zeigt das Original.

## Displays

![Ein Display mit Vorschau und Schaltverhalten](bilder/displays.jpg)

- **Im Browser:** Display anlegen, „Im Browser öffnen“, Fenster auf den Bildschirm ziehen, „Vollbild“. Das geht mit jedem Gerät, das am FamilyHub angemeldet ist.
- **Am Raspberry Pi:** siehe [Raspberry Pi](raspberry-pi.md).
- **Schalten:** siehe [Bildschirm schalten](bildschirm-schalten.md).

„Entfernen“ sperrt ein Gerät sofort.

## Sicherung

Unter „Einstellungen“ lädst du alles in einer Datei herunter: Layouts, Quellen samt Links und Passwörtern, Displays, MQTT, Home Assistant und eigene Fotos. Sie ist mit einem Passwort verschlüsselt, das du dabei wählst. **Ohne dieses Passwort ist die Datei wertlos.** Beim Einspielen wird alles ersetzt, nur dein Zugang bleibt.
