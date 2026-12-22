import Config

config :elixir, :time_zone_database, Tz.TimeZoneDatabase

config :family_hub,
  ecto_repos: [FamilyHub.Repo],
  daten: "data"

config :family_hub, FamilyHub.Repo, pool_size: 5

config :family_hub, FamilyHubWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  # Aufruf im Heimnetz per IP oder Name: erlaubt ist immer genau die aufgerufene Adresse
  check_origin: :conn,
  # Beim Stoppen Verbindungen nach 3 Sekunden schließen, sonst beendet Docker das Programm hart
  http: [ip: {0, 0, 0, 0}, port: 8090, thousand_island_options: [shutdown_timeout: 3_000]],
  server: true,
  pubsub_server: FamilyHub.PubSub,
  live_view: [signing_salt: "familyhub-lv"],
  render_errors: [formats: [html: FamilyHubWeb.Fehler, json: FamilyHubWeb.Fehler], layout: false]

config :phoenix, :json_library, Jason
config :phoenix, :filter_parameters, ["passwort", "wiederholung", "geheim", "token"]

if config_env() == :prod do
  config :logger, level: :info
end

if config_env() == :test do
  config :logger, level: :warning
  config :family_hub, daten: Path.join(System.tmp_dir!(), "familyhub-test")
  config :family_hub, FamilyHub.Repo, pool_size: 1
  config :family_hub, FamilyHubWeb.Endpoint, http: [ip: {127, 0, 0, 1}, port: 8091]
  # Tests gehen nie ins Internet
  config :family_hub, abrufen: false, abruf: [plug: {Req.Test, FamilyHub.Quellen}]
  config :argon2_elixir, t_cost: 1, m_cost: 8
end
