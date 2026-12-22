import Config

# Bewusst nur Port und Datenordner. Alles andere wird im Backend eingerichtet.
if config_env() == :prod do
  config :family_hub, daten: System.get_env("DATEN", "/data")

  config :family_hub, FamilyHubWeb.Endpoint,
    http: [ip: {0, 0, 0, 0}, port: String.to_integer(System.get_env("PORT", "8090"))]
end
