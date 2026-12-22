defmodule FamilyHub.HomeAssistant do
  @moduledoc """
  Liest einzelne Messwerte aus Home Assistant, alle 10 Sekunden und nur lesend.

  Messwerte ändern sich oft. Sie gehen deshalb als kleine Nachricht an die Displays und nicht mit
  dem ganzen Bildschirminhalt. Jeder Satz trägt seine Uhrzeit: Kommt nichts Neues mehr, erkennen die
  Module selbst, dass die Werte veraltet sind.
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

  def symbole, do: @symbole
  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  # ---- Einstellungen

  def einstellungen do
    leer = %{"url" => "", "token" => nil, "werte" => [], "naechste" => 1}
    if j = Zugang.wert("homeassistant"), do: Map.merge(leer, Jason.decode!(j)), else: leer
  end

  def eingerichtet?, do: einstellungen()["url"] != ""
  def werte, do: einstellungen()["werte"]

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

  @doc "Sucht unter allen Entitäten nach Name oder Kennung"
  def suchen(text) do
    worte = text |> String.downcase() |> String.split()

    with {:ok, json} <- holen(einstellungen(), "/api/states"), {:ok, liste} when is_list(liste) <- Jason.decode(json) do
      treffer =
        for %{"entity_id" => id, "state" => s} = x <- liste,
            name = get_in(x, ["attributes", "friendly_name"]) || id,
            heu = String.downcase("#{name} #{id}"),
            Enum.all?(worte, &String.contains?(heu, &1)) do
          %{entity: id, name: to_string(name), einheit: to_string(get_in(x, ["attributes", "unit_of_measurement"])), stand: String.slice("#{s} #{get_in(x, ["attributes", "unit_of_measurement"])}", 0, 40)}
        end

      {:ok, treffer |> Enum.sort_by(&{not String.starts_with?(&1.entity, "sensor."), &1.name}) |> Enum.take(12)}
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

  def wert_aendern(id, p) do
    aendern(fn werte ->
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

  def wert_weg(id), do: aendern(&Enum.reject(&1, fn w -> w["id"] == id end))

  defp aendern(f), do: einstellungen() |> Map.update!("werte", f) |> sichern()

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
    {:ok, %{gesendet: 0, letzte: %{}}}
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

      e["werte"] == [] ->
        melden(:verbunden)
        Daten.setzen(:werte, %{zeit: nil, werte: []})
        s

      true ->
        # Einer nach dem anderen; fällt die Verbindung aus, nicht jeden einzeln versuchen
        Enum.reduce_while(e["werte"], {:ok, []}, fn w, {:ok, bisher} ->
          case einzeln(e, w) do
            {:ok, x} -> {:cont, {:ok, [x | bisher]}}
            {:error, t} -> {:halt, {:error, t}}
          end
        end)
        |> case do
          {:ok, werte} ->
            melden(:verbunden)
            {werte, letzte} = werte |> Enum.reverse() |> ueberbruecken(s.letzte)
            verteilen(werte, %{s | letzte: letzte}, geaendert)

          {:error, t} ->
            melden({:fehler, t})
            s
        end
    end
  end

  defp einzeln(e, w) do
    fest = %{id: w["id"], name: w["name"], symbol: w["symbol"], stellen: w["stellen"], grenze: w["grenze"], farbe: w["farbe"], wert: nil, einheit: ""}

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

  defp verteilen(werte, s, geaendert) do
    alt = Daten.hole(:werte)
    jetzt = System.monotonic_time(:second)

    if geaendert or alt == nil or alt.werte != werte or jetzt - s.gesendet >= @spaetestens do
      neu = %{zeit: DateTime.utc_now(:second) |> DateTime.to_iso8601(), werte: werte}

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
