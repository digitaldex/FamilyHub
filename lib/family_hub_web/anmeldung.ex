defmodule FamilyHubWeb.Anmeldung do
  @moduledoc "Lässt nur Angemeldete ins Backend, für normale Seiten und für LiveView."
  import Plug.Conn
  alias FamilyHub.Zugang

  def nur_angemeldet(conn, _) do
    if Zugang.aus_sitzung(get_session(conn)) do
      conn
    else
      ziel = if Zugang.eingerichtet?(), do: "/anmelden", else: "/einrichtung"
      conn |> Phoenix.Controller.redirect(to: ziel) |> halt()
    end
  end

  def on_mount(:default, _params, session, socket) do
    case Zugang.aus_sitzung(session) do
      nil -> {:halt, Phoenix.LiveView.redirect(socket, to: "/anmelden")}
      b -> {:cont, Phoenix.Component.assign(socket, benutzer: b)}
    end
  end
end
