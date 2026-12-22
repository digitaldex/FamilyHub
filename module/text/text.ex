defmodule FamilyHub.Modul.Text do
  @moduledoc "Freier Text: Notiz oder Überschrift."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "text",
      name: "Text",
      beschreibung: "Notiz oder Überschrift",
      version: 1,
      groesse: {14, 3},
      mindest: {2, 1}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :text, titel: "Text", typ: :absatz, max: 500, standard: "Willkommen zu Hause"}
    ]
  end

  @impl true
  def datenbedarf, do: nil

  @impl true
  def beispiel, do: nil
end
