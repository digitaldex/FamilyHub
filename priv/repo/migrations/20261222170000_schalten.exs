defmodule FamilyHub.Repo.Migrations.Schalten do
  use Ecto.Migration

  def change do
    alter table(:displays) do
      add :mqtt_an, :boolean, null: false, default: false
      add :thema, :string, null: false, default: ""
      add :wert_an, :string, null: false, default: "1"
      add :wert_aus, :string, null: false, default: "0"
      add :verzoegerung, :integer, null: false, default: 0
      add :nach_start, :string, null: false, default: "an"
      add :ruhe, :boolean, null: false, default: false
      add :ruhe_von, :string, null: false, default: "23:00"
      add :ruhe_bis, :string, null: false, default: "06:00"
      # zuletzt gewünschter Zustand, für „nach Neustart: letzter Zustand“
      add :gewollt, :boolean, null: false, default: true
    end
  end
end
