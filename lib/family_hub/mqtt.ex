defmodule FamilyHub.Mqtt do
  @moduledoc """
  Verbindung zum MQTT-Broker, eine für alle Displays.

  Die Bibliothek `tortoise311` meldet falsche Zugangsdaten nicht und lässt bei Fehlversuchen
  Verbindungen offen. Deshalb prüft `pruefen/1` die Anmeldung jedes Mal selbst vorher, und nach einem
  Abbruch wird die alte Verbindung beendet statt von der Bibliothek endlos wiederholt.
  """
  use GenServer
  require Logger
  alias FamilyHub.{Displays, Schalter, Tresor, Zugang}

  @lage "familyhub/status"

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  # ---- Einstellungen

  def einstellungen do
    standard = %{"host" => "", "port" => 1883, "user" => "", "ha" => false, "passwort" => nil}
    if j = Zugang.wert("mqtt"), do: Map.merge(standard, Jason.decode!(j)), else: standard
  end

  @doc "Speichert nur, wenn die Verbindung klappt. Ein leeres Passwortfeld lässt das alte stehen."
  def speichern(p) do
    alt = einstellungen()
    port = Integer.parse(to_string(p["port"]))

    neu = %{
      "host" => String.trim(p["host"] || ""),
      "port" => if(match?({n, ""} when n in 1..65_535, port), do: elem(port, 0), else: 1883),
      "user" => String.trim(p["user"] || ""),
      "ha" => p["ha"] == "true",
      "passwort" => if(p["passwort"] in [nil, ""], do: alt["passwort"], else: p["passwort"] |> Tresor.zu() |> Base.encode64())
    }

    with :ok <- if(neu["host"] == "", do: :ok, else: pruefen(neu)) do
      # Eigene Kennung: Mehrere Programme dürfen denselben Benutzer haben, aber nie dieselbe Kennung
      kennung = alt["kennung"] || "familyhub-" <> Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
      Zugang.setzen("mqtt", neu |> Map.put("kennung", kennung) |> Jason.encode!())
      neu_verbinden()
      {:ok, if(neu["host"] == "", do: "MQTT ist abgeschaltet.", else: "Verbindung zum Broker steht.")}
    end
  end

  @doc "Für die Sicherung: Einstellungen mit Passwort im Klartext, ohne die Kennung dieses Servers"
  def sichern, do: einstellungen() |> then(&Map.put(&1, "passwort", passwort(&1))) |> Map.delete("kennung")

  def zurueckholen(%{"host" => _} = e) do
    pw = if e["passwort"] in [nil, ""], do: nil, else: e["passwort"] |> Tresor.zu() |> Base.encode64()
    kennung = "familyhub-" <> Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    Zugang.setzen("mqtt", e |> Map.merge(%{"passwort" => pw, "kennung" => kennung}) |> Jason.encode!())
  end

  def neu_verbinden, do: GenServer.cast(__MODULE__, :neu)

  @doc "`:aus`, `:verbunden` oder `{:fehler, Text}`"
  def lage do
    case :ets.lookup(:familyhub_laufzeit, :mqtt) do
      [{_, l}] -> l
      [] -> :aus
    end
  end

  @doc "Meldet den Zustand eines Bildschirms auf `<Thema>/status`"
  def zustand(d, an), do: GenServer.cast(__MODULE__, {:zustand, d, an})

  @doc "Entfernt ein gelöschtes Display aus Home Assistant"
  def vergessen(id), do: GenServer.cast(__MODULE__, {:vergessen, id})

  # ---- Anmeldung prüfen (MQTT 3.1.1, CONNECT und CONNACK)

  def pruefen(e) do
    text = &<<byte_size(&1)::16, &1::binary>>
    {user, pw} = {e["user"], passwort(e)}
    flags = 2 + if(user != "", do: 128, else: 0) + if(user != "" and pw != "", do: 64, else: 0)

    inhalt =
      text.("MQTT") <> <<4, flags, 10::16>> <> text.("familyhub-pruefung-#{System.unique_integer([:positive])}") <>
        if(user != "", do: text.(user), else: "") <> if(user != "" and pw != "", do: text.(pw), else: "")

    case :gen_tcp.connect(String.to_charlist(e["host"]), e["port"], [:binary, active: false], 5000) do
      {:ok, s} ->
        :gen_tcp.send(s, <<0x10>> <> laenge(byte_size(inhalt)) <> inhalt)
        antwort = :gen_tcp.recv(s, 4, 5000)
        :gen_tcp.send(s, <<0xE0, 0>>)
        :gen_tcp.close(s)

        case antwort do
          {:ok, <<0x20, 2, _, 0>>} -> :ok
          {:ok, <<0x20, 2, _, c>>} when c in [4, 5] -> {:error, "Der Broker lehnt Benutzer oder Passwort ab."}
          {:ok, <<0x20, 2, _, _>>} -> {:error, "Der Broker lehnt die Verbindung ab."}
          _ -> {:error, "Unter dieser Adresse antwortet kein MQTT-Broker."}
        end

      {:error, :nxdomain} -> {:error, "Diese Adresse gibt es nicht."}
      {:error, :econnrefused} -> {:error, "Auf diesem Port nimmt niemand Verbindungen an."}
      {:error, _} -> {:error, "Der Broker ist nicht erreichbar."}
    end
  end

  defp laenge(n) when n < 128, do: <<n>>
  defp laenge(n), do: <<1::1, rem(n, 128)::7>> <> laenge(div(n, 128))

  defp passwort(%{"passwort" => nil}), do: ""

  defp passwort(%{"passwort" => p}) do
    with {:ok, z} <- Base.decode64(p), {:ok, klar} <- Tresor.auf(z), do: klar, else: (_ -> "")
  end

  # ---- Verbindung halten

  defmodule Empfang do
    @moduledoc false
    use Tortoise311.Handler
    def init([ziel, lauf]), do: {:ok, {ziel, lauf}}

    def connection(s, {ziel, lauf} = z) do
      send(ziel, {:verbindung, lauf, s})
      {:ok, z}
    end

    def handle_message(thema, wert, z) do
      Schalter.nachricht(Enum.join(thema, "/"), wert)
      {:ok, z}
    end

    def subscription(_, _, z), do: {:ok, z}
    def terminate(_, _), do: :ok
  end

  @impl true
  def init(_) do
    Process.flag(:trap_exit, true)
    send(self(), :verbinden)
    {:ok, %{pid: nil, lauf: 0, pause: 5, frist: nil, themen: [], e: nil}}
  end

  @impl true
  def handle_cast(:neu, s), do: {:noreply, s |> trennen() |> Map.put(:pause, 5) |> spaeter(0)}

  def handle_cast({:zustand, d, an}, s) do
    if d.mqtt_an and lage() == :verbunden, do: senden(s, d.thema <> "/status", if(an, do: d.wert_an, else: d.wert_aus))
    {:noreply, s}
  end

  def handle_cast({:vergessen, id}, s) do
    if lage() == :verbunden, do: senden(s, "homeassistant/switch/familyhub_#{id}/config", "")
    {:noreply, s}
  end

  @impl true
  def handle_info(:verbinden, s), do: {:noreply, %{s | frist: nil} |> trennen() |> verbinden()}

  def handle_info({:verbindung, lauf, :up}, %{lauf: lauf} = s) do
    melden(:verbunden)
    senden(s, @lage, "online")

    for d <- Displays.liste(), d.mqtt_an do
      senden(s, d.thema <> "/status", if(Schalter.an?(d.id), do: d.wert_an, else: d.wert_aus))
    end

    for d <- Displays.liste(), do: senden(s, "homeassistant/switch/familyhub_#{d.id}/config", entdecken(d, s.e["ha"]))
    {:noreply, %{s | pause: 5}}
  end

  def handle_info({:verbindung, lauf, _}, %{lauf: lauf} = s), do: {:noreply, verloren(s)}
  def handle_info({:EXIT, pid, _}, %{pid: pid} = s), do: {:noreply, verloren(%{s | pid: nil})}
  def handle_info(_, s), do: {:noreply, s}

  @impl true
  def terminate(_, s), do: trennen(s)

  defp verloren(s) do
    melden({:fehler, "Verbindung zum Broker verloren, neuer Versuch läuft."})
    s |> trennen() |> spaeter(s.pause)
  end

  defp spaeter(s, sekunden) do
    if s.frist, do: Process.cancel_timer(s.frist)
    %{s | frist: Process.send_after(self(), :verbinden, sekunden * 1000), pause: min(s.pause * 2, 60)}
  end

  defp verbinden(s) do
    e = einstellungen()
    themen = for(d <- Displays.liste(), d.mqtt_an and d.thema != "", do: d.thema) |> Enum.uniq()

    with true <- e["host"] != "", :ok <- pruefen(e) do
      lauf = s.lauf + 1

      {:ok, pid} =
        Tortoise311.Connection.start_link(
          client_id: e["kennung"],
          user_name: if(e["user"] != "", do: e["user"]),
          password: passwort(e),
          server: {Tortoise311.Transport.Tcp, host: String.to_charlist(e["host"]), port: e["port"]},
          handler: {Empfang, [self(), lauf]},
          subscriptions: Enum.map(themen, &{&1, 1}),
          keep_alive: 30,
          will: %Tortoise311.Package.Publish{topic: @lage, payload: "offline", qos: 0, retain: true}
        )

      %{s | pid: pid, lauf: lauf, e: e}
    else
      false ->
        melden(:aus)
        s

      {:error, text} ->
        melden({:fehler, text})
        spaeter(s, s.pause)
    end
  end

  defp trennen(%{pid: nil} = s), do: s

  defp trennen(%{pid: pid} = s) do
    Process.unlink(pid)
    ref = Process.monitor(pid)
    Process.exit(pid, :shutdown)

    receive do
      {:DOWN, ^ref, _, _, _} -> :ok
    after
      2000 -> Process.exit(pid, :kill)
    end

    # höhere Nummer: späte Meldungen der alten Verbindung zählen nicht mehr
    %{s | pid: nil, lauf: s.lauf + 1}
  end

  defp senden(%{e: %{"kennung" => k}, pid: pid}, thema, wert) when pid != nil do
    Tortoise311.publish(k, thema, wert, qos: 0, retain: true)
  catch
    art, _ -> Logger.warning("MQTT: Senden fehlgeschlagen (#{art})")
  end

  defp senden(_, _, _), do: :ok

  # Leere Nachricht: Home Assistant entfernt den Schalter wieder
  defp entdecken(d, ha) when ha != true or not d.mqtt_an, do: ""

  defp entdecken(d, _) do
    Jason.encode!(%{
      name: nil,
      unique_id: "familyhub_#{d.id}",
      command_topic: d.thema,
      state_topic: d.thema <> "/status",
      payload_on: d.wert_an,
      payload_off: d.wert_aus,
      availability_topic: @lage,
      device: %{identifiers: ["familyhub_#{d.id}"], name: "FamilyHub #{d.name}", manufacturer: "FamilyHub"}
    })
  end

  defp melden(lage) do
    if lage() != lage do
      :ets.insert(:familyhub_laufzeit, {:mqtt, lage})
      Displays.melden()
    end
  end
end
