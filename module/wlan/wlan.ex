defmodule FamilyHub.Modul.Wlan do
  @moduledoc "QR-Code zum Verbinden mit dem Gäste-WLAN."
  use FamilyHub.Modul

  # Ecken der drei Suchmuster im Beispielcode
  @ecken [{0, 0}, {14, 0}, {0, 14}]

  @impl true
  def steckbrief do
    %{
      schluessel: "wlan",
      name: "Gäste-WLAN",
      beschreibung: "QR-Code zum Verbinden",
      version: 1,
      groesse: {6, 7},
      mindest: {4, 5}
    }
  end

  @impl true
  def einstellungen do
    [
      %{name: :titel, titel: "Beschriftung", typ: :text, max: 40, standard: "Gäste-WLAN"},
      %{name: :name, titel: "Netzname anzeigen", typ: :ja_nein, standard: false}
    ]
  end

  @impl true
  def datenbedarf, do: :wlan

  # Kleines 21x21-Muster mit drei Suchecken. Kein echter QR-Code.
  @impl true
  def beispiel do
    %{
      name: "Gastnetz",
      qr: for(y <- 0..20, do: for(x <- 0..20, into: "", do: if(punkt?(x, y), do: "1", else: "0")))
    }
  end

  defp punkt?(x, y) do
    case Enum.find(@ecken, fn {a, b} -> x >= a - 1 and x <= a + 7 and y >= b - 1 and y <= b + 7 end) do
      {a, b} -> ecke?(x - a, y - b)
      nil -> rem(x * 7 + y * 13 + x * y, 3) == 0
    end
  end

  defp ecke?(dx, dy) when dx in 0..6 and dy in 0..6,
    do: dx in [0, 6] or dy in [0, 6] or (dx in 2..4 and dy in 2..4)

  defp ecke?(_, _), do: false
end
