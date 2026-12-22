defmodule FamilyHub.SchaltenTest do
  use FamilyHub.Fall
  alias FamilyHub.{Bilder, Displays, Layout, Mqtt, Quellen, Repo, Schalter, Sicherung, Tresor, Zugang}

  defp display(p \\ %{}) do
    {:ok, d, _} = Displays.anlegen("Küche")
    {:ok, d} = Displays.schalten_aendern(d, Map.merge(%{"mqtt_an" => "true", "thema" => "kueche/display"}, p))
    d
  end

  defp nachricht(wert, thema \\ "kueche/display") do
    Schalter.nachricht(thema, wert)
    Schalter.pruefen()
  end

  describe "Bildschirm schalten" do
    test "nach Nachricht, Fremdes wird ignoriert" do
      d = display()
      assert Schalter.an?(d.id) and Displays.stand(d).schirm
      nachricht("0")
      refute Schalter.an?(d.id)
      refute Displays.stand(d).schirm
      for {w, t} <- [{"an", "kueche/display"}, {"1", "anderes/thema"}], do: nachricht(w, t)
      refute Schalter.an?(d.id)
      nachricht(" 1\n")
      assert Schalter.an?(d.id)
    end

    test "Verzögerung: Bewegung in der Zwischenzeit hält den Bildschirm an" do
      d = display(%{"verzoegerung" => "5"})
      nachricht("0")
      assert Schalter.an?(d.id)
      nachricht("1")
      send(Schalter, {:aus, d.id})
      Schalter.pruefen()
      assert Schalter.an?(d.id)
      nachricht("0")
      send(Schalter, {:aus, d.id})
      Schalter.pruefen()
      refute Schalter.an?(d.id)
    end

    test "Nachtruhe geht vor, auch ohne MQTT" do
      uhr = &(Displays.ortszeit() |> NaiveDateTime.add(&1, :minute) |> Calendar.strftime("%H:%M"))
      d = display(%{"mqtt_an" => "false", "ruhe" => "true", "ruhe_von" => uhr.(-5), "ruhe_bis" => uhr.(5)})
      refute Schalter.an?(d.id)
      {:ok, _} = Displays.schalten_aendern(Displays.hole(d.id), %{"ruhe_von" => uhr.(5), "ruhe_bis" => uhr.(10)})
      assert Schalter.an?(d.id)
    end

    test "CEC ist Standard und lässt sich abwählen" do
      d = display()
      assert Displays.stand(d).cec
      {:ok, d} = Displays.schalten_aendern(d, %{"schaltart" => "signal"})
      refute Displays.stand(d).cec
      assert {:error, _} = Displays.schalten_aendern(d, %{"schaltart" => "x"})
    end

    test "MQTT abschalten macht einen dunklen Bildschirm wieder an" do
      d = display()
      nachricht("0")
      {:ok, _} = Displays.schalten_aendern(Displays.hole(d.id), %{"mqtt_an" => "false"})
      assert Schalter.an?(d.id)
    end

    test "ungültige Eingaben werden erklärt" do
      d = display()

      for {p, text} <- [{%{"thema" => "a/#"}, "+ oder #"}, {%{"thema" => ""}, "Thema angeben"}, {%{"wert_aus" => "1"}, "verschiedene"}, {%{"verzoegerung" => "999"}, "120"}] do
        assert {:error, t} = Displays.schalten_aendern(d, p)
        assert t =~ text
      end
    end
  end

  test "Broker: Anmeldung wird geprüft und verständlich gemeldet" do
    antworten = fn bytes ->
      {:ok, l} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
      {:ok, port} = :inet.port(l)
      spawn_link(fn -> {:ok, s} = :gen_tcp.accept(l); {:ok, _} = :gen_tcp.recv(s, 0); :gen_tcp.send(s, bytes); :gen_tcp.recv(s, 0, 500) end)
      Mqtt.pruefen(%{"host" => "127.0.0.1", "port" => port, "user" => "u", "passwort" => "x" |> Tresor.zu() |> Base.encode64()})
    end

    assert antworten.(<<0x20, 2, 0, 0>>) == :ok
    assert {:error, "Der Broker lehnt Benutzer" <> _} = antworten.(<<0x20, 2, 0, 5>>)
    assert {:error, "Unter dieser Adresse" <> _} = antworten.("HTTP/1.1 400")
    assert {:error, "Auf diesem Port" <> _} = Mqtt.speichern(%{"host" => "127.0.0.1", "port" => "1"})
    assert Zugang.wert("mqtt") == nil
  end

  describe "Sicherung" do
    setup do
      d = display(%{"verzoegerung" => "3"})
      [l] = Layout.liste()
      {:ok, _} = Quellen.anlegen("wlan", %{"name" => "Gast", "passwort" => "wlan-geheim"})
      [q] = Quellen.liste("wlan")
      Zugang.setzen("mqtt", Jason.encode!(%{"host" => "", "user" => "u", "passwort" => "mqtt-geheim" |> Tresor.zu() |> Base.encode64(), "kennung" => "k"}))
      {:ok, d: d, l: l, q: q, datei: Sicherung.erstellen("datei-passwort")}
    end

    test "hin und zurück, auch auf einem Server mit anderem Schlüssel", %{d: d, l: l, q: q, datei: datei} do
      for g <- ["wlan-geheim", "mqtt-geheim", "Gast", "Küche"], do: refute(datei =~ g)

      alt = :persistent_term.get(Tresor)
      on_exit(fn -> :persistent_term.put(Tresor, alt) end)
      Tresor.oeffnen("ein anderer Hauptschlüssel")
      Displays.entfernen(d.id)
      Layout.module_speichern(l, [])

      assert Sicherung.einspielen(datei, "datei-passwort") == :ok
      assert %{name: "Küche", thema: "kueche/display", verzoegerung: 3, schluessel_hash: h} = Displays.hole(d.id)
      assert h == d.schluessel_hash
      assert Layout.hole(l.id).module == l.module
      assert Tresor.auf(Quellen.hole(q.id).geheim) == {:ok, "wlan-geheim"}
      assert Mqtt.sichern()["passwort"] == "mqtt-geheim"
      assert length(Bilder.liste()) >= 15
    end

    test "falsches Passwort und kaputte Dateien ändern nichts", %{d: d, datei: datei} do
      assert {:error, "Das Passwort passt nicht" <> _} = Sicherung.einspielen(datei, "falsch")
      for t <- ["", "{}", "[1]", ~s({"art":"FamilyHub-Sicherung","fassung":1})], do: assert({:error, _} = Sicherung.einspielen(t, "x"))
      assert {:error, "Die Datei stammt" <> _} = datei |> String.replace(~s("fassung":1), ~s("fassung":9)) |> Sicherung.einspielen("datei-passwort")
      assert Displays.hole(d.id)
    end

    test "in der Oberfläche", %{conn: conn, d: d, datei: datei} do
      conn = angemeldet(conn)
      c = post(conn, "/sicherung", %{"passwort" => "noch-ein-passwort"})
      assert {:ok, %{"art" => "FamilyHub-Sicherung"}} = Jason.decode(response(c, 200))
      assert redirected_to(post(conn, "/sicherung", %{"passwort" => "kurz"})) == "/einstellungen"

      Repo.delete_all(Displays.Display)
      {:ok, lv, _} = live(conn, "/einstellungen")
      lv |> file_input("#einspielen", :datei, [%{name: "s.json", content: datei, type: "application/json"}]) |> render_upload("s.json")
      assert lv |> form("#einspielen", %{passwort: "datei-passwort"}) |> render_submit() =~ "ist eingespielt"
      assert Displays.hole(d.id)
      # der Zugang bleibt
      assert {:ok, _} = Zugang.anmelden("anna", "ein-langes-wort")
    end
  end
end
