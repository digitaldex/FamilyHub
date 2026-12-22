defmodule FamilyHubWeb.Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router
  import Plug.Conn
  import FamilyHubWeb.Anmeldung, only: [nur_angemeldet: 2]

  @csp "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; " <>
         "frame-ancestors 'none'; base-uri 'self'; form-action 'self'"

  pipeline :seite do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {FamilyHubWeb.Bausteine, :grund}
    plug :protect_from_forgery
    plug :put_secure_browser_headers, %{"content-security-policy" => @csp}
  end

  pipeline :geschuetzt do
    plug :nur_angemeldet
  end

  scope "/", FamilyHubWeb do
    pipe_through :seite
    get "/einrichtung", ZugangController, :einrichtung
    post "/einrichtung", ZugangController, :einrichten
    get "/anmelden", ZugangController, :anmelden
    post "/anmelden", ZugangController, :anmeldung
    post "/abmelden", ZugangController, :abmelden
  end

  scope "/", FamilyHubWeb do
    pipe_through [:seite, :geschuetzt]
    post "/passwort", ZugangController, :passwort
    post "/sicherung", ZugangController, :sicherung

    live_session :backend, on_mount: FamilyHubWeb.Anmeldung do
      live "/", EditorLive
      live "/quellen", QuellenLive
      live "/bilder", BilderLive
      live "/displays", DisplaysLive
      live "/einstellungen", EinstellungenLive
      live "/bildschirm/:id", BildschirmLive
    end
  end

  # Für die Geräte. Die Anzeigedateien enthalten nur Programmcode und Schriften.
  scope "/", FamilyHubWeb do
    get "/gesund", GeraetController, :gesund
    get "/anzeige/:name", GeraetController, :datei
    post "/geraet/koppeln", GeraetController, :koppeln
    post "/geraet/abholen", GeraetController, :abholen
    get "/geraet/verbindung", GeraetController, :verbindung
  end
end
