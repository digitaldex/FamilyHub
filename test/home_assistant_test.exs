defmodule FamilyHub.HomeAssistantTest do
  use FamilyHub.Fall
  alias FamilyHub.{Daten, Displays, HomeAssistant, Layout, Quellen, Sicherung, Zugang}

  # Ein kleines Home Assistant: Zustände je Entität, Schlüssel "gut"
  defp ha(zustaende) do
    Req.Test.stub(Quellen, fn c ->
      case {get_req_header(c, "authorization"), c.request_path} do
        {["Bearer gut"], "/api/"} -> Req.Test.json(c, %{message: "API running."})
        {["Bearer gut"], "/api/states"} -> Req.Test.json(c, for({id, {s, e, n}} <- zustaende, do: %{entity_id: id, state: s, attributes: %{unit_of_measurement: e, friendly_name: n}}))
        {["Bearer gut"], "/api/states/" <> id} ->
          case zustaende[id] do
            nil -> Plug.Conn.send_resp(c, 404, "{}")
            {s, e, _} -> Req.Test.json(c, %{entity_id: id, state: s, attributes: %{unit_of_measurement: e}})
          end
        _ -> Plug.Conn.send_resp(c, 401, "")
      end
    end)
  end

  @haus %{"sensor.haus_leistung" => {"432.4", "W", "Haus Leistung"}, "sensor.aussen_temperatur" => {"6.4", "°C", "Außentemperatur"}, "light.flur" => {"on", nil, "Flur"}}

  setup do
    Req.Test.set_req_test_to_shared()
    ha(@haus)
    :ok
  end

  defp lauschen(d), do: Phoenix.PubSub.subscribe(FamilyHub.PubSub, "display:#{d.id}")
  defp lesen, do: (send(HomeAssistant, :takt); :sys.get_state(HomeAssistant))

  test "einrichten, suchen und auswählen in der Oberfläche", %{conn: conn} do
    {:ok, lv, _} = conn |> angemeldet() |> live("/quellen")
    lv |> form("#ha-verbinden", %{url: "ha.local:8123", token: "schlecht"}) |> render_submit()
    assert render_async(lv) =~ "lehnt den Zugangsschlüssel ab"
    refute HomeAssistant.eingerichtet?()

    lv |> form("#ha-verbinden", %{url: "ha.local:8123/", token: "gut"}) |> render_submit()
    html = render_async(lv)
    assert html =~ "verbunden mit http://ha.local:8123"
    refute Zugang.wert("homeassistant") =~ "\"gut\""

    lv |> form("#ha-suchen", %{text: "haus leist"}) |> render_submit()
    html = render_async(lv)
    assert html =~ "432.4 W"
    refute html =~ "light.flur"
    html = lv |> element("button.treffer", "Haus Leistung") |> render_click()
    assert html =~ "jetzt 432,4 W"
    assert [%{"symbol" => "Blitz", "id" => 1}] = HomeAssistant.werte()

    lv |> form("#wertform-1", %{name: "Verbrauch", stellen: "0", grenze: "2000,5"}) |> render_change()
    assert [%{"name" => "Verbrauch", "grenze" => 2000.5}] = HomeAssistant.werte()
    assert lv |> form("#wertform-1", %{grenze: "2000"}) |> render_change() =~ ~s(value="2000")
    lv |> form("#ha-suchen", %{text: "außen"}) |> render_submit()
    render_async(lv)
    lv |> element("button.treffer", "Außentemperatur") |> render_click()
    assert [_, %{"symbol" => "Thermometer", "stellen" => 1}] = HomeAssistant.werte()
    lv |> element("#wert-2 button", "Entfernen") |> render_click()
    lv |> element("#wert-1 button", "Entfernen") |> render_click()
    assert HomeAssistant.werte() == []
  end

  test "Displays bekommen nur die Messwerte, und nur wenn sie welche zeigen" do
    {:ok, mit, _} = Displays.anlegen("Mit")
    {:ok, ohne, _} = Displays.anlegen("Ohne")
    {:ok, l} = Layout.anlegen("Werte")
    Layout.module_speichern(l, [%{"modul" => "werte"}])
    {:ok, _} = Displays.aendern(mit, %{"layout" => "#{l.id}"})
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    :ok = HomeAssistant.wert_dazu("sensor.haus_leistung", "Haus")
    assert %{werte: %{werte: [%{wert: 432.4}]}} = Displays.stand(Displays.hole(mit.id)).daten
    refute is_map_key(Displays.stand(ohne).daten, :werte)

    lauschen(mit)
    lesen()
    refute_receive {:werte, _}, 50
    ha(Map.put(@haus, "sensor.haus_leistung", {"900", "W", "x"}))
    lesen()
    assert_receive {:werte, %{werte: [%{wert: 900.0}]}}
    refute_received :neu

    Phoenix.PubSub.unsubscribe(FamilyHub.PubSub, "display:#{mit.id}")
    lauschen(ohne)
    ha(Map.put(@haus, "sensor.haus_leistung", {"901", "W", "x"}))
    lesen()
    refute_receive {:werte, _}, 50
  end

  test "Ausfälle: Entität weg, Wert unbekannt, Server weg" do
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    for e <- ["sensor.haus_leistung", "sensor.gibtsnicht", "light.flur"], do: :ok = HomeAssistant.wert_dazu(e, e)
    assert [%{wert: 432.4}, %{wert: nil}, %{wert: "on"}] = Daten.hole(:werte).werte
    ha(Map.put(@haus, "sensor.haus_leistung", {"unavailable", "W", "x"}))
    lesen()
    # kurzer Aussetzer: Der letzte Wert bleibt stehen, erst nach zwei Minuten verschwindet er
    assert [%{wert: 432.4, einheit: "W"} | _] = Daten.hole(:werte).werte
    :sys.replace_state(HomeAssistant, fn s -> %{s | letzte: Map.new(s.letzte, fn {id, {w, e, z}} -> {id, {w, e, z - 121}} end)} end)
    lesen()
    assert [%{wert: nil} | _] = Daten.hole(:werte).werte
    alt = Daten.hole(:werte)
    Req.Test.stub(Quellen, &Req.Test.transport_error(&1, :econnrefused))
    lesen()
    assert {:fehler, "Home Assistant ist nicht erreichbar."} = HomeAssistant.lage()
    # alte Werte behalten ihre alte Uhrzeit, daran erkennt das Display, dass sie veraltet sind
    assert Daten.hole(:werte) == alt
    assert {:error, _} = HomeAssistant.wert_dazu("sensor.x/../../config", "böse")
  end

  test "Wettermodul: eigener Fühler" do
    {:ok, d, _} = Displays.anlegen("Küche")
    [l] = Layout.liste()
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    :ok = HomeAssistant.wert_dazu("sensor.aussen_temperatur", "Außen")
    Layout.module_speichern(l, [%{"modul" => "wetter"}])
    refute is_map_key(Displays.stand(d).daten, :werte)
    Layout.module_speichern(l, [%{"modul" => "wetter", "einstellungen" => %{"fuehler" => 1}}])
    assert %{messwerte: ["wetter"], daten: %{werte: %{werte: [%{id: 1, wert: 6.4}]}}} = Displays.stand(d)
  end

  test "Sicherung nimmt Home Assistant mit, ältere Sicherungen gehen weiter" do
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    :ok = HomeAssistant.wert_dazu("sensor.haus_leistung", "Haus")
    datei = Sicherung.erstellen("datei-passwort")
    HomeAssistant.trennen()
    refute HomeAssistant.eingerichtet?()
    assert Sicherung.einspielen(datei, "datei-passwort") == :ok
    assert %{"token" => "gut", "werte" => [%{"entity" => "sensor.haus_leistung"}]} = HomeAssistant.fuer_sicherung()
    assert HomeAssistant.lage() == :verbunden
    assert HomeAssistant.zurueckholen(nil) == :ok
  end

  @fuehler %{
    "binary_sensor.fenster_bad" => {"on", nil, "Fenster Bad"},
    "alarm_control_panel.haus" => {"disarmed", nil, "Alarm"},
    "sensor.spuelmaschine_leistung" => {"0.4", "W", "Spülmaschine Leistung"},
    "binary_sensor.klingel" => {"off", nil, "Klingel"}
  }

  test "Zustände: anlegen in der Oberfläche, Arten, unbekannt", %{conn: conn} do
    ha(@fuehler)
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    {:ok, lv, _} = conn |> angemeldet() |> live("/quellen")
    lv |> form("#ha-zsuchen", %{text: "e"}) |> render_submit()
    render_async(lv)
    for n <- ["Fenster Bad", "Alarm", "Spülmaschine Leistung", "Klingel"], do: lv |> element("button.treffer", n) |> render_click()

    assert [%{"art" => "Zustand", "symbol" => "Glocke"} = bad, %{"art" => "Alarmanlage", "symbol" => "Schild"}, %{"art" => "Gerät", "name" => "Spülmaschine fertig"}, %{"art" => "Zustand"}] =
             HomeAssistant.zustaende()

    html = lv |> form("#zustandform-#{bad["id"]}", %{name: "Bad", art: "Fenster", symbol: "Fenster"}) |> render_change()
    assert html =~ "jetzt offen"
    assert [%{name: "Bad", aktiv: true}, %{aktiv: false}, %{aktiv: false}, %{aktiv: false}] = Daten.hole(:werte).zustaende

    for {alarm, soll} <- [{"armed_night", true}, {"arming", false}, {"triggered", true}] do
      ha(Map.put(@fuehler, "alarm_control_panel.haus", {alarm, nil, "Alarm"}))
      lesen()
      assert Enum.at(Daten.hole(:werte).zustaende, 1).aktiv == soll
    end

    ha(Map.delete(@fuehler, "binary_sensor.fenster_bad"))
    :sys.replace_state(HomeAssistant, &%{&1 | letzte: %{}})
    lesen()
    assert [%{aktiv: nil} | _] = Daten.hole(:werte).zustaende
    lv |> element("#zustand-#{bad["id"]} button", "Entfernen") |> render_click()
    assert length(HomeAssistant.zustaende()) == 3
  end

  test "Vorschlag für Fenster lässt das Wort Fenster weg" do
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    :ok = HomeAssistant.zustand_dazu("binary_sensor.fenster_bad", "Fenster Bad", "", "window")
    :ok = HomeAssistant.zustand_dazu("sensor.waschkeller", "Waschkeller Power", "W", "power")
    assert [%{"name" => "Bad", "art" => "Fenster"}, %{"name" => "Waschmaschine fertig", "art" => "Gerät"}] = HomeAssistant.zustaende()
  end

  test "Gerät ist fertig nach 10 Minuten ohne Leistung, nicht in einer Programmpause" do
    lauf = fn verlauf -> Enum.reduce(verlauf, nil, fn {t, w}, l -> HomeAssistant.geraet(%{wert: w, einheit: "W"}, l, t) end) end
    an = [{-100, 0.4}, {0, 2000.0}, {60, 2000.0}]
    assert %{laeuft: true, fertig: nil} = lauf.(an)
    # kurz viel Leistung ist noch kein Programm
    assert %{laeuft: false} = lauf.([{0, 2000.0}, {30, 0.4}, {900, 0.4}])
    pause = an ++ [{100, 3.0}, {600, 3.0}, {620, 14.0}, {630, 3.0}]
    assert %{laeuft: true, fertig: nil} = lauf.(pause)
    # ein Aussetzer des Sensors ändert nichts
    assert %{laeuft: false, fertig: 1230} = lauf.(pause ++ [{700, nil}, {1230, 3.0}])
    assert %{laeuft: true, fertig: nil} = lauf.(pause ++ [{1230, 3.0}, {1300, 900.0}, {1360, 900.0}])
    assert %{laeuft: true} = HomeAssistant.geraet(%{wert: 2.0, einheit: "kW"}, %{viel: 0, wenig: nil, laeuft: false, fertig: nil}, 60)
  end

  test "Gerät mit eigenem Betriebszustand" do
    lauf = fn verlauf -> Enum.reduce(verlauf, nil, fn {t, w}, l -> HomeAssistant.geraet(%{wert: w, einheit: ""}, l, t) end) end
    # „ready“ gleich danach löscht die Meldung nicht, ein neuer Start schon
    fertig = [{0, "ready"}, {10, "run"}, {20, "pause"}, {30, nil}, {40, "run"}, {50, "finished"}, {110, "ready"}]
    assert %{laeuft: false, fertig: 50} = lauf.(fertig)
    assert %{laeuft: true, fertig: nil} = lauf.(fertig ++ [{200, "run"}])
    # abgebrochen, und nach einem Neustart keine alte Meldung von gestern
    assert %{laeuft: false, fertig: nil} = lauf.([{0, "run"}, {10, "aborting"}, {20, "ready"}, {30, "finished"}])
    assert %{fertig: nil} = lauf.([{0, "finished"}, {10, "finished"}])

    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    :ok = HomeAssistant.zustand_dazu("sensor.geschirrspuler_betriebszustand", "Geschirrspüler Betriebszustand", "", "enum")
    assert [%{"name" => "Spülmaschine fertig", "art" => "Gerät", "symbol" => "Spülmaschine"}] = HomeAssistant.zustaende()
  end

  test "„fertig“ steht höchstens zwei Stunden da" do
    ha(@fuehler)
    {:ok, _} = HomeAssistant.verbinden(%{"url" => "ha", "token" => "gut"})
    :ok = HomeAssistant.zustand_dazu("sensor.spuelmaschine_leistung", "Spülmaschine Leistung", "W", "power")
    [%{"id" => id}] = HomeAssistant.zustaende()
    vor = fn s -> :sys.replace_state(HomeAssistant, &put_in(&1.laeufe[id].fertig, System.monotonic_time(:second) - s)) end
    vor.(60)
    lesen()
    assert [%{aktiv: true}] = Daten.hole(:werte).zustaende
    vor.(7201)
    lesen()
    assert [%{aktiv: false}] = Daten.hole(:werte).zustaende
  end
end
