defmodule FamilyHub.Modul do
  @moduledoc """
  Bauplan eines Anzeigemoduls (Anleitung: `docs/modul-schreiben.md`).

  Ein Modul ist ein Ordner unter `module/` mit
    * `<name>.ex`: Steckbrief, Einstellungen, Datenbedarf, Beispieldaten
    * `kd-<name>.js`: Web Component für die Darstellung
    * `<name>_test.exs`: Tests

  Dazu kommt ein Eintrag in der Liste `@module` unten. Mehr ist nicht nötig.

  Einstellungen sind Felder `%{name:, titel:, typ:, standard:}`. Typen: `:ja_nein`,
  `:zahl` (mit `min`, `max`, dazu `schritt` und `einheit` für den Regler), `:auswahl` (mit `werte`), `:text` und `:absatz` (mit `max`),
  `:kalender`, `:messwerte` und `:zustaende` (Liste von Nummern, `nil` = alle), `:messwert` (eine Nummer oder
  `nil`, Text dafür in `leer`). Module mit `:messwert` bekommen zusätzlich `werte`. Mit `wenn: %{feld: wert}` erscheint ein Feld im
  Editor nur, wenn ein anderes diesen Wert hat.
  """
  @callback steckbrief() :: map
  @callback einstellungen() :: [map]
  @callback datenbedarf() :: atom | nil
  @callback beispiel() :: term

  @module [
    FamilyHub.Modul.Uhr,
    FamilyHub.Modul.Kalender,
    FamilyHub.Modul.Wetter,
    FamilyHub.Modul.Nachrichten,
    FamilyHub.Modul.Wlan,
    FamilyHub.Modul.Text,
    FamilyHub.Modul.Werte,
    FamilyHub.Modul.Status
  ]

  defmacro __using__(_) do
    quote do
      @behaviour FamilyHub.Modul
      # nur zur Übersetzung nötig: die Web Component aus demselben Ordner fest einbauen
      @skript Path.join(
                __DIR__,
                "kd-" <> (__MODULE__ |> Module.split() |> List.last() |> String.downcase()) <> ".js"
              )
      @external_resource @skript
      @inhalt File.read!(@skript)
      def skript, do: @inhalt
    end
  end

  def alle, do: @module
  def hole(schluessel), do: Enum.find(@module, &(&1.steckbrief().schluessel == schluessel))

  @doc "Ergänzt Standardwerte und verwirft unbekannte oder ungültige Angaben."
  def einstellungen(modul, werte) do
    Map.new(modul.einstellungen(), fn feld ->
      name = Atom.to_string(feld.name)
      wert = Map.get(werte, name, feld.standard)
      {name, if(gueltig?(feld, wert), do: wert, else: feld.standard)}
    end)
  end

  @doc "Namen der Felder, in denen ein Modul einen einzelnen Messwert auswählt"
  def messwertfelder(modul), do: for(%{typ: :messwert, name: n} <- modul.einstellungen(), do: Atom.to_string(n))

  @doc "Beschreibung aller Module für den Editor. Er kennt kein Modul beim Namen."
  def katalog do
    for m <- @module do
      s = m.steckbrief()

      %{
        schluessel: s.schluessel,
        name: s.name,
        beschreibung: s.beschreibung,
        groesse: Tuple.to_list(s.groesse),
        mindest: Tuple.to_list(s.mindest),
        felder: m.einstellungen(),
        standard: einstellungen(m, %{})
      }
    end
  end

  defp gueltig?(%{typ: :ja_nein}, w), do: is_boolean(w)
  defp gueltig?(%{typ: :zahl} = f, w), do: is_integer(w) and w >= f.min and w <= f.max
  defp gueltig?(%{typ: :auswahl} = f, w), do: w in f.werte
  defp gueltig?(%{typ: t} = f, w) when t in [:text, :absatz], do: is_binary(w) and String.length(w) <= f.max
  defp gueltig?(%{typ: :messwert}, w), do: is_integer(w)
  # nil = alle, auch wenn der Standard etwas anderes ist
  defp gueltig?(%{typ: t}, nil) when t in [:kalender, :messwerte, :zustaende], do: true
  defp gueltig?(%{typ: t}, w) when t in [:kalender, :messwerte, :zustaende], do: is_list(w) and Enum.all?(w, &is_integer/1)
end
