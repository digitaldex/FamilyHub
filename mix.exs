defmodule FamilyHub.MixProject do
  use Mix.Project

  def project do
    [
      app: :family_hub,
      version: "1.1.1",
      elixir: "~> 1.20",
      # Jedes Anzeigemodul liegt vollständig in seinem Ordner unter module/
      elixirc_paths: ["lib", "module"] ++ if(Mix.env() == :test, do: ["test/support"], else: []),
      test_paths: ["test", "module"],
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      releases: [family_hub: [include_executables_for: [:unix]]]
    ]
  end

  def application do
    [mod: {FamilyHub.Application, []}, extra_applications: [:logger, :runtime_tools, :crypto]]
  end

  defp deps do
    [
      {:phoenix, "~> 1.8.19"},
      {:phoenix_html, "~> 4.4"},
      {:phoenix_live_view, "~> 1.2.18"},
      {:bandit, "~> 1.16"},
      {:websock_adapter, "~> 0.5"},
      {:ecto_sql, "~> 3.15"},
      {:ecto_sqlite3, "~> 0.27"},
      {:tz, "~> 0.28"},
      {:argon2_elixir, "~> 5.0"},
      {:jason, "~> 1.4"},
      {:req, "~> 0.7"},
      {:saxy, "~> 1.7"},
      {:rrule, "~> 0.7"},
      {:eqrcode, "~> 0.3"},
      {:vix, "~> 0.46"},
      {:tortoise311, "~> 0.12"},
      {:lazy_html, "~> 0.1", only: :test}
    ]
  end
end
