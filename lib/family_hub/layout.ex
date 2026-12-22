defmodule FamilyHub.Layout do
  @moduledoc """
  Layouts: welche Module wo auf dem Bildschirm stehen. Raster 36 × 64 Felder zu je 30 Pixel.

  Mit Zeitfenster hat ein Layout in dieser Zeit Vorrang, ohne gilt es immer.
  """
  use Ecto.Schema
  import Ecto.{Changeset, Query}
  alias FamilyHub.{Modul, Repo}

  @breite 36
  @hoehe 64
  @hoechstens 60
  @stil %{
    "groesse" => 100,
    "farbe" => "#ffffff",
    "flaeche" => "#000000",
    "deckkraft" => 0,
    "ausrichtung" => "left"
  }

  schema "layouts" do
    field :name, :string
    field :von, :string, default: ""
    field :bis, :string, default: ""
    field :module, {:array, :map}, default: []
    timestamps(type: :utc_datetime)
  end

  def liste, do: Repo.all(from l in __MODULE__, order_by: l.id)
  def hole(id), do: Repo.get(__MODULE__, id)
  def standard_stil, do: @stil

  def anlegen(name), do: %__MODULE__{} |> eigenschaften(%{"name" => name}) |> Repo.insert() |> gemeldet()

  def kopieren(l) do
    Repo.insert!(%__MODULE__{name: String.slice("#{l.name} Kopie", 0, 40), von: l.von, bis: l.bis, module: l.module})
    |> then(&gemeldet({:ok, &1}))
  end

  def aendern(l, p), do: l |> eigenschaften(p) |> Repo.update() |> gemeldet()

  def module_speichern(l, module),
    do: l |> change(module: bereinigen(module)) |> Repo.update() |> gemeldet()

  @doc "Das letzte Layout bleibt immer erhalten."
  def loeschen(l) do
    if Repo.aggregate(__MODULE__, :count) > 1,
      do: l |> Repo.delete() |> gemeldet(),
      else: {:error, :letztes}
  end

  defp gemeldet({:ok, _} = e) do
    FamilyHub.Displays.alle_neu_zeichnen()
    FamilyHub.Displays.melden()
    e
  end

  defp gemeldet(fehler), do: fehler

  defp eigenschaften(l, p) do
    l
    |> cast(p, [:name, :von, :bis], empty_values: [])
    |> update_change(:name, &String.trim/1)
    |> validate_length(:name, min: 1, max: 40)
    |> validate_format(:von, ~r/^(([01]\d|2[0-3]):[0-5]\d)?$/)
    |> validate_format(:bis, ~r/^(([01]\d|2[0-3]):[0-5]\d)?$/)
  end

  @doc "Das Layout, das jetzt gilt. `wahl` ist \"auto\" oder die Nummer eines festen Layouts."
  def fuer(wahl, %Time{} = jetzt) do
    alle = liste()
    uhr = Calendar.strftime(jetzt, "%H:%M")

    Enum.find(alle, &(to_string(&1.id) == wahl)) ||
      Enum.find(alle, &(fenster?(&1) and im_fenster?(&1, uhr))) ||
      Enum.find(alle, &(not fenster?(&1))) ||
      hd(alle)
  end

  defp fenster?(l), do: l.von != "" and l.bis != "" and l.von != l.bis
  defp im_fenster?(l, u), do: zwischen?(l.von, l.bis, u)

  @doc "Liegt die Uhrzeit im Zeitraum? Geht auch über Mitternacht."
  def zwischen?(von, bis, uhr) when von < bis, do: uhr >= von and uhr < bis
  def zwischen?(von, bis, uhr) when von > bis, do: uhr >= von or uhr < bis
  def zwischen?(_, _, _), do: false

  @doc "Übernimmt nur Bekanntes und Gültiges, egal was der Browser schickt."
  def bereinigen(module) when is_list(module) do
    module
    |> Enum.take(@hoechstens)
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {m, i} ->
      with %{"modul" => schluessel} <- m, modul when modul != nil <- Modul.hole(schluessel) do
        {mb, mh} = modul.steckbrief().mindest
        b = ganz(m["b"], mb, mb, @breite)
        h = ganz(m["h"], mh, mh, @hoehe)

        [
          %{
            "id" => "m#{i}",
            "modul" => schluessel,
            "b" => b,
            "h" => h,
            "x" => ganz(m["x"], 0, 0, @breite - b),
            "y" => ganz(m["y"], 0, 0, @hoehe - h),
            "zu" => m["zu"] == true,
            "einstellungen" => Modul.einstellungen(modul, karte(m["einstellungen"])),
            "stil" => stil(karte(m["stil"]))
          }
        ]
      else
        _ -> []
      end
    end)
  end

  def bereinigen(_), do: []

  defp karte(%{} = k), do: k
  defp karte(_), do: %{}

  defp ganz(w, _, min, max) when is_integer(w), do: w |> max(min) |> min(max)
  defp ganz(_, sonst, _, _), do: sonst

  defp stil(s) do
    %{
      "groesse" => ganz(s["groesse"], 100, 50, 400),
      "farbe" => farbe(s["farbe"], "#ffffff"),
      "flaeche" => farbe(s["flaeche"], "#000000"),
      "deckkraft" => ganz(s["deckkraft"], 0, 0, 90),
      "ausrichtung" => if(s["ausrichtung"] in ~w(left center right), do: s["ausrichtung"], else: "left")
    }
  end

  defp farbe(f, sonst), do: if(is_binary(f) and f =~ ~r/^#[0-9a-fA-F]{6}$/, do: f, else: sonst)
end
