defmodule FamilyHub.Modul.Werte do
  @moduledoc "Messwerte aus Home Assistant als kleine Pillen."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "werte",
      name: "Messwerte",
      beschreibung: "Pillen aus Home Assistant",
      version: 1,
      groesse: {17, 2},
      mindest: {4, 2}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :werte, titel: "Werte", typ: :messwerte, standard: nil},
      %{name: :beschriftung, titel: "Namen anzeigen", typ: :ja_nein, standard: false},
      %{name: :pille, titel: "Dunkle Pille dahinter", typ: :ja_nein, standard: true}
    ]
  end

  @impl true
  def datenbedarf, do: :werte

  @impl true
  def beispiel do
    fest = %{stellen: 0, grenze: nil, farbe: "#ffb547"}

    %{
      zeit: DateTime.utc_now(:second) |> DateTime.to_iso8601(),
      werte: [
        Map.merge(fest, %{id: 1, name: "Verbrauch", symbol: "Blitz", wert: 432.0, einheit: "W"}),
        Map.merge(fest, %{id: 2, name: "Außen", symbol: "Thermometer", wert: 6.4, einheit: "°C", stellen: 1})
      ]
    }
  end
end
