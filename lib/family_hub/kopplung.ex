defmodule FamilyHub.Kopplung do
  @moduledoc """
  Koppeln eines neuen Geräts: Es fordert einen Code an und zeigt ihn. Gibt man den Code im Backend
  ein, holt sich das Gerät mit seinem eigenen Geheimnis den Schlüssel ab. Codes gelten 10 Minuten.
  """
  use GenServer
  @dauer 600
  @hoechstens 20

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  def anfordern, do: GenServer.call(__MODULE__, :anfordern)
  def abholen(geheim), do: GenServer.call(__MODULE__, {:abholen, geheim})
  def bestaetigen(code, name), do: GenServer.call(__MODULE__, {:bestaetigen, code, name})

  @impl true
  def init(s), do: {:ok, s}

  @impl true
  def handle_call(anfrage, von, s) do
    grenze = jetzt() - @dauer
    bearbeiten(anfrage, von, Map.filter(s, fn {_, e} -> e.zeit > grenze end))
  end

  defp bearbeiten(:anfordern, _, s) when map_size(s) >= @hoechstens, do: {:reply, :voll, s}

  defp bearbeiten(:anfordern, _, s) do
    code = neuer_code(s)
    geheim = :crypto.strong_rand_bytes(24) |> Base.url_encode64(padding: false)
    {:reply, {:ok, code, geheim}, Map.put(s, code, %{geheim: geheim, zeit: jetzt(), schluessel: nil})}
  end

  defp bearbeiten({:abholen, geheim}, _, s) do
    antwort =
      case Enum.find(s, fn {_, e} -> Plug.Crypto.secure_compare(e.geheim, geheim) end) do
        nil -> :unbekannt
        {_, %{schluessel: nil}} -> :warte
        {_, %{schluessel: k}} -> {:ok, k}
      end

    {:reply, antwort, s}
  end

  defp bearbeiten({:bestaetigen, code, name}, _, s) do
    code = String.replace(code, ~r/\D/, "")

    case s do
      %{^code => %{schluessel: nil} = e} ->
        case FamilyHub.Displays.anlegen(name) do
          {:ok, d, k} -> {:reply, {:ok, d}, Map.put(s, code, %{e | schluessel: k})}
          {:error, cs} -> {:reply, {:error, cs.errors |> hd() |> elem(1) |> elem(0)}, s}
        end

      _ ->
        {:reply, {:error, "Dieser Code ist unbekannt oder abgelaufen."}, s}
    end
  end

  defp neuer_code(s) do
    code = :rand.uniform(1_000_000) - 1
    code = code |> Integer.to_string() |> String.pad_leading(6, "0")
    if is_map_key(s, code), do: neuer_code(s), else: code
  end

  defp jetzt, do: System.monotonic_time(:second)
end
