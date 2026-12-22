defmodule FamilyHub.Takt do
  @moduledoc "Schaut jede Minute, ob nach Uhrzeit ein anderes Layout oder ein anderes Bild gilt."
  use GenServer
  alias FamilyHub.Displays

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(_) do
    FamilyHub.Bilder.mitgelieferte_eintragen()
    warten()
    {:ok, nil}
  end

  @impl true
  def handle_info(:minute, alt) do
    warten()
    FamilyHub.Schalter.pruefen()
    bild =Displays.ortszeit() |> FamilyHub.Bilder.aktuell() |> elem(0)
    neu = Map.new(Displays.liste(), &{&1.id, {bild, Displays.layout(&1).id}})
    for {id, l} <- neu, alt != nil, Map.get(alt, id, l) != l, do: Displays.neu_zeichnen(id)
    {:noreply, neu}
  end

  # kurz nach dem Minutenwechsel
  defp warten, do: Process.send_after(self(), :minute, 60_050 - rem(System.os_time(:millisecond), 60_000))
end
