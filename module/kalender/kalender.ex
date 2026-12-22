defmodule FamilyHub.Modul.Kalender do
  @moduledoc "Termine als Liste, Woche oder Monat."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "kalender",
      name: "Kalender",
      beschreibung: "Liste, Woche oder Monat",
      version: 1,
      groesse: {16, 22},
      mindest: {8, 6}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :ansicht, titel: "Ansicht", typ: :auswahl, werte: ["Liste", "Woche", "Monat"], standard: "Liste"},
      %{name: :tage, titel: "Tage im Voraus", typ: :zahl, min: 1, max: 30, standard: 14, wenn: %{ansicht: "Liste"}},
      %{name: :wochen, titel: "Wochen", typ: :zahl, min: 2, max: 6, standard: 5, wenn: %{ansicht: "Monat"}},
      %{name: :ort, titel: "Ort anzeigen", typ: :ja_nein, standard: true, wenn: %{ansicht: "Liste"}},
      %{name: :kw, titel: "Kalenderwoche", typ: :ja_nein, standard: true, wenn: %{ansicht: "Monat"}},
      %{name: :termingroesse, titel: "Größe der Termine", typ: :zahl, min: 50, max: 150, schritt: 5, einheit: " %", standard: 90},
      %{name: :kalender, titel: "Kalender", typ: :kalender, standard: nil}
    ]
  end

  @impl true
  def datenbedarf, do: :termine

  # Termine relativ zu heute. Zeiten sind Ortszeit als Text, ganztägig mit exklusivem Ende.
  @impl true
  def beispiel do
    heute = Date.utc_today()

    kalender = [
      %{id: 1, name: "Familie", farbe: "#4d97d1"},
      %{id: 2, name: "Schule", farbe: "#4c9a68"},
      %{id: 3, name: "Verein", farbe: "#9a6bc0"},
      %{id: 4, name: "Abfall", farbe: "#c98a2b"}
    ]

    termine =
      [
        {0, "17:00", "Training Kinderturnen", 3, "Sporthalle", "Sport"},
        {1, nil, "Restabfall", 4, "", "Tonne"},
        {1, "15:30", "Plätzchen backen", 1, "", nil},
        {2, "09:15", "Zahnarzt", 1, "Praxis am Markt", "Arzt"},
        {3, nil, "Papier", 4, "", "Tonne"},
        {3, "18:00", "Essen bei Oma", 1, "", nil},
        {5, nil, "Geburtstag Paul", 1, "", "Torte"},
        {7, nil, "Bioabfall", 4, "", "Tonne"},
        {9, "19:30", "Elternabend", 2, "Klassenraum 2b", "Schule"},
        {11, "16:30", "Training Kinderturnen", 3, "", "Sport"},
        {14, nil, "Restabfall", 4, "", "Tonne"},
        {16, "10:00", "Autowerkstatt", 1, "", nil},
        {17, "08:00", "Wandertag", 2, "", nil},
        {20, "19:00", "Mitgliederversammlung", 3, "", nil},
        {22, nil, "Bioabfall", 4, "", "Tonne"},
        {25, "14:00", "Besuch aus Köln", 1, "", nil}
      ]
      |> Enum.map(fn {tage, zeit, titel, kal, ort, symbol} ->
        tag = heute |> Date.add(tage) |> Date.to_iso8601()

        if zeit do
          %{titel: titel, ort: ort, ganztag: false, start: tag <> "T" <> zeit, ende: tag <> "T" <> ende(zeit), kal: kal, symbol: symbol}
        else
          ende = heute |> Date.add(tage + 1) |> Date.to_iso8601()
          %{titel: titel, ort: ort, ganztag: true, start: tag, ende: ende, kal: kal, symbol: symbol}
        end
      end)
      |> Enum.concat([
        %{
          titel: "Ausflug an die Nordsee",
          ort: "",
          ganztag: true,
          start: heute |> Date.add(4) |> Date.to_iso8601(),
          ende: heute |> Date.add(7) |> Date.to_iso8601(),
          kal: 1,
          symbol: "Koffer"
        }
      ])
      |> Enum.sort_by(& &1.start)

    %{kalender: kalender, termine: termine}
  end

  # Ende eine Stunde nach dem Beginn (im Beispiel bleibt alles am selben Tag)
  defp ende(<<h::binary-size(2), ":", m::binary-size(2)>>) do
    h = min(String.to_integer(h) + 1, 23)
    String.pad_leading(Integer.to_string(h), 2, "0") <> ":" <> m
  end
end
