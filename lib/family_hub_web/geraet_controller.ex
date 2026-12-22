defmodule FamilyHubWeb.GeraetController do
  @moduledoc "Schnittstelle für die Raspberry Pis, siehe docs/architektur.md."
  use FamilyHubWeb, :controller
  alias FamilyHub.{Anzeige, Displays, Kopplung}

  def gesund(conn, _), do: json(conn, %{ok: true, version: System.get_env("VERSION", "lokal")})

  def datei(conn, %{"name" => name}) do
    case Anzeige.hole(name) do
      nil ->
        send_resp(conn, 404, "")

      d ->
        conn
        |> put_resp_header("content-type", d.typ)
        |> put_resp_header("cache-control", "no-cache")
        |> send_resp(200, d.inhalt)
    end
  end

  def koppeln(conn, _) do
    case Kopplung.anfordern() do
      {:ok, code, geheim} -> json(conn, %{code: code, geheim: geheim})
      :voll -> conn |> put_status(429) |> json(%{fehler: "Zu viele offene Codes"})
    end
  end

  def abholen(conn, %{"geheim" => g}) when is_binary(g) do
    case Kopplung.abholen(g) do
      {:ok, schluessel} -> json(conn, %{schluessel: schluessel})
      :warte -> conn |> put_status(202) |> json(%{warte: true})
      :unbekannt -> conn |> put_status(404) |> json(%{fehler: "Code abgelaufen"})
    end
  end

  def abholen(conn, _), do: conn |> put_status(400) |> json(%{fehler: "geheim fehlt"})

  def verbindung(conn, _) do
    with ["Bearer " <> schluessel] <- get_req_header(conn, "authorization"),
         %{} = d <- Displays.pruefen(schluessel) do
      try do
        conn
        |> WebSockAdapter.upgrade(FamilyHubWeb.GeraetSocket, d.id, timeout: 90_000)
        |> halt()
      rescue
        WebSockAdapter.UpgradeError -> send_resp(conn, 426, "WebSocket erwartet")
      end
    else
      _ -> send_resp(conn, 401, "")
    end
  end
end

defmodule FamilyHubWeb.GeraetSocket do
  @moduledoc "Die eine Verbindung je Gerät. Schickt den Bildschirminhalt, nimmt Lebenszeichen an."
  @behaviour WebSock
  alias FamilyHub.{Displays, Laufzeit}

  @impl true
  def init(id) do
    Phoenix.PubSub.subscribe(FamilyHub.PubSub, "display:#{id}")
    {:ok, _} = Registry.register(FamilyHub.Verbindungen, id, nil)
    Displays.gesehen(id)
    Displays.melden()
    senden(id)
  end

  @impl true
  def handle_in({text, [opcode: :text]}, id) do
    case Jason.decode(text) do
      {:ok, %{"typ" => "lebenszeichen"} = m} ->
        Laufzeit.werte_setzen(id, zahlen(m["werte"]))
        Displays.melden()
        {:push, {:text, ~s({"typ":"ok"})}, id}

      _ ->
        {:ok, id}
    end
  end

  def handle_in(_, id), do: {:ok, id}

  @impl true
  def handle_info(:neu, id), do: senden(id)
  # nur die Messwerte, nicht der ganze Bildschirm
  def handle_info({:werte, w}, id), do: {:push, {:text, Jason.encode!(%{typ: "werte", werte: w})}, id}
  def handle_info(:entfernt, id), do: {:stop, :normal, {4401, "entfernt"}, id}
  def handle_info(_, id), do: {:ok, id}

  @impl true
  def terminate(_grund, id) do
    Registry.unregister(FamilyHub.Verbindungen, id)
    Displays.gesehen(id)
    Displays.melden()
  end

  defp senden(id) do
    case Displays.hole(id) do
      nil -> {:stop, :normal, {4401, "entfernt"}, id}
      d -> {:push, {:text, Jason.encode!(%{typ: "stand", stand: Displays.stand(d)})}, id}
    end
  end

  # nur bekannte Messwerte und nur Zahlen übernehmen
  defp zahlen(%{} = w), do: for({k, v} <- w, k in ~w(last frei_mb swap_mb grad), is_number(v), into: %{}, do: {k, v})
  defp zahlen(_), do: %{}
end
