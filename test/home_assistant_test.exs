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
end
