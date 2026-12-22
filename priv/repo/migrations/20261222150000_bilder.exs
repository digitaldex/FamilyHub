defmodule FamilyHub.Repo.Migrations.Bilder do
  use Ecto.Migration

  def change do
    create table(:bilder) do
      add :schluessel, :string, null: false
      add :name, :string, null: false
      add :art, :string, null: false
      add :zeit, :string, null: false, default: "Immer"
      add :an, :boolean, null: false, default: true
      timestamps(type: :utc_datetime)
    end

    create unique_index(:bilder, [:schluessel])
  end
end
