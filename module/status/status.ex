defmodule FamilyHub.Modul.Status do
  @moduledoc "Statusleiste: links offene Fenster und andere Zustände, rechts Messwerte aus Home Assistant."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "status",
      name: "Statusleiste",
      beschreibung: "Offene Fenster, Alarmanlage, Geräte",
      version: 1,
      groesse: {36, 2},
      mindest: {8, 1}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :zustaende, titel: "Fenster und andere Zustände", typ: :zustaende, standard: nil},
      %{name: :fenster, titel: "Offene Fenster", typ: :auswahl, werte: ["Namen, ab 4 die Anzahl", "Nur Anzahl"], standard: "Namen, ab 4 die Anzahl"},
      %{name: :alles_zu, titel: "„Alle Fenster zu“ anzeigen", typ: :ja_nein, standard: true},
      %{name: :werte, titel: "Messwerte rechts", typ: :messwerte, standard: []},
      %{name: :streifen, titel: "Dunkler Streifen dahinter", typ: :ja_nein, standard: true}
    ]
  end

  @impl true
  def datenbedarf, do: :werte

  # dieselbe Datenart wie die Messwerte, deshalb steckt deren Beispiel mit darin
  @impl true
  def beispiel do
    Map.put(FamilyHub.Modul.Werte.beispiel(), :zustaende, [
      %{id: 11, name: "Bad", art: "Fenster", symbol: "Fenster", farbe: "#ffc04d", aktiv: true},
      %{id: 12, name: "Küche", art: "Fenster", symbol: "Fenster", farbe: "#ffc04d", aktiv: false},
      %{id: 13, name: "Waschmaschine fertig", art: "Gerät", symbol: "Waschmaschine", farbe: "#ffc04d", aktiv: true}
    ])
  end
end
