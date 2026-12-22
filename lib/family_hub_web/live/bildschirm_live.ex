defmodule FamilyHubWeb.BildschirmLive do
  @moduledoc """
  Ein Display im Browser, ohne Raspberry Pi. Zeichnet mit denselben Modulen wie der Fernseher und
  folgt Änderungen im Backend sofort. Nur für Angemeldete.
  """
  use Phoenix.LiveView
  alias FamilyHub.Displays

  @impl true
  def mount(%{"id" => id}, _, socket) do
    with {id, ""} <- Integer.parse(id), %{} = d <- Displays.hole(id) do
      if connected?(socket) do
        # damit terminate/2 beim Schließen des Fensters läuft
        Process.flag(:trap_exit, true)
        Phoenix.PubSub.subscribe(FamilyHub.PubSub, "display:#{id}")
        {:ok, _} = Registry.register(FamilyHub.Verbindungen, id, :browser)
        Displays.gesehen(id)
        Displays.melden()
      end

      {:ok, zeigen(assign(socket, id: id), d)}
    else
      _ -> {:ok, redirect(socket, to: "/")}
    end
  end

  @impl true
  def handle_info(:neu, socket) do
    case Displays.hole(socket.assigns.id) do
      nil -> {:noreply, redirect(socket, to: "/")}
      d -> {:noreply, zeigen(socket, d)}
    end
  end

  def handle_info({:werte, w}, socket), do: {:noreply, push_event(socket, "werte", w)}
  def handle_info(:entfernt, socket), do: {:noreply, redirect(socket, to: "/")}
  def handle_info(_, socket), do: {:noreply, socket}

  @impl true
  def terminate(_, %{assigns: %{id: id}}) do
    Registry.unregister(FamilyHub.Verbindungen, id)
    Displays.gesehen(id)
    Displays.melden()
  end

  def terminate(_, _), do: :ok

  defp zeigen(socket, d) do
    stand = d |> Displays.stand() |> Jason.encode!()
    assign(socket, stand: stand, name: d.name)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id="bildschirm" class="bildschirm" phx-hook="Bildschirm" data-stand={@stand}>
      <div id="bildschirm-buehne" class="buehne" phx-update="ignore"></div>
      <div id="bildschirm-leiste" class="leiste" phx-update="ignore">
        <a href="/">Zum Backend</a>
        <button type="button">Vollbild ein/aus</button>
      </div>
      <p id="bildschirm-hinweis" class="hinweis" phx-update="ignore" hidden>Keine Verbindung zum Server</p>
    </div>
    """
  end
end
