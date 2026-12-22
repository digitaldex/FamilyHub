defmodule FamilyHub.Schalter do
  @moduledoc """
  Entscheidet je Display, ob der Bildschirm an oder aus ist: letzte Nachricht per MQTT,
  Ausschaltverzögerung und Nachtruhe. Ohne MQTT und ohne Nachtruhe ist er immer an.
  """
  use GenServer
  import Ecto.Query
  alias FamilyHub.{Displays, Layout, Mqtt, Repo}

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Ist der Bildschirm gerade an?"
  def an?(id) do
    case :ets.lookup(:familyhub_laufzeit, {:schirm, id}) do
      [{_, an}] -> an
      [] -> true
    end
  end

  @doc "Eine Nachricht vom Broker. Andere Werte als die eingestellten werden ignoriert."
  def nachricht(thema, wert), do: GenServer.cast(__MODULE__, {:nachricht, thema, String.trim(wert)})

  @doc "Sofort schalten, ohne Verzögerung (Knopf im Backend)"
  def schalten(id, an), do: GenServer.call(__MODULE__, {:schalten, id, an})

  @doc "Nach geänderten Einstellungen und jede Minute wegen der Nachtruhe"
  def pruefen, do: GenServer.call(__MODULE__, :pruefen)

  @impl true
  def init(_) do
    for d <- Displays.liste(), d.nach_start != "letzter", do: merken(d.id, d.nach_start == "an" or not d.mqtt_an)
    {:ok, alle(%{})}
  end

  @impl true
  def handle_call({:schalten, id, an}, _, s) do
    merken(id, an)
    {:reply, :ok, s |> abbrechen(id) |> alle()}
  end

  def handle_call(:pruefen, _, s), do: {:reply, :ok, alle(s)}

  @impl true
  def handle_cast({:nachricht, thema, wert}, s) do
    s =
      for d <- Displays.liste(), d.mqtt_an and d.thema == thema, reduce: s do
        s ->
          cond do
            wert == d.wert_an ->
              merken(d.id, true)
              abbrechen(s, d.id)

            wert == d.wert_aus and d.verzoegerung > 0 and d.gewollt ->
              # Läuft die Frist schon, gilt weiter die erste
              Map.put_new_lazy(s, d.id, fn -> Process.send_after(self(), {:aus, d.id}, d.verzoegerung * 60_000) end)

            wert == d.wert_aus ->
              merken(d.id, false)
              s

            true ->
              s
          end
      end

    {:noreply, alle(s)}
  end

  @impl true
  def handle_info({:aus, id}, s) do
    # Eine abgebrochene Frist kann schon im Postfach liegen
    if is_map_key(s, id), do: merken(id, false)
    {:noreply, s |> Map.delete(id) |> alle()}
  end

  defp abbrechen(s, id) do
    {frist, s} = Map.pop(s, id)
    if frist, do: Process.cancel_timer(frist)
    s
  end

  defp merken(id, an), do: Repo.update_all(from(d in Displays.Display, where: d.id == ^id), set: [gewollt: an])

  # Neuen Zustand aller Displays ausrechnen und nur Änderungen weitergeben
  defp alle(s) do
    uhr = Displays.ortszeit() |> Calendar.strftime("%H:%M")

    for d <- Displays.liste() do
      an = (d.gewollt or not d.mqtt_an) and not (d.ruhe and Layout.zwischen?(d.ruhe_von, d.ruhe_bis, uhr))
      vorher = :ets.lookup(:familyhub_laufzeit, {:schirm, d.id})

      if vorher != [{{:schirm, d.id}, an}] do
        :ets.insert(:familyhub_laufzeit, {{:schirm, d.id}, an})
        Displays.neu_zeichnen(d.id)
        Displays.melden()
        Mqtt.zustand(d, an)
      end
    end

    s
  end
end
