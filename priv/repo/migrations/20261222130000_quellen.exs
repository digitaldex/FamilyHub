defmodule FamilyHub.Repo.Migrations.Quellen do
  use Ecto.Migration

  def change do
    create table(:quellen) do
      add :art, :string, null: false
      add :anbieter, :string, null: false
      add :name, :string, null: false
      add :farbe, :string, null: false, default: "#4d97d1"
      add :an, :boolean, null: false, default: true
      add :offen, :text, null: false, default: "{}"
      # beide verschlüsselt: Link bzw. Passwort und der zuletzt geholte Inhalt
      add :geheim, :binary
      add :inhalt, :binary
      add :versucht, :utc_datetime
      add :zuletzt, :utc_datetime
      add :fehler, :string
      timestamps(type: :utc_datetime)
    end
  end
end
