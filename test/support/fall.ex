defmodule FamilyHub.Fall do
  @moduledoc "Gemeinsame Vorbereitung: leere Datenbank vor jedem Test, deshalb nie gleichzeitig."
  use ExUnit.CaseTemplate
  alias FamilyHub.{Displays, Repo, Zugang}

  using do
    quote do
      import Plug.Conn
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest
      import FamilyHub.Fall
      @endpoint FamilyHubWeb.Endpoint
    end
  end

  setup do
    for t <- [FamilyHub.Quellen.Quelle, Displays.Display,Zugang.Benutzer, Zugang.Einstellung], do: Repo.delete_all(t)
    Repo.delete_all(FamilyHub.Layout)
    Repo.insert!(%FamilyHub.Layout{name: "Alltag", module: FamilyHub.Layout.bereinigen([%{"modul" => "uhr"}])})
    :ets.delete_all_objects(:familyhub_laufzeit)
    :sys.replace_state(FamilyHub.Kopplung, fn _ -> %{} end)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end

  @zugang %{
    "name" => "anna",
    "passwort" => "ein-langes-wort",
    "wiederholung" => "ein-langes-wort",
    "sprache" => "de",
    "zeitzone" => "Europe/Berlin"
  }
  def zugang(mehr \\ %{}), do: Map.merge(@zugang, mehr)

  def angemeldet(conn) do
    {:ok, b} = Zugang.einrichten(zugang())
    Plug.Test.init_test_session(conn, Zugang.sitzung(b))
  end
end
