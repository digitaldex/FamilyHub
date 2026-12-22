defmodule FamilyHub.Modul.Wetter do
  @moduledoc "Aktuelles Wetter und Vorhersage."
  use FamilyHub.Modul

  @impl true
  def steckbrief do
    %{
      schluessel: "wetter",
      name: "Wetter",
      beschreibung: "Aktuell und Vorhersage",
      version: 1,
      groesse: {18, 14},
      mindest: {6, 4}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :jetzt, titel: "Aktuelles Wetter", typ: :ja_nein, standard: true},
      %{name: :gefuehlt, titel: "Gefühlte Temperatur", typ: :ja_nein, standard: true},
      %{name: :ort, titel: "Ort anzeigen", typ: :ja_nein, standard: false},
      %{name: :tage, titel: "Vorhersagetage", typ: :zahl, min: 0, max: 7, standard: 5},
      %{name: :regen, titel: "Regenwahrscheinlichkeit", typ: :ja_nein, standard: true},
      %{name: :fuehler, titel: "Aktuelle Temperatur von", typ: :messwert, leer: "Wetterdienst", standard: nil}
    ]
  end

  @impl true
  def datenbedarf, do: :wetter

  @impl true
  def beispiel do
    heute = Date.utc_today()

    tage =
      [
        {6, 1, 88, "regen"},
        {5, 0, 20, "halb"},
        {1, -3, 75, "schnee"},
        {4, 0, 60, "regen"},
        {7, 2, 0, "sonne"},
        {8, 3, 10, "wolken"},
        {9, 3, 5, "sonne"}
      ]
      |> Enum.with_index()
      |> Enum.map(fn {{max, min, regen, bild}, i} ->
        %{datum: heute |> Date.add(i) |> Date.to_iso8601(), max: max, min: min, regen: regen, bild: bild}
      end)

    %{ort: "Berlin", jetzt: %{grad: 4, gefuehlt: 1, bild: "halb"}, tage: tage}
  end
end
