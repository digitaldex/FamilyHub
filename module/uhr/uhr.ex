defmodule FamilyHub.Modul.Uhr do
  @moduledoc "Uhrzeit und Datum. Läuft auf dem Gerät weiter, auch wenn der Server fehlt."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "uhr",
      name: "Uhr",
      beschreibung: "Zeit und Datum",
      version: 1,
      groesse: {16, 6},
      mindest: {6, 3}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :sekunden, titel: "Sekunden", typ: :ja_nein, standard: true},
      %{name: :datum, titel: "Datum", typ: :ja_nein, standard: true}
    ]
  end

  @impl true
  def datenbedarf, do: nil

  @impl true
  def beispiel, do: nil
end
