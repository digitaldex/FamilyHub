defmodule FamilyHub.Repo.Migrations.Layouts do
  use Ecto.Migration

  def up do
    create table(:layouts) do
      add :name, :string, null: false
      add :von, :string, null: false, default: ""
      add :bis, :string, null: false, default: ""
      add :module, :text, null: false, default: "[]"
      timestamps(type: :utc_datetime)
    end

    uhr = ~s([{"id":"m1","modul":"uhr","x":1,"y":1,"b":17,"h":6}])

    execute "INSERT INTO layouts (name, module, inserted_at, updated_at) VALUES ('Alltag', '#{uhr}', datetime('now'), datetime('now'))"
    execute "UPDATE displays SET layout = 'auto'"
  end

  def down, do: drop(table(:layouts))
end
