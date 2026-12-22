defmodule FamilyHub.Repo.Migrations.Schaltart do
  use Ecto.Migration

  def change do
    alter table(:displays) do
      # "cec": Fernseher über das HDMI-Kabel schalten und Bildsignal; "signal": nur Bildsignal
      add :schaltart, :string, null: false, default: "cec"
    end
  end
end
