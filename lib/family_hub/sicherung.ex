defmodule FamilyHub.Sicherung do
  @moduledoc """
  Alle Einstellungen als eine Datei, verschlüsselt mit einem Passwort, das man beim Herunterladen
  wählt. Enthalten sind auch Kalender-Links, WLAN- und MQTT-Passwort und eigene Fotos, nicht aber
  der Hauptschlüssel und der Zugang zum Backend. So lässt sich alles auch auf einem neuen Server
  einspielen.
  """
  import Ecto.Query
  alias FamilyHub.{Bilder, Displays, HomeAssistant, Layout, Mqtt, Quellen, Repo, Schalter, Tresor, Zugang}

  @kennung "FamilyHub-Sicherung"
  @fassung 1
  @runden 600_000

  @felder %{
    displays: ~w(id name schluessel_hash drehung layout mqtt_an thema wert_an wert_aus verzoegerung schaltart nach_start ruhe ruhe_von ruhe_bis)a,
    layouts: ~w(id name von bis module)a,
    quellen: ~w(id art anbieter name farbe an offen geheim)a,
    bilder: ~w(schluessel name art zeit an)a
  }
  @schemata %{displays: Displays.Display, layouts: Layout, quellen: Quellen.Quelle, bilder: Bilder}

  def erstellen(passwort) do
    daten = %{
      einstellungen: Repo.all(from e in Zugang.Einstellung, where: e.name not in ["mqtt", "homeassistant"], select: {e.name, e.wert}) |> Map.new(),
      mqtt: Mqtt.sichern(),
      homeassistant: HomeAssistant.fuer_sicherung(),
      displays: tabelle(:displays, fn d -> %{d | schluessel_hash: Base.encode64(d.schluessel_hash)} end),
      layouts: tabelle(:layouts),
      quellen: tabelle(:quellen, fn q -> %{q | geheim: klar(q.geheim)} end),
      bilder: tabelle(:bilder),
      fotos: for(b <- Bilder.liste(), b.art == "eigen", i = Bilder.original(b), into: %{}, do: {b.schluessel, Base.encode64(i)})
    }

    salz = :crypto.strong_rand_bytes(16)
    iv = :crypto.strong_rand_bytes(12)
    klartext = daten |> Jason.encode!() |> :zlib.gzip()
    {c, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, schluessel(passwort, salz), iv, klartext, @kennung, true)

    Jason.encode!(%{
      art: @kennung,
      fassung: @fassung,
      erstellt: DateTime.utc_now(:second),
      salz: Base.encode64(salz),
      iv: Base.encode64(iv),
      tag: Base.encode64(tag),
      daten: Base.encode64(c)
    })
  end

  defp tabelle(name, anders \\ & &1), do: for(x <- Repo.all(@schemata[name]), do: x |> Map.take(@felder[name]) |> anders.())

  defp klar(nil), do: nil

  defp klar(g) do
    case Tresor.auf(g) do
      {:ok, t} -> t
      :error -> nil
    end
  end

  @doc "Ersetzt alle Einstellungen durch die aus der Datei. Bei einem Fehler bleibt alles, wie es war."
  def einspielen(text, passwort) do
    with {:ok, d} <- oeffnen(text, passwort) do
      Repo.transaction(fn ->
        for s <- Map.values(@schemata), do: Repo.delete_all(s)
        Repo.delete_all(Zugang.Einstellung)
        for {n, w} <- d["einstellungen"], do: Zugang.setzen(n, w)
        Mqtt.zurueckholen(d["mqtt"])
        # fehlt in Sicherungen vor Version 1.1
        HomeAssistant.zurueckholen(d["homeassistant"])
        zurueck(:displays, d["displays"], &Map.update!(&1, :schluessel_hash, fn h -> Base.decode64!(h) end))
        zurueck(:layouts, d["layouts"], &Map.update!(&1, :module, fn m -> Layout.bereinigen(m) end))
        zurueck(:quellen, d["quellen"], &Map.update!(&1, :geheim, fn g -> g && Tresor.zu(g) end))
        zurueck(:bilder, d["bilder"], & &1)
        if d["layouts"] == [], do: Repo.rollback("Die Datei enthält kein Layout.")
      end)
      |> case do
        {:ok, _} ->
          for {k, b64} <- d["fotos"], do: Bilder.original_ablegen(k, Base.decode64!(b64))
          Bilder.mitgelieferte_eintragen()
          Quellen.alles_zusammenstellen()
          HomeAssistant.neu_lesen()
          Mqtt.neu_verbinden()
          Schalter.pruefen()
          Displays.alle_neu_zeichnen()
          Displays.melden()
          :ok

        {:error, text} ->
          {:error, text}
      end
    end
  rescue
    e in [KeyError, ArgumentError, Ecto.ChangeError, Exqlite.Error, Ecto.ConstraintError, BadMapError, Protocol.UndefinedError] ->
      require Logger
      Logger.error("Einspielen fehlgeschlagen: #{inspect(e.__struct__)}")
      {:error, "Die Datei ist unvollständig. Es wurde nichts geändert."}
  end

  defp zurueck(name, zeilen, anders) do
    for z <- zeilen do
      # Ältere Sicherungen kennen neuere Felder nicht, dafür gilt dann der Standardwert
      werte = for(f <- @felder[name], {:ok, w} <- [Map.fetch(z, Atom.to_string(f))], into: %{}, do: {f, w}) |> anders.()
      Repo.insert!(struct!(@schemata[name], werte))
    end
  end

  defp oeffnen(text, passwort) do
    with {:ok, %{"art" => @kennung, "fassung" => f} = h} <- Jason.decode(text),
         {:fassung, true} <- {:fassung, f == @fassung},
         [{:ok, salz}, {:ok, iv}, {:ok, tag}, {:ok, c}] <- Enum.map(~w(salz iv tag daten), &Base.decode64(h[&1] || "?")),
         klar when is_binary(klar) <- :crypto.crypto_one_time_aead(:aes_256_gcm, schluessel(passwort, salz), iv, c, @kennung, tag, false) do
      {:ok, klar |> :zlib.gunzip() |> Jason.decode!()}
    else
      {:fassung, _} -> {:error, "Die Datei stammt aus einer anderen Version von FamilyHub."}
      :error -> {:error, "Das Passwort passt nicht zu dieser Datei."}
      _ -> {:error, "Das ist keine Sicherung von FamilyHub."}
    end
  end

  defp schluessel(passwort, salz), do: :crypto.pbkdf2_hmac(:sha256, passwort, salz, @runden, 32)
end
