defmodule FamilyHub.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_typ, _args) do
    daten = Application.fetch_env!(:family_hub, :daten)
    File.mkdir_p!(daten)
    schluessel = FamilyHub.Schluessel.laden!(daten)

    ergaenzen(FamilyHubWeb.Endpoint,
      secret_key_base: FamilyHub.Schluessel.ableiten(schluessel, "sitzung")
    )

    ergaenzen(FamilyHub.Repo, database: Path.join(daten, "familyhub.db"))
    FamilyHub.Tresor.oeffnen(schluessel)
    FamilyHub.Laufzeit.anlegen()

    children = [
      FamilyHub.Repo,
      {Ecto.Migrator, repos: [FamilyHub.Repo]},
      {Phoenix.PubSub, name: FamilyHub.PubSub},
      {Registry, keys: :duplicate, name: FamilyHub.Verbindungen},
      FamilyHub.Kopplung,
      FamilyHub.Mqtt,
      FamilyHub.Schalter,
      FamilyHub.Takt,
      {Task.Supervisor, name: FamilyHub.Aufgaben},
      FamilyHub.Abruf,
      FamilyHub.HomeAssistant,
      FamilyHubWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: FamilyHub.Supervisor)
  end

  defp ergaenzen(modul, werte) do
    alt = Application.get_env(:family_hub, modul, [])
    Application.put_env(:family_hub, modul, Keyword.merge(alt, werte))
  end
end
