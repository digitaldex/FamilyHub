defmodule FamilyHub.ServerTest do
  use FamilyHub.Fall
  alias FamilyHub.{Displays, Kopplung, Schluessel, Zugang}

  describe "Schlüssel" do
    setup do
      o = Path.join(System.tmp_dir!(), "fh-#{System.unique_integer([:positive])}")
      File.mkdir_p!(o)
      on_exit(fn -> File.rm_rf!(o) end)
      {:ok, ordner: o}
    end

    test "wird einmal erzeugt, bleibt gleich und ist nur für den Besitzer lesbar", %{ordner: o} do
      a = Schluessel.laden!(o)
      assert a == Schluessel.laden!(o)
      assert Bitwise.band(File.stat!(Path.join(o, "schluessel")).mode, 0o777) == 0o600
    end

    test "eine beschädigte Datei wird nicht stillschweigend ersetzt", %{ordner: o} do
      File.write!(Path.join(o, "schluessel"), "kaputt")
      assert_raise RuntimeError, ~r/beschädigt/, fn -> Schluessel.laden!(o) end
    end
  end

  describe "Einrichtung und Anmeldung" do
    test "ohne Zugang führt alles zum Assistenten", %{conn: conn} do
      assert redirected_to(get(conn, "/")) == "/einrichtung"
      assert redirected_to(get(conn, "/anmelden")) == "/einrichtung"
      assert html_response(get(conn, "/einrichtung"), 200) =~ "Willkommen"
    end

    test "Assistent legt Zugang an, danach ist er zu", %{conn: conn} do
      c = post(conn, "/einrichtung", zugang())
      assert redirected_to(c) == "/"
      assert html_response(get(recycle(c), "/"), 200) =~ "Displays"
      assert redirected_to(get(conn, "/einrichtung")) == "/anmelden"
      assert redirected_to(post(conn, "/einrichtung", zugang(%{"name" => "fremd"}))) == "/anmelden"
      assert {:error, _} = Zugang.einrichten(zugang(%{"name" => "fremd"}))
    end

    test "Fehler werden erklärt", %{conn: conn} do
      for {p, text} <- [
            {%{"passwort" => "kurz"}, "10 Zeichen"},
            {%{"wiederholung" => "etwas anderes"}, "verschieden"},
            {%{"zeitzone" => "Mond/Krater"}, "Zeitzone"},
            {%{"name" => " "}, "Benutzernamen"}
          ] do
        assert html_response(post(conn, "/einrichtung", zugang(p)), 422) =~ text
      end

      refute Zugang.eingerichtet?()
    end

    test "Anmelden, falsches Passwort, Sperre nach 5 Versuchen", %{conn: conn} do
      {:ok, _} = Zugang.einrichten(zugang())
      falsch = %{"name" => "anna", "passwort" => "falsch"}
      richtig = %{"name" => "anna", "passwort" => "ein-langes-wort"}
      assert redirected_to(post(conn, "/anmelden", richtig)) == "/"
      for _ <- 1..5, do: assert(html_response(post(conn, "/anmelden", falsch), 401) =~ "stimmt nicht")
      assert html_response(post(conn, "/anmelden", richtig), 429) =~ "5 Minuten"
    end

    test "Eingaben werden als Text ausgegeben", %{conn: conn} do
      {:ok, _} = Zugang.einrichten(zugang())
      html = html_response(post(conn, "/anmelden", %{"name" => "<script>x", "passwort" => "y"}), 401)
      refute html =~ "<script>x"
    end

    test "Abmelden beendet die Sitzung", %{conn: conn} do
      c = conn |> angemeldet() |> post("/abmelden")
      assert redirected_to(get(recycle(c), "/")) == "/anmelden"
    end
  end

  describe "Passwort ändern" do
    test "alte Sitzungen enden, die eigene bleibt", %{conn: conn} do
      hier = angemeldet(conn)
      b = Zugang.aus_sitzung(get_session(hier))
      anderswo = Plug.Test.init_test_session(conn, Zugang.sitzung(b))
      p = %{"alt" => "falsch", "passwort" => "ganz-neues-wort", "wiederholung" => "ganz-neues-wort"}

      c = post(hier, "/passwort", p)
      assert Phoenix.Flash.get(c.assigns.flash, :error) =~ "stimmt nicht"
      c = post(hier, "/passwort", %{p | "alt" => "ein-langes-wort"})
      assert html_response(get(recycle(c), "/einstellungen"), 200) =~ "Passwort geändert"
      assert redirected_to(get(anderswo, "/")) == "/anmelden"
      assert {:ok, _} = Zugang.anmelden("anna", "ganz-neues-wort")
    end

    test "nur angemeldet", %{conn: conn} do
      assert redirected_to(post(conn, "/passwort", %{})) == "/einrichtung"
    end
  end

  describe "Display im Browser" do
    test "anlegen, öffnen, folgt Änderungen, endet beim Entfernen", %{conn: conn} do
      conn = angemeldet(conn)
      {:ok, lv, _} = live(conn, "/displays")
      assert lv |> form("#im-browser", %{name: "Testmonitor"}) |> render_submit() =~ "ist angelegt"
      [d] = Displays.liste()
      refute Displays.verbunden?(d.id)

      {:ok, tv, _} = live(conn, "/bildschirm/#{d.id}")
      hintergrund = "&quot;sprache&quot;:&quot;en&quot;"
      assert Displays.verbunden?(d.id)
      refute render(tv) =~ hintergrund
      Zugang.allgemein_speichern(%{"sprache" => "en", "zeitzone" => "Europe/Berlin"})
      assert render(tv) =~ hintergrund
      Displays.entfernen(d.id)
      assert_redirect(tv, "/")
    end

    test "nicht ohne Anmeldung, nicht mit falscher Nummer", %{conn: conn} do
      {:ok, d, _} = Displays.anlegen("Küche")
      assert redirected_to(get(conn, "/bildschirm/#{d.id}")) == "/einrichtung"
      conn = angemeldet(conn)
      for n <- ["999", "x"], do: assert(redirected_to(get(conn, "/bildschirm/#{n}")) == "/")
    end
  end

  describe "Koppeln" do
    test "Code eingeben, Schlüssel abholen", %{conn: conn} do
      %{"code" => code, "geheim" => geheim} = json_response(post(conn, "/geraet/koppeln"), 200)
      assert json_response(post(conn, "/geraet/abholen", %{geheim: geheim}), 202)

      {:ok, lv, _} = conn |> angemeldet() |> live("/displays")
      html = lv |> form("#koppeln", %{code: "000 00x", name: "Küche"}) |> render_submit()
      assert html =~ "unbekannt oder abgelaufen"
      html = lv |> form("#koppeln", %{code: code, name: "Küche"}) |> render_submit()
      assert html =~ "ist gekoppelt"

      %{"schluessel" => k} = json_response(post(conn, "/geraet/abholen", %{geheim: geheim}), 200)
      assert %{name: "Küche"} = Displays.pruefen(k)
      assert {:error, _} = Kopplung.bestaetigen(code, "Zweites")
    end

    test "fremdes Geheimnis bekommt nichts", %{conn: conn} do
      Kopplung.anfordern()
      assert json_response(post(conn, "/geraet/abholen", %{geheim: "x"}), 404)
      assert json_response(post(conn, "/geraet/abholen", %{}), 400)
    end

    test "höchstens 20 offene Codes" do
      for _ <- 1..20, do: assert({:ok, _, _} = Kopplung.anfordern())
      assert Kopplung.anfordern() == :voll
    end

    test "Verbindung nur mit gültigem Schlüssel", %{conn: conn} do
      assert response(get(conn, "/geraet/verbindung"), 401)
      c = put_req_header(conn, "authorization", "Bearer falsch")
      assert response(get(c, "/geraet/verbindung"), 401)
    end
  end

  describe "Displays" do
    test "ändern und entfernen erreicht das Gerät sofort", %{conn: conn} do
      {:ok, d, k} = Displays.anlegen("Küche")
      Phoenix.PubSub.subscribe(FamilyHub.PubSub, "display:#{d.id}")
      {:ok, lv, _} = conn |> angemeldet() |> live("/displays")

      lv |> form("#form-#{d.id}", %{layout: "auto", drehung: "270"}) |> render_change()
      assert_receive :neu
      assert %{layout: "auto", drehung: 270} = Displays.hole(d.id)

      lv |> element("button", "Entfernen") |> render_click()
      lv |> element("button", "Ja, entfernen") |> render_click()
      assert_receive :entfernt
      refute Displays.pruefen(k)
    end

    test "der Stand enthält kein Geheimnis und nur vorhandene Dateien", %{conn: conn} do
      {:ok, d, k} = Displays.anlegen("Küche")
      stand = Displays.stand(d)
      refute Jason.encode!(stand) =~ k
      refute Jason.encode!(stand) =~ "hash"
      for m <- stand.module, do: assert(is_map_key(stand.dateien, "kd-#{m["modul"]}.js"))
      for {n, _} <- stand.dateien, do: assert(response(get(conn, "/anzeige/#{n}"), 200))
      assert response(get(conn, "/anzeige/..%2Fschluessel"), 404)
    end

    test "Sprache und Zeitzone", %{conn: conn} do
      {:ok, lv, _} = conn |> angemeldet() |> live("/einstellungen")
      assert lv |> form("#allgemein", %{sprache: "en", zeitzone: "Quatsch"}) |> render_submit() =~ "unbekannt"
      assert lv |> form("#allgemein", %{sprache: "en", zeitzone: "Europe/London"}) |> render_submit() =~ "Gespeichert"
      assert Zugang.allgemein() == %{sprache: "en", zeitzone: "Europe/London"}
    end
  end
end
