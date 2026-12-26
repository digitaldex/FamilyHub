# Eigenes Modul schreiben

Ein Modul ist ein Ordner unter `module/` und bringt alles selbst mit. Der Editor braucht keine Änderung: Er baut das Formular aus deiner Beschreibung.

| Datei | Inhalt |
|---|---|
| `kd-<name>.js` | Darstellung als Web Component `<kd-name>` |
| `<name>.ex` | Steckbrief, Einstellungen, Datenbedarf, Beispieldaten |
| `<name>_test.exs` | Tests |

Dazu kommt **ein Eintrag** in der Liste `@module` in `lib/family_hub/modul.ex`.

## Beispiel: Countdown

`module/countdown/countdown.ex`

```elixir
defmodule FamilyHub.Modul.Countdown do
  @moduledoc "Tage bis zu einem Datum"
  use FamilyHub.Modul

  @impl true
  def steckbrief,
    do: %{schluessel: "countdown", name: "Countdown", beschreibung: "Tage bis zu einem Datum",
          version: 1, groesse: {12, 4}, mindest: {4, 2}}

  @impl true
  def einstellungen,
    do: [
      %{name: :titel, titel: "Anlass", typ: :text, max: 40, standard: "Urlaub"},
      %{name: :datum, titel: "Datum (JJJJ-MM-TT)", typ: :text, max: 10, standard: "2027-07-01"}
    ]

  @impl true
  def datenbedarf, do: nil

  @impl true
  def beispiel, do: nil
end
```

`module/countdown/kd-countdown.js`

```js
class KdCountdown extends HTMLElement {
  set zustand(z) {
    const { titel, datum } = z.einstellungen;
    const tage = Math.ceil((Date.parse(datum) - Date.now()) / 864e5);
    this.textContent = Number.isFinite(tage) ? `${titel}: noch ${Math.max(0, tage)} Tage` : titel;
  }
}
customElements.get("kd-countdown") || customElements.define("kd-countdown", KdCountdown);
```

Damit es sich auch ohne neuen Zustand aktualisiert, fehlt noch ein Zeitgeber, siehe `module/uhr/kd-uhr.js`.

## Was das Modul bekommt

Über die Eigenschaft `zustand`: `{ einstellungen, daten, sprache, zeitzone }`. `daten` ist `null`, wenn die Quelle noch nicht eingerichtet ist. Schriftgröße, Farbe, Ausrichtung und Fläche setzt der Rahmen. Arbeite deshalb mit `em` und `height: 100%`.

## Einstellungen

| Typ | Weitere Angaben | Feld im Editor |
|---|---|---|
| `:ja_nein` | | Schalter |
| `:zahl` | `min`, `max`, wahlweise `schritt` und `einheit` | Schieberegler |
| `:auswahl` | `werte` (Liste von Texten) | Auswahlliste |
| `:text`, `:absatz` | `max` | Eingabefeld |
| `:kalender`, `:messwerte`, `:zustaende` | | Auswahl der Kalender, Messwerte bzw. Zustände, `nil` = alle |
| `:messwert` | `leer` (Text für keinen) | ein Messwert. Das Modul bekommt dann zusätzlich `werte` |

Mit `wenn: %{ansicht: "Liste"}` erscheint ein Feld nur, wenn ein anderes diesen Wert hat. Ungültige Werte ersetzt der Server durch den Standard.

## Vorhandene Daten

`datenbedarf/0` gibt eine dieser Arten zurück. Das genaue Format zeigt `beispiel/0` des jeweiligen Moduls.

| Art | Inhalt | Beispiel |
|---|---|---|
| `:termine` | Termine aller Kalender, Serien schon ausgerechnet, in Ortszeit | `module/kalender` |
| `:wetter` | aktuell und 7 Tage | `module/wetter` |
| `:meldungen` | Meldungen aller Feeds, neueste zuerst | `module/nachrichten` |
| `:wlan` | Name und QR-Code | `module/wlan` |
| `:werte` | Messwerte und Zustände aus Home Assistant mit Uhrzeit | `module/werte`, `module/status` |

Eine neue Art entsteht in `lib/family_hub/quellen.ex`.

## Regeln

1. Ein Modul ruft nichts selbst ab. Daten holt der Server, einmal für alle.
2. **Texte aus Daten nur über `textContent`**, nie über `innerHTML`.
3. Sparsam zeichnen, das Ziel ist ein Raspberry Pi 3: nur Geändertes anfassen, keine Unschärfe, keine Mischmodi. Bewegung höchstens über `transform` und immer abschaltbar.
4. Zeitgeber in `disconnectedCallback` beenden.
5. Fehlende oder kaputte Daten dürfen keinen Fehler auslösen.
