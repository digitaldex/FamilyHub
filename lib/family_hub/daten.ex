defmodule FamilyHub.Daten do
  @moduledoc """
  Die Daten für die Module, je Art genau einmal für alle Module und Displays. Module rufen nie
  selbst etwas ab. `nil` heißt: Für diese Art ist noch keine Quelle eingerichtet.
  """
  alias FamilyHub.{Displays, Laufzeit, Modul}

  def hole(art), do: Laufzeit.daten(art)

  @doc "Neue Daten bekanntgeben. Gezeichnet wird nur, wenn sich etwas geändert hat."
  def setzen(art, daten) do
    if hole(art) != daten do
      Laufzeit.daten_setzen(art, daten)
      Displays.alle_neu_zeichnen()
      Phoenix.PubSub.broadcast(FamilyHub.PubSub, "displays", :daten)
    end

    :ok
  end

  @doc "Alle Arten, die diese Module brauchen"
  def fuer(module) do
    arten = Enum.map(module, &Modul.hole(&1["modul"]).datenbedarf())
    sammeln(if braucht_werte?(module), do: [:werte | arten], else: arten)
  end

  @doc "Zeigt eins dieser Module Messwerte aus Home Assistant?"
  def braucht_werte?(module) do
    Enum.any?(module, fn m ->
      modul = Modul.hole(m["modul"])
      not m["zu"] and (modul.datenbedarf() == :werte or Enum.any?(Modul.messwertfelder(modul), &(m["einstellungen"][&1] != nil)))
    end)
  end

  @doc "Für den Editor: echte Daten, sonst die Beispiele der Module"
  def mit_beispielen do
    for m <- Modul.alle(), art = m.datenbedarf(), into: %{}, do: {art, hole(art) || m.beispiel()}
  end

  defp sammeln(arten), do: for(a <- Enum.uniq(arten), a, into: %{}, do: {a, hole(a)})
end
