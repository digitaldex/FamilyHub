defmodule FamilyHubWeb.EditorLive do
  @moduledoc """
  Editor. Das Verschieben und Einstellen passiert im Browser (`editor.js`), gespeichert und geprüft
  wird hier. Welche Module es gibt und was man an ihnen einstellt, kommt aus dem Katalog.
  """
  use FamilyHubWeb, :live
  alias FamilyHub.{Daten, Displays, Layout, Modul, Zugang}

  @impl true
  def mount(_, _, socket) do
    if connected?(socket), do: Displays.abonnieren()
    {:ok, assign(socket, seite: :editor, voll: true, start: Jason.encode!(start())), temporary_assigns: [start: nil]}
  end

  @impl true
  def handle_event("speichern", %{"layouts" => liste}, socket) when is_list(liste) do
    for %{"id" => id, "module" => m} when is_integer(id) <- liste, l = Layout.hole(id), do: Layout.module_speichern(l, m)
    {:reply, %{layouts: layouts()}, socket}
  end

  @impl true
  # neue Termine, Meldungen usw. sofort auch im Editor zeigen
  def handle_info(:daten, socket), do: {:noreply, push_event(socket, "daten", %{daten: Daten.mit_beispielen()})}
  def handle_info({:werte, w}, socket), do: {:noreply, push_event(socket, "werte", w)}
  def handle_info(_, socket), do: {:noreply, socket}

  defp start do
    Zugang.allgemein()
    |> Map.merge(Displays.hintergrund())
    |> Map.merge(%{
      bedarf: Displays.bedarf(),
      messwerte: Displays.messwerte(),
      werteliste: for(w <- FamilyHub.HomeAssistant.werte(), do: %{id: w["id"], name: w["name"]}),
      zustandliste: for(z <- FamilyHub.HomeAssistant.zustaende(), do: %{id: z["id"], name: z["name"]}),
      daten: Daten.mit_beispielen(),
      katalog: Modul.katalog(),
      stil: Layout.standard_stil(),
      kalender: for(q <- FamilyHub.Quellen.liste("kalender"), q.an, do: %{id: q.id, name: q.name, farbe: q.farbe}),
      layouts: layouts()
    })
  end

  defp layouts, do: for(l <- Layout.liste(), do: %{id: l.id, name: l.name, module: Layout.bereinigen(l.module)})

  @impl true
  def render(assigns) do
    ~H"""
    <div id="editor" phx-hook="Editor" phx-update="ignore" data-start={@start}></div>
    """
  end
end
