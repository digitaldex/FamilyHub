defmodule FamilyHubWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :family_hub

  @sitzung [
    store: :cookie,
    key: "_familyhub",
    signing_salt: "familyhub-s",
    encryption_salt: "familyhub-e",
    same_site: "Lax",
    http_only: true,
    max_age: 60 * 60 * 24 * 30
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @sitzung]],
    longpoll: false

  plug Plug.Static, at: "/", from: :family_hub, only_matching: ~w(redhat- backend. editor. logo.)
  plug Plug.Static, at: "/js/phoenix", from: {:phoenix, "priv/static"}, only: ~w(phoenix.min.js)

  plug Plug.Static,
    at: "/js/live_view",
    from: {:phoenix_live_view, "priv/static"},
    only: ~w(phoenix_live_view.min.js)

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]
  plug Plug.Parsers, parsers: [:urlencoded, :json], pass: ["*/*"], json_decoder: Jason
  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @sitzung
  plug FamilyHubWeb.Router
end
