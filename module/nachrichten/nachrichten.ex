defmodule FamilyHub.Modul.Nachrichten do
  @moduledoc "Schlagzeilen aus Feeds."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "nachrichten",
      name: "Nachrichten",
      beschreibung: "Schlagzeilen aus Feeds",
      version: 1,
      groesse: {18, 18},
      mindest: {8, 4}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :anzahl, titel: "Meldungen", typ: :zahl, min: 1, max: 30, standard: 10},
      %{name: :text, titel: "Kurztext", typ: :ja_nein, standard: true},
      %{name: :quelle, titel: "Quelle und Alter", typ: :ja_nein, standard: true},
      %{name: :scrollen, titel: "Scrollen, wenn nicht alles passt", typ: :ja_nein, standard: true},
      %{name: :tempo, titel: "Tempo", typ: :auswahl, werte: ["Langsam", "Mittel", "Schnell"], standard: "Langsam", wenn: %{scrollen: true}}
    ]
  end

  @impl true
  def datenbedarf, do: :meldungen

  @impl true
  def beispiel do
    [
      {"Stadt eröffnet neuen Radweg zwischen zwei Ortsteilen", "Der Weg ist vier Kilometer lang und durchgehend beleuchtet.", "Schlagzeilen", 20},
      {"Museum zeigt Funde aus der Römerzeit", "Kinder können an einer eigenen Grabungsstelle mitmachen.", "Regionales", 60},
      {"Mehr Störche am Niederrhein als im Vorjahr", "Vor allem feuchte Wiesen helfen den Tieren.", "Regionales", 120},
      {"Heimmannschaft dreht Spiel in der Nachspielzeit", "Drei Tore fielen in den letzten zehn Minuten.", "Schlagzeilen", 180},
      {"Neuer Fahrplan bringt Züge auch am späten Abend", "Die Strecke wird künftig nach 22 Uhr bedient.", "Regionales", 300},
      {"Bücherei verlängert ihre Öffnungszeiten", "", "Regionales", 2 * 24 * 60}
    ]
    |> Enum.map(fn {titel, text, quelle, minuten} ->
      zeit = DateTime.utc_now() |> DateTime.add(-minuten * 60) |> DateTime.truncate(:second)
      %{titel: titel, text: text, quelle: quelle, zeit: DateTime.to_iso8601(zeit)}
    end)
  end
end
