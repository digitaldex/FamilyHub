defmodule FamilyHub.QuellenTest do
  use FamilyHub.Fall
  alias FamilyHub.{Daten, Displays, Quellen, Repo, Tresor}
  alias FamilyHub.Quellen.{Feed, Ics, Quelle, Wetter}

  @zone "Europe/Berlin"

  defp ics(evs) do
    "BEGIN:VCALENDAR\r\n" <>
      Enum.map_join(evs, &"BEGIN:VEVENT\r\n#{String.replace(&1, "\n", "\r\n")}\r\nEND:VEVENT\r\n") <> "END:VCALENDAR"
  end

  defp termine(evs, von, bis) do
    {:ok, l} = Ics.termine(ics(evs), von, bis, @zone)
    f = fn %Date{} = d -> Calendar.strftime(d, "%m-%d"); n -> Calendar.strftime(n, "%m-%d %H:%M") end
    l |> Enum.map(&{f.(&1.start), f.(&1.ende), &1.titel}) |> Enum.sort()
  end

  describe "Kalender" do
    test "Serie über die Zeitumstellung, Ausnahme und verschobener Termin" do
      assert termine(
               [
                 "UID:1\nDTSTART;TZID=Europe/Berlin:20261020T190000\nDTEND;TZID=Europe/Berlin:20261020T200000\nRRULE:FREQ=WEEKLY;UNTIL=20261103T180000Z\nEXDATE;TZID=Europe/Berlin:20261027T190000\nSUMMARY:Chor\\, Probe",
                 "UID:1\nRECURRENCE-ID;TZID=Europe/Berlin:20261103T190000\nDTSTART;TZID=Europe/Berlin:20261104T183000\nDTEND;TZID=Europe/Berlin:20261104T193000\nSUMMARY:Verlegt"
               ],
               ~D[2026-10-19],
               ~D[2026-12-01]
             ) == [{"10-20 19:00", "10-20 20:00", "Chor, Probe"}, {"11-04 18:30", "11-04 19:30", "Verlegt"}]
    end

    test "Anzahl, Dauer und Zeitumstellung" do
      assert termine(["UID:1\nDTSTART;TZID=Europe/Berlin:20261020T190000\nDURATION:PT1H30M\nRRULE:FREQ=WEEKLY;COUNT=3\nSUMMARY:x"], ~D[2026-10-19], ~D[2026-12-01]) ==
               [{"10-20 19:00", "10-20 20:30", "x"}, {"10-27 19:00", "10-27 20:30", "x"}, {"11-03 19:00", "11-03 20:30", "x"}]
    end

    test "Geburtstag seit 1980" do
      assert termine(["UID:g\nDTSTART;VALUE=DATE:19800312\nDTEND;VALUE=DATE:19800313\nRRULE:FREQ=YEARLY\nSUMMARY:Geb"], ~D[2027-03-01], ~D[2027-04-01]) ==
               [{"03-12", "03-13", "Geb"}]
    end

    test "UTC, Outlook-Zeitzone, umgebrochene Zeile, Absage" do
      assert termine(
               [
                 "UID:u\nDTSTART:20260701T100000Z\nDTEND:20260701T110000Z\nSUMMARY:utc",
                 "UID:o\nDTSTART;TZID=W. Europe Standard Time:20260702T100000\nSUMMARY:outlook\n  lang",
                 "UID:c\nDTSTART:20260703T100000Z\nSTATUS:CANCELLED\nSUMMARY:weg"
               ],
               ~D[2026-07-01],
               ~D[2026-08-01]
             ) == [{"07-01 12:00", "07-01 13:00", "utc"}, {"07-02 10:00", "07-02 10:00", "outlook lang"}]
    end

    test "laufender Termin, Erinnerung im Termin" do
      assert [{_, _, "lang"}, {"12-22 10:00", _, "alarm"}] =
               termine(
                 [
                   "UID:f\nDTSTART;VALUE=DATE:20261215\nDTEND;VALUE=DATE:20261224\nSUMMARY:lang",
                   "BEGIN:VALARM\nTRIGGER:-PT5M\nDESCRIPTION:q\nEND:VALARM\nUID:v\nDTSTART:20261222T100000\nSUMMARY:alarm"
                 ],
                 ~D[2026-12-20],
                 ~D[2026-12-31]
               )
    end

    test "ganztägige Serie mit Ausnahme, Enddatum zählt mit" do
      assert [{"12-01", _, _}, {"12-29", _, _}] =
               termine(["UID:d\nDTSTART;VALUE=DATE:20261201\nRRULE:FREQ=WEEKLY;BYDAY=TU;INTERVAL=2;UNTIL=20261229\nEXDATE;VALUE=DATE:20261215\nSUMMARY:M"], ~D[2026-12-01], ~D[2027-01-31])
    end
  end

  test "1236 Serienregeln stimmen mit dateutil überein" do
    falsch =
      for z <- File.stream!("test/daten/serienregeln.txt"), [art, start, regel, soll] = z |> String.trim() |> String.split("|"), soll != "" do
        soll = String.split(soll, ",")
        p = if art == "D", do: ";VALUE=DATE", else: ";TZID=#{@zone}"
        lies = fn <<j::binary-size(4), m::binary-size(2), t::binary-size(2), _::binary>> -> Date.from_iso8601!("#{j}-#{m}-#{t}") end
        {:ok, l} = Ics.termine(ics(["UID:1\nDTSTART#{p}:#{start}\nRRULE:#{regel}\nSUMMARY:x"]), lies.(start), Date.add(lies.(List.last(soll)), 1), @zone)
        f = if art == "D", do: "%Y%m%d", else: "%Y%m%dT%H%M%S"
        if Enum.map(l, &Calendar.strftime(&1.start, f)) != soll, do: {art, start, regel}
      end

    assert Enum.reject(falsch, &is_nil/1) == []
  end

  test "Kaputtes und Unsinniges reißt nichts mit" do
    import ExUnit.CaptureLog

    capture_log(fn ->
      assert [{_, _, "gut"}] =
               termine(
                 [
                   "UID:1\nDTSTART:20269999T100000Z\nSUMMARY:kaputt",
                   "UID:2\nDTSTART:20000101T000000Z\nRRULE:FREQ=SECONDLY\nSUMMARY:endlos",
                   "UID:3\nSUMMARY:ohne Datum",
                   "UID:4\nDTSTART:20260701T100000Z\nSUMMARY:gut"
                 ],
                 ~D[2026-07-01],
                 ~D[2026-07-03]
               )
    end)

    assert {:error, :kein_kalender} = Ics.termine("<html>Fehler</html>", ~D[2026-07-01], ~D[2026-07-03], @zone)
  end

  describe "Feeds" do
    test "RSS: Text statt HTML, richtige Zeit, Titel des Bildes zählt nicht" do
      {:ok, [a, b]} = "test/daten/feed-rss.xml" |> File.read!() |> Feed.lesen()
      assert %{titel: "Radweg: Stadt eröffnet neue Strecke & feiert", zeit: ~U[2026-12-22 05:10:00Z]} = a
      assert a.text =~ "»endlich«"
      assert %{titel: "Museum zeigt Funde aus der Römerzeit", text: "Kinder dürfen mitgraben.", zeit: ~U[2026-12-22 04:40:00Z]} = b
    end

    test "Atom, Latin-1 und Müll" do
      atom = ~s(<feed xmlns="http://www.w3.org/2005/Atom"><title>F</title><entry><title type="html">A &amp;amp; B</title><updated>2026-12-22T10:00:00+01:00</updated></entry></feed>)
      assert {:ok, [%{titel: "A & B", zeit: ~U[2026-12-22 09:00:00Z]}]} = Feed.lesen(atom)
      latin = ~s(<?xml version="1.0" encoding="ISO-8859-1"?><rss><channel><item><title>Grüße</title></item></channel></rss>)
      assert {:ok, [%{titel: "Grüße", zeit: nil}]} = latin |> :unicode.characters_to_binary(:utf8, :latin1) |> Feed.lesen()
      for m <- ["", "<html><body>x</body></html>", "kein xml"], do: assert({:error, _} = Feed.lesen(m))
    end
  end

  test "Wetter lesen" do
    json = ~s({"current":{"temperature_2m":1.9,"apparent_temperature":-1.4,"weather_code":0,"is_day":0},"daily":{"time":["2026-12-22"],"weather_code":[61],"temperature_2m_max":[5.1],"temperature_2m_min":[1.4],"precipitation_probability_max":[null]}})

    assert Wetter.lesen(json, "Berlin") ==
             {:ok, %{ort: "Berlin", jetzt: %{grad: 2, gefuehlt: -1, bild: "mond"}, tage: [%{datum: "2026-12-22", max: 5, min: 1, regen: nil, bild: "regen"}]}}

    assert {:error, _} = Wetter.lesen("<html>", "x")
  end

  test "Tresor erkennt verfälschte Daten" do
    <<v, rest::binary>> = zu = Tresor.zu("geheim")
    assert Tresor.auf(zu) == {:ok, "geheim"}
    assert Tresor.auf(<<v, rest::binary, 0>>) == :error
    assert Tresor.auf(nil) == :error
  end

  describe "in der Oberfläche" do
    defp antwort(status, text), do: Req.Test.stub(Quellen, &Plug.Conn.send_resp(&1, status, text))

    setup %{conn: conn} do
      Req.Test.set_req_test_to_shared()
      Displays.anlegen("Küche")
      {:ok, conn: angemeldet(conn)}
    end

    test "Kalender anlegen: Link verschlüsselt, nie wieder sichtbar, Termine da", %{conn: conn} do
      heute = DateTime.now!(@zone) |> DateTime.to_date() |> Date.to_iso8601(:basic)
      antwort(200, ics(["UID:1\nDTSTART;VALUE=DATE:#{heute}\nSUMMARY:Restabfall"]))
      {:ok, lv, _} = live(conn, "/quellen")
      lv |> form("#neu-kalender-0", %{name: "Abfall", link: "webcal://example.org/geheimer-link"}) |> render_submit()
      html = render_async(lv)
      assert html =~ "1 Termine"
      refute html =~ "geheimer-link"

      [q] = Quellen.liste("kalender")
      assert Tresor.auf(q.geheim) == {:ok, "https://example.org/geheimer-link"}
      refute inspect(q) =~ "geheimer-link"
      assert %{termine: [%{titel: "Restabfall", symbol: "Tonne", ganztag: true, kal: _}]} = Daten.hole(:termine)

      # Störung: Fehler sichtbar, alte Termine bleiben
      antwort(404, "")
      lv |> element("#quelle-#{q.id} button", "Verbindung testen") |> render_click()
      assert render_async(lv) =~ "Der Anbieter kennt ihn nicht"
      assert %{termine: [_]} = Daten.hole(:termine)

      lv |> element("#quelle-#{q.id} button", "Entfernen") |> render_click()
      lv |> element("#quelle-#{q.id} button", "Wirklich entfernen") |> render_click()
      assert Daten.hole(:termine) == nil
    end

    test "falsche Links werden erklärt und nicht gespeichert", %{conn: conn} do
      {:ok, lv, _} = live(conn, "/quellen")

      for {link, status, text, meldung} <- [
            {"quatsch", 200, "", "kein Link"},
            {"https://example.org/x", 200, "<html>Anmelden</html>", "liegt kein Kalender"},
            {"https://example.org/x", 403, "", "verweigert"},
            {"https://example.org/x", 500, "", "Fehler (500)"}
          ] do
        antwort(status, text)
        lv |> form("#neu-kalender-0", %{name: "A", link: link}) |> render_submit()
        assert render_async(lv) =~ meldung
      end

      assert Quellen.liste("kalender") == []
    end

    test "Nachrichten und Gäste-WLAN", %{conn: conn} do
      antwort(200, File.read!("test/daten/feed-rss.xml"))
      {:ok, lv, _} = live(conn, "/quellen")
      lv |> form("#neu-meldungen-0", %{name: "Zeitung", link: "https://example.org/rss"}) |> render_submit()
      assert render_async(lv) =~ "2 Meldungen"
      assert [%{quelle: "Zeitung", zeit: "2026-12-22T05:10:00Z"} | _] = Daten.hole(:meldungen)

      lv |> form("#neu-wlan-0", %{name: "Gast;netz", passwort: "geheimes-pw"}) |> render_submit()
      refute render_async(lv) =~ "geheimes-pw"
      assert %{name: "Gast;netz", qr: [z | _] = qr} = Daten.hole(:wlan)
      assert String.length(z) == length(qr) and z =~ ~r/^[01]+$/
    end

    test "Wetterort suchen und übernehmen", %{conn: conn} do
      Req.Test.stub(Quellen, fn c ->
        if c.host =~ "geocoding",
          do: Req.Test.json(c, %{results: [%{name: "Berlin", latitude: 52.5, longitude: 13.4, country: "Deutschland"}]}),
          else: Req.Test.json(c, %{current: %{temperature_2m: 4, apparent_temperature: 1, weather_code: 2, is_day: 1}, daily: %{time: [], weather_code: [], temperature_2m_max: [], temperature_2m_min: [], precipitation_probability_max: []}})
      end)

      {:ok, lv, _} = live(conn, "/quellen")
      lv |> form("#neu-wetter", %{ort: "Berlin"}) |> render_submit()
      assert render_async(lv) =~ "Berlin, Deutschland"
      lv |> element("button", "Berlin, Deutschland") |> render_click()
      assert render_async(lv) =~ "4 °C"
      assert %{ort: "Berlin", jetzt: %{bild: "halb"}} = Daten.hole(:wetter)
      assert Repo.aggregate(Quelle, :count) == 1
    end
  end
end
