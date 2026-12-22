defmodule FamilyHub.Repo.Migrations.Grundlage do
  use Ecto.Migration

  def change do
    create table(:benutzer) do
      add :name, :string, null: false
      add :passwort_hash, :string, null: false
      timestamps(type: :utc_datetime)
    end

    create unique_index(:benutzer, [:name])

    create table(:einstellungen, primary_key: false) do
      add :name, :string, primary_key: true
      add :wert, :string, null: false
    end

    create table(:displays) do
      add :name, :string, null: false
      add :schluessel_hash, :binary, null: false
      add :drehung, :integer, null: false, default: 90
      add :layout, :string, null: false, default: "uhr"
      add :zuletzt, :utc_datetime
      timestamps(type: :utc_datetime)
    end

    create unique_index(:displays, [:schluessel_hash])
  end
end
