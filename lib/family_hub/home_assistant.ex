defmodule FamilyHub.HomeAssistant do
  @moduledoc """
  Liest einzelne Messwerte aus Home Assistant, alle 10 Sekunden und nur lesend.

  Messwerte ändern sich oft. Sie gehen deshalb als kleine Nachricht an die Displays und nicht mit
  dem ganzen Bildschirminhalt. Jeder Satz trägt seine Uhrzeit: Kommt nichts Neues mehr, erkennen die
  Module selbst, dass die Werte veraltet sind.

  Neben Messwerten gibt es Zustände für die Statusleiste. Jeder ist aktiv oder nicht (`nil` =
  unbekannt), was das heißt, hängt von der Art ab:
    * Fenster: offen
    * Alarmanlage: scharf, in welcher Betriebsart auch immer
    * Gerät: fertig, abgeleitet aus Betriebszustand oder Leistung (siehe `geraet/3`)
    * Zustand: alles andere, das „on“ oder „open“ meldet
  """
  use GenServer
  alias FamilyHub.{Daten, Displays, Laufzeit, Layout, Quellen, Tresor, Zugang}

  @takt 10_000
  # auch ohne Änderung melden, dass die Werte noch aktuell sind
  @spaetestens 60
  @hoechstens 20
  # so lange (Sekunden) überbrückt der letzte Wert einen Aussetzer eines einzelnen Sensors
  @bruecke 120
  @symbole ~w(Ohne Blitz Sonne Batterie Thermometer Tropfen Haus Flamme Auto)
  @arten ~w(Fenster Alarmanlage Gerät Zustand)
  @zustandssymbole ~w(Ohne Fenster Tür Schild Waschmaschine Spülmaschine Glocke Haus Licht)
  # Betriebszustände von Geräten, die selbst melden, was sie tun (z. B. Home Connect)
  @laeuft ~w(run running)
  @pausiert ~w(pause paused actionrequired)
  @beendet ~w(finished finish completed done ended end)
  # Sonst zählt die Leistung: Ein Gerät läuft, wenn es eine Minute lang über 40 W zieht, und ist fertig, wenn es danach
  # 10 Minuten unter 10 W bleibt. Kürzere Pausen gehören noch zum Programm.
  @laeuft_ab 40
  @laeuft_nach 60
  @fertig_unter 10
  @fertig_nach 600
  # so lange steht „fertig“ da, falls das Gerät nicht vorher wieder läuft
  @fertig_dauer 2 * 3600

  def symbole, do: @symbole
  def arten, do: @arten
  def zustandssymbole, do: @zustandssymbole
  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  # ---- Einstellungen

  def einstellungen do
    leer = %{"url" => "", "token" => nil, "werte" => [], "zustaende" => [], "naechste" => 1}
    if j = Zugang.wert("homeassistant"), do: Map.merge(leer, Jason.decode!(j)), else: leer
  end

  def eingerichtet?, do: einstellungen()["url"] != ""
  def werte, do: einstellungen()["werte"]
  def zustaende, do: einstellungen()["zustaende"]

  @doc "Speichert die Verbindung nur, wenn sie klappt. Ein leeres Schlüsselfeld lässt den alten stehen."
  def verbinden(p) do
    e = einstellungen()
    url = p["url"] |> to_string() |> String.trim() |> String.trim_trailing("/")
    url = if url =~ ~r/^https?:\/\//i, do: url, else: "http://" <> url
    schluessel = p["token"] |> to_string() |> String.trim()
    token = if schluessel == "", do: e["token"], else: schluessel |> Tresor.zu() |> Base.encode64()
    neu = %{e | "url" => url, "token" => token}

    cond do
      not match?({:ok, %URI{host: h}} when h not in [nil, ""], URI.new(url)) -> {:error, "Bitte die Adresse von Home Assistant eingeben."}
      token == nil -> {:error, "Bitte einen Zugangsschlüssel eingeben."}
      true ->
        with {:ok, _} <- holen(neu, "/api/") do
          sichern(neu)
          {:ok, "Verbindung zu Home Assistant steht."}
        end
    end
  end

  def trennen do
    Zugang.setzen("homeassistant", Jason.encode!(%{}))
    neu_lesen()
  end

  @doc "Sucht unter allen Entitäten nach Name oder Kennung. `zuerst`: Bereich, der oben steht"
  def suchen(text, zuerst \\ "sensor.", hoechstens \\ 12) do
    worte = text |> String.downcase() |> String.split()

    with {:ok, json} <- holen(einstellungen(), "/api/states"), {:ok, liste} when is_list(liste) <- Jason.decode(json) do
      treffer =
        for %{"entity_id" => id, "state" => s} = x <- liste,
            name = get_in(x, ["attributes", "friendly_name"]) || id,
            heu = String.downcase("#{name} #{id}"),
            Enum.all?(worte, &String.contains?(heu, &1)) do
          %{entity: id, name: to_string(name), klasse: to_string(get_in(x, ["attributes", "device_class"])), einheit: to_string(get_in(x, ["attributes", "unit_of_measurement"])), stand: String.slice("#{s} #{get_in(x, ["attributes", "unit_of_measurement"])}", 0, 40)}
        end

      {:ok, treffer |> Enum.sort_by(&{not String.starts_with?(&1.entity, zuerst), &1.name}) |> Enum.take(hoechstens)}
    else
      {:error, text} when is_binary(text) -> {:error, text}
      _ -> {:error, "Home Assistant hat unerwartet geantwortet."}
    end
  end

  def wert_dazu(entity, name, einheit \\ "") do
    e = einstellungen()

    cond do
      not (entity =~ ~r/^[a-z0-9_]+\.[a-z0-9_]+$/) -> {:error, "Diese Kennung ist ungültig."}
      length(e["werte"]) >= @hoechstens -> {:error, "Mehr als #{@hoechstens} Werte sind nicht vorgesehen."}
      true ->
        w = %{"id" => e["naechste"], "entity" => entity, "name" => String.slice(name, 0, 30), "symbol" => vorschlag(entity, einheit), "stellen" => if(einheit in ["°C", "kW", "kWh"], do: 1, else: 0), "grenze" => nil, "farbe" => "#ffb547"}
        sichern(%{e | "werte" => e["werte"] ++ [w], "naechste" => e["naechste"] + 1})
        :ok
    end
  end

  defp vorschlag(entity, einheit) do
    cond do
      einheit in ["°C", "°F"] -> "Thermometer"
      entity =~ ~r/solar|pv_|ertrag/ -> "Sonne"
      einheit in ["W", "kW", "Wh", "kWh"] -> "Blitz"
      einheit == "%" and entity =~ ~r/batt|akku/ -> "Batterie"
      einheit == "%" and entity =~ ~r/humid|feucht/ -> "Tropfen"
      true -> "Ohne"
    end
  end

  @doc "Nimmt einen Zustand für die Statusleiste auf. Art, Text und Symbol sind ein Vorschlag."
  def zustand_dazu(entity, name, einheit \\ "", klasse \\ "") do
    e = einstellungen()

    cond do
      not (entity =~ ~r/^[a-z0-9_]+\.[a-z0-9_]+$/) -> {:error, "Diese Kennung ist ungültig."}
      length(e["zustaende"]) >= @hoechstens -> {:error, "Mehr als #{@hoechstens} Zustände sind nicht vorgesehen."}
      true ->
        {art, text, symbol} = zustand_vorschlag(entity, name, einheit, klasse)
        z = %{"id" => e["naechste"], "entity" => entity, "name" => String.slice(text, 0, 30), "art" => art, "symbol" => symbol, "farbe" => if(art == "Alarmanlage", do: "#ffffff", else: "#ffc04d")}
        sichern(%{e | "zustaende" => e["zustaende"] ++ [z], "naechste" => e["naechste"] + 1})
        :ok
    end
  end

  defp zustand_vorschlag(entity, name, einheit, klasse) do
    klein = String.downcase("#{name} #{entity}")
    geraet = einheit in ["W", "kW"] or klein =~ ~r/betriebszustand|operation_state/

    cond do
      klasse in ["door", "garage_door"] -> {"Fenster", name, "Tür"}
      # in der Leiste steht schon „Offen:“ davor
      klasse in ["window", "opening"] -> {"Fenster", String.replace(name, ~r/^Fenster\s+/, ""), "Fenster"}
      String.starts_with?(entity, "alarm_control_panel.") -> {"Alarmanlage", "Alarmanlage aktiv", "Schild"}
      geraet and klein =~ ~r/sp(ü|ue|u)lmasch|geschirrsp|dishwash/ -> {"Gerät", "Spülmaschine fertig", "Spülmaschine"}
      geraet and klein =~ ~r/wasch|wash/ -> {"Gerät", "Waschmaschine fertig", "Waschmaschine"}
      geraet -> {"Gerät", name, "Glocke"}
      true -> {"Zustand", name, "Glocke"}
    end
  end

  def zustand_aendern(id, p) do
    aendern("zustaende", fn liste ->
      Enum.map(liste, fn z ->
        if z["id"] == id do
          %{
            z
            | "name" => p["name"] |> to_string() |> String.trim() |> String.slice(0, 30),
              "art" => if(p["art"] in @arten, do: p["art"], else: z["art"]),
              "symbol" => if(p["symbol"] in @zustandssymbole, do: p["symbol"], else: z["symbol"]),
              "farbe" => if(to_string(p["farbe"]) =~ ~r/^#[0-9a-fA-F]{6}$/, do: p["farbe"], else: z["farbe"])
          }
        else
          z
        end
      end)
    end)
  end

  def zustand_weg(id), do: aendern("zustaende", &Enum.reject(&1, fn z -> z["id"] == id end))

  def wert_aendern(id, p) do
    aendern("werte", fn werte ->
      Enum.map(werte, fn w ->
        if w["id"] == id do
          %{
            w
            | "name" => p["name"] |> to_string() |> String.trim() |> String.slice(0, 30),
              "symbol" => if(p["symbol"] in @symbole, do: p["symbol"], else: w["symbol"]),
              "stellen" => if(p["stellen"] in ~w(0 1 2 3), do: String.to_integer(p["stellen"]), else: w["stellen"]),
              "grenze" => zahl(p["grenze"]),
              "farbe" => if(to_string(p["farbe"]) =~ ~r/^#[0-9a-fA-F]{6}$/, do: p["farbe"], else: w["farbe"])
          }
        else
          w
        end
      end)
    end)
  end

  def wert_weg(id), do: aendern("werte", &Enum.reject(&1, fn w -> w["id"] == id end))

  defp aendern(liste, f), do: einstellungen() |> Map.update!(liste, f) |> sichern()

  defp sichern(e) do
    Zugang.setzen("homeassistant", Jason.encode!(e))
    neu_lesen()
  end

  defp zahl(t) do
    case t |> to_string() |> String.replace(",", ".") |> Float.parse() do
      {n, ""} -> n
      _ -> nil
    end
  end

  # ---- Für die Sicherung

  def fuer_sicherung do
    e = einstellungen()
    klar = with t when t != nil <- e["token"], {:ok, z} <- Base.decode64(t), {:ok, k} <- Tresor.auf(z), do: k, else: (_ -> nil)
    %{e | "token" => klar}
  end

  def zurueckholen(%{"url" => _} = e),
    do: Zugang.setzen("homeassistant", Jason.encode!(%{e | "token" => e["token"] && e["token"] |> Tresor.zu() |> Base.encode64()}))

  def zurueckholen(_), do: :ok

  # ---- Abrufen

  def neu_lesen, do: GenServer.call(__MODULE__, :lesen, 30_000)

  @doc "`:aus`, `:verbunden` oder `{:fehler, Text}`"
  def lage do
    case :ets.lookup(:familyhub_laufzeit, :homeassistant) do
      [{_, l}] -> l
      [] -> :aus
    end
  end

  @impl true
  def init(_) do
    if Application.get_env(:family_hub, :abrufen, true), do: send(self(), :takt)
    {:ok, %{gesendet: 0, letzte: %{}, laeufe: %{}}}
  end

  @impl true
  def handle_info(:takt, s) do
    Process.send_after(self(), :takt, @takt)
    {:noreply, lesen(s, false)}
  end

  def handle_info(_, s), do: {:noreply, s}

  @impl true
  def handle_call(:lesen, _, s), do: {:reply, :ok, lesen(s, true)}

  defp lesen(s, geaendert) do
    e = einstellungen()

    cond do
      e["url"] == "" ->
        melden(:aus)
        Daten.setzen(:werte, nil)
        s

      e["werte"] == [] and e["zustaende"] == [] ->
        melden(:verbunden)
        Daten.setzen(:werte, %{zeit: nil, werte: [], zustaende: []})
        s

      true ->
        # Einer nach dem anderen; fällt die Verbindung aus, nicht jeden einzeln versuchen
        Enum.reduce_while(e["werte"] ++ e["zustaende"], {:ok, []}, fn w, {:ok, bisher} ->
          case einzeln(e, w) do
            {:ok, x} -> {:cont, {:ok, [x | bisher]}}
            {:error, t} -> {:halt, {:error, t}}
          end
        end)
        |> case do
          {:ok, gelesen} ->
            melden(:verbunden)
            {gelesen, letzte} = ueberbruecken(gelesen, s.letzte)
            gelesen = Map.new(gelesen, &{&1.id, &1})
            werte = for w <- e["werte"], do: Map.merge(gelesen[w["id"]], %{name: w["name"], symbol: w["symbol"], stellen: w["stellen"], grenze: w["grenze"], farbe: w["farbe"]})
            laeufe = for %{"art" => "Gerät", "id" => id} <- e["zustaende"], into: %{}, do: {id, geraet(gelesen[id], s.laeufe[id], System.monotonic_time(:second))}
            zustaende = for z <- e["zustaende"], do: %{id: z["id"], name: z["name"], art: z["art"], symbol: z["symbol"], farbe: z["farbe"], aktiv: aktiv(z["art"], gelesen[z["id"]].wert, laeufe[z["id"]])}
            verteilen(%{werte: werte, zustaende: zustaende}, %{s | letzte: letzte, laeufe: laeufe}, geaendert)

          {:error, t} ->
            melden({:fehler, t})
            s
        end
    end
  end

  defp einzeln(e, w) do
    fest = %{id: w["id"], wert: nil, einheit: ""}

    case holen(e, "/api/states/" <> w["entity"]) do
      {:ok, json} ->
        case Jason.decode(json) do
          {:ok, %{"state" => z} = x} -> {:ok, %{fest | wert: wert(z), einheit: x |> get_in(["attributes", "unit_of_measurement"]) |> to_string()}}
          _ -> {:error, "Home Assistant hat unerwartet geantwortet."}
        end

      # Diese eine Entität gibt es nicht mehr, die anderen schon
      {:error, :fehlt} ->
        {:ok, fest}

      fehler ->
        fehler
    end
  end

  defp aktiv(_, nil, _), do: nil
  defp aktiv("Gerät", _, lauf), do: lauf.fertig != nil and System.monotonic_time(:second) - lauf.fertig < @fertig_dauer
  defp aktiv("Alarmanlage", w, _), do: is_binary(w) and (String.starts_with?(w, "armed") or w in ["pending", "triggered"])
  defp aktiv(_, w, _), do: w in ["on", "open"]

  @doc false
  # Merkt sich, ob ein Gerät läuft und wann es fertig wurde. Es zählt der Wechsel, nicht der Zustand:
  # Manche melden „finished“ nur eine Minute lang, andere noch am nächsten Tag.
  def geraet(gelesen, nil, t), do: geraet(gelesen, %{viel: nil, wenig: nil, laeuft: false, fertig: nil}, t)

  def geraet(%{wert: w, einheit: einheit}, lauf, t) when is_number(w) do
    watt = if einheit == "kW", do: w * 1000, else: w

    cond do
      watt > @laeuft_ab ->
        lauf = %{lauf | viel: lauf.viel || t, wenig: nil}
        if t - lauf.viel >= @laeuft_nach, do: %{lauf | laeuft: true, fertig: nil}, else: lauf

      watt < @fertig_unter ->
        lauf = %{lauf | viel: nil, wenig: lauf.wenig || t}
        if lauf.laeuft and t - lauf.wenig >= @fertig_nach, do: %{lauf | laeuft: false, fertig: t}, else: lauf

      true ->
        %{lauf | viel: nil, wenig: nil}
    end
  end

  def geraet(%{wert: w}, lauf, _) when w in @laeuft, do: %{lauf | laeuft: true, fertig: nil}
  def geraet(%{wert: w}, %{laeuft: true} = lauf, t) when w in @beendet, do: %{lauf | laeuft: false, fertig: t}
  def geraet(%{wert: w}, lauf, _) when w == nil or w in @pausiert, do: lauf
  # abgebrochen oder wieder bereit, ohne fertig geworden zu sein
  def geraet(_, lauf, _), do: %{lauf | laeuft: false}

  # Meldet ein Sensor kurz „nicht verfügbar“, bleibt der letzte Wert stehen, statt dass die Pille flackert
  defp ueberbruecken(werte, letzte) do
    jetzt = System.monotonic_time(:second)

    Enum.map_reduce(werte, %{}, fn w, neu ->
      case {w.wert, letzte[w.id]} do
        {nil, {wert, einheit, zeit}} when jetzt - zeit < @bruecke -> {%{w | wert: wert, einheit: einheit}, Map.put(neu, w.id, {wert, einheit, zeit})}
        {nil, _} -> {w, neu}
        {wert, _} -> {w, Map.put(neu, w.id, {wert, w.einheit, jetzt})}
      end
    end)
  end

  defp wert(z) when z in ["unavailable", "unknown", nil], do: nil

  defp wert(z) do
    case Float.parse(to_string(z)) do
      {n, ""} -> n
      _ -> z |> to_string() |> String.slice(0, 30)
    end
  end

  defp verteilen(inhalt, s, geaendert) do
    alt = Daten.hole(:werte)
    jetzt = System.monotonic_time(:second)

    if geaendert or alt == nil or Map.delete(alt, :zeit) != inhalt or jetzt - s.gesendet >= @spaetestens do
      neu = Map.put(inhalt, :zeit, DateTime.utc_now(:second) |> DateTime.to_iso8601())

      if geaendert or alt == nil do
        Daten.setzen(:werte, neu)
      else
        Laufzeit.daten_setzen(:werte, neu)

        for d <- Displays.liste(), Daten.braucht_werte?(Layout.bereinigen(Displays.layout(d).module)),
            do: Phoenix.PubSub.broadcast(FamilyHub.PubSub, "display:#{d.id}", {:werte, neu})

        Phoenix.PubSub.broadcast(FamilyHub.PubSub, "displays", {:werte, neu})
      end

      %{s | gesendet: jetzt}
    else
      s
    end
  end

  defp melden(lage) do
    if lage() != lage do
      :ets.insert(:familyhub_laufzeit, {:homeassistant, lage})
      Phoenix.PubSub.broadcast(FamilyHub.PubSub, "displays", :quellen)
    end
  end

  defp holen(%{"url" => ""}, _), do: {:error, "Home Assistant ist nicht eingerichtet."}

  defp holen(e, pfad) do
    with {:ok, z} <- Base.decode64(e["token"] || "?"), {:ok, token} <- Tresor.auf(z) do
      case Quellen.anfragen(e["url"] <> pfad, auth: {:bearer, token}, receive_timeout: 8_000, connect_options: [timeout: 4_000]) do
        {:ok, 200, text} -> {:ok, text}
        {:ok, 401, _} -> {:error, "Home Assistant lehnt den Zugangsschlüssel ab."}
        {:ok, 404, _} when pfad != "/api/" -> {:error, :fehlt}
        {:ok, 404, _} -> {:error, "Unter dieser Adresse antwortet kein Home Assistant."}
        {:ok, s, _} -> {:error, "Home Assistant meldet einen Fehler (#{s})."}
        {:error, :nxdomain} -> {:error, "Diese Adresse gibt es nicht."}
        {:error, _} -> {:error, "Home Assistant ist nicht erreichbar."}
      end
    else
      _ -> {:error, "Der Zugangsschlüssel ist nicht lesbar, bitte neu eingeben."}
    end
  end
end
