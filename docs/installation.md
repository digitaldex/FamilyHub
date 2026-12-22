# Installation

Du brauchst einen Rechner, der ständig läuft und Docker kann (x86-64 oder ARM mit 64 Bit). Im Betrieb belegt FamilyHub rund 200 MB Arbeitsspeicher.

## Mit Docker Compose

`compose.yaml` aus diesem Repository in einen Ordner legen und dort starten:

```
docker compose up -d
```

## Mit docker run

```
docker run -d --name familyhub --restart unless-stopped \
  -p 8090:8090 -v familyhub-daten:/data \
  ghcr.io/digitaldex/familyhub:latest
```

Danach `http://<adresse-des-servers>:8090` öffnen. Der Assistent fragt nach Benutzername, Passwort, Sprache der Anzeige und Zeitzone. Alles andere stellst du in der Oberfläche ein.

## Einen eigenen Ordner statt eines Docker-Volumes verwenden

Das Programm läuft im Container als Benutzer 1000. Der Ordner muss ihm gehören:

```
mkdir -p /pfad/zu/familyhub && sudo chown 1000:1000 /pfad/zu/familyhub
docker run … -v /pfad/zu/familyhub:/data …
```

Verwendet dein System andere Benutzernummern, gib sie mit `--user <uid>:<gid>` an und passe den Besitzer des Ordners an.

## Was im Datenordner liegt

| Datei | Inhalt |
|---|---|
| `familyhub.db` | alle Einstellungen und die zuletzt geholten Inhalte |
| `schluessel` | Hauptschlüssel, wird beim ersten Start erzeugt |
| `bilder/` | eigene und angeglichene Fotos |

**Ohne `schluessel` sind Kalender-Links und Passwörter in der Datenbank nicht mehr lesbar.** Sichere deshalb immer den ganzen Ordner, am besten bei gestopptem Container. Unabhängig davon gibt es die [Sicherung in der Oberfläche](bedienung.md#sicherung).

## Aktualisieren

```
docker compose pull && docker compose up -d
```

Die Datenbank stellt sich beim Start selbst um. Gekoppelte Raspberry Pis holen sich neue Anzeigedateien von selbst. Vor größeren Sprüngen eine Sicherung herunterladen.

## Umziehen auf einen anderen Server

In der alten Installation unter „Einstellungen“ die Sicherung herunterladen, in der neuen einspielen. Danach auf jedem Raspberry Pi die neue Adresse eintragen, siehe [Raspberry Pi](raspberry-pi.md#serveradresse-ändern). Neu koppeln ist nicht nötig.

## Einstellungen des Containers

| Variable | Bedeutung | Vorgabe |
|---|---|---|
| `PORT` | Port im Container | `8090` |
| `DATEN` | Datenordner im Container | `/data` |

Mehr gibt es bewusst nicht.

## Passwort vergessen

Es gibt keine Rücksetzfunktion. Mit einer heruntergeladenen Sicherung kommst du trotzdem weiter: Container stoppen, Datenordner leeren, neu einrichten, Sicherung einspielen.
