defmodule FamilyHub.Laufzeit do
  @moduledoc "Kurzlebige Angaben im Arbeitsspeicher: Messwerte der Displays und Fehlversuche beim Anmelden."
  @tabelle :familyhub_laufzeit
  @versuche 5
  @sperre 300

  def anlegen, do: :ets.new(@tabelle, [:named_table, :public, :set])

  def werte_setzen(id, werte), do: :ets.insert(@tabelle, {{:werte, id}, werte})

  def werte(id) do
    case :ets.lookup(@tabelle, {:werte, id}) do
      [{_, werte}] -> werte
      [] -> nil
    end
  end

  def daten_setzen(art, daten), do: :ets.insert(@tabelle, {{:daten, art}, daten})

  def daten(art) do
    case :ets.lookup(@tabelle, {:daten, art}) do
      [{_, daten}] -> daten
      [] -> nil
    end
  end

  @doc "Nach 5 Fehlversuchen ist die Anmeldung von dieser Adresse aus 5 Minuten gesperrt."
  def gesperrt?(ip) do
    case :ets.lookup(@tabelle, {:fehl, ip}) do
      [{_, anzahl, zeit}] -> anzahl >= @versuche and jetzt() - zeit < @sperre
      [] -> false
    end
  end

  def fehlversuch(ip) do
    anzahl =
      case :ets.lookup(@tabelle, {:fehl, ip}) do
        [{_, n, zeit}] -> if jetzt() - zeit < @sperre, do: n + 1, else: 1
        [] -> 1
      end

    :ets.insert(@tabelle, {{:fehl, ip}, anzahl, jetzt()})
  end

  def erfolg(ip), do: :ets.delete(@tabelle, {:fehl, ip})

  defp jetzt, do: System.monotonic_time(:second)
end
