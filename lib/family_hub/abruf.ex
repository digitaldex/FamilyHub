defmodule FamilyHub.Abruf do
  @moduledoc "Holt fällige Quellen im Hintergrund. Eine hängende Quelle hält die anderen nicht auf."
  use GenServer
  alias FamilyHub.{Quellen, Zugang}

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(_), do: {:ok, %{laufend: %{}, tag: nil}, {:continue, :start}}

  @impl true
  def handle_continue(:start, s) do
    # zuerst das Gespeicherte zeigen, dann Neues holen
    Quellen.alles_zusammenstellen()
    if Application.get_env(:family_hub, :abrufen, true), do: send(self(), :takt)
    {:noreply, %{s | tag: heute()}}
  end

  @impl true
  def handle_info(:takt, s) do
    Process.send_after(self(), :takt, 30_000)
    # neuer Tag: Der Zeitraum der Termine verschiebt sich
    if heute() != s.tag, do: Quellen.zusammenstellen("kalender")
    belegt = Map.values(s.laufend)

    neu =
      for q <- Quellen.faellig(), q.id not in belegt, into: %{} do
        t = Task.Supervisor.async_nolink(FamilyHub.Aufgaben, Quellen, :abrufen, [q])
        {t.ref, q.id}
      end

    {:noreply, %{s | laufend: Map.merge(s.laufend, neu), tag: heute()}}
  end

  def handle_info({ref, _}, s) when is_reference(ref) do
    Process.demonitor(ref, [:flush])
    {:noreply, %{s | laufend: Map.delete(s.laufend, ref)}}
  end

  def handle_info({:DOWN, ref, _, _, _}, s), do: {:noreply, %{s | laufend: Map.delete(s.laufend, ref)}}

  defp heute, do: Zugang.allgemein().zeitzone |> DateTime.now!() |> DateTime.to_date()
end
