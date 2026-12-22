defmodule FamilyHub.Quellen do
  @moduledoc """
  Alle Datenquellen: anlegen, prüfen, abrufen und je Art zu einem einheitlichen Format
  zusammenstellen. Module erfahren nie, von welchem Anbieter etwas kommt.

  Der zuletzt geholte Inhalt bleibt (verschlüsselt) gespeichert. So zeigt ein neu gestarteter
  Server auch ohne Internet sofort die letzten Termine.
  """
  import Ecto.{Changeset, Query}
  alias FamilyHub.{Daten, Repo, Tresor, Zugang}
  alias FamilyHub.Quellen.{Feed, Ics, Wetter}

  defmodule Quelle do
    use Ecto.Schema

    schema "quellen" do
      field :art, :string
      field :anbieter, :string
      field :name, :string
      field :farbe, :string, default: "#4d97d1"
      field :an, :boolean, default: true
      field :offen, :map, default: %{}
      field :geheim, :binary, redact: true
      field :inhalt, :binary, redact: true
      field :versucht, :utc_datetime
      field :zuletzt, :utc_datetime
      field :fehler, :string
      timestamps(type: :utc_datetime)
    end
  end

  # Art => {Daten für die Module, Minuten zwischen zwei Abrufen}
  @arten %{"kalender" => {:termine, 15}, "meldungen" => {:meldungen, 10}, "wetter" => {:wetter, 20}, "wlan" => {:wlan, nil}}
  @groesste 20_000_000
  @symbole ~w(Tonne Torte Schule Sport Arzt Koffer)
  @stichworte [["abfall", "Tonne"], ["müll", "Tonne"], ["papier", "Tonne"], ["tonne", "Tonne"], ["geburtstag", "Torte"],
               ["training", "Sport"], ["arzt", "Arzt"], ["elternabend", "Schule"], ["urlaub", "Koffer"]]

  def symbole, do: @symbole
  def liste(art), do: Repo.all(from q in Quelle, where: q.art == ^art, order_by: q.id)
  def hole(id), do: Repo.get(Quelle, id)

  # ---- Anlegen und ändern

  @doc "Legt eine Quelle an, aber nur, wenn der Abruf gelingt. Der Fehlertext ist für Menschen."
  def anlegen(art, p) when is_map_key(@arten, art) do
    with {:ok, q} <- pruefen(neu(art, p)), {:ok, inhalt, text} <- holen(q) do
      if art in ["wetter", "wlan"], do: Repo.delete_all(from x in Quelle, where: x.art == ^art)
      q |> change(geholt(inhalt)) |> Repo.insert!()
      zusammenstellen(art)
      {:ok, text}
    end
  end

  defp neu("kalender", p),
    do: %Quelle{art: "kalender", anbieter: p["anbieter"] || "ICS-Link", name: name(p), farbe: farbe(p["farbe"]), geheim: link(p["link"])}

  defp neu("meldungen", p), do: %Quelle{art: "meldungen", anbieter: "RSS", name: name(p), geheim: link(p["link"])}

  defp neu("wetter", p),
    do: %Quelle{art: "wetter", anbieter: "Open-Meteo", name: name(p), offen: %{"lat" => p["lat"], "lon" => p["lon"]}}

  defp neu("wlan", p),
    do: %Quelle{art: "wlan", anbieter: "WLAN", name: String.trim(p["name"] || ""), geheim: Tresor.zu(p["passwort"] || "")}

  defp pruefen(%{name: ""}), do: {:error, "Bitte einen Namen eingeben."}
  defp pruefen(%{name: n}) when byte_size(n) > 120, do: {:error, "Der Name ist zu lang."}
  defp pruefen(%{geheim: :ungueltig}), do: {:error, "Das ist kein Link. Er beginnt mit https:// oder webcal://"}
  defp pruefen(q), do: {:ok, q}

  defp name(p), do: String.trim(p["name"] || "")
  defp farbe(f), do: if(is_binary(f) and f =~ ~r/^#[0-9a-fA-F]{6}$/, do: f, else: "#4d97d1")

  defp link(l) do
    l = (l || "") |> String.trim() |> String.replace(~r/^webcals?:\/\//i, "https://")

    case URI.new(l) do
      {:ok, %URI{scheme: s, host: h}} when s in ["http", "https"] and h not in [nil, ""] -> Tresor.zu(l)
      _ -> :ungueltig
    end
  end

  def aendern(q, p) do
    felder = %{}
    felder = if is_binary(p["name"]) and String.trim(p["name"]) != "", do: Map.put(felder, :name, String.slice(String.trim(p["name"]), 0, 60)), else: felder
    felder = if p["farbe"], do: Map.put(felder, :farbe, farbe(p["farbe"])), else: felder
    felder = if is_boolean(p["an"]), do: Map.put(felder, :an, p["an"]), else: felder
    q |> change(felder) |> Repo.update!()
    zusammenstellen(q.art)
  end

  @doc "Tauscht den Link, wenn der neue funktioniert. Der alte wird nirgends angezeigt."
  def link_ersetzen(q, l) do
    with {:ok, neu} <- pruefen(%{q | geheim: link(l)}), {:ok, inhalt, text} <- holen(neu) do
      q |> change(Map.put(geholt(inhalt), :geheim, neu.geheim)) |> Repo.update!()
      zusammenstellen(q.art)
      {:ok, text}
    end
  end

  def entfernen(q) do
    Repo.delete_all(from x in Quelle, where: x.id == ^q.id)
    zusammenstellen(q.art)
  end

  # ---- Abrufen

  def faellig do
    jetzt = DateTime.utc_now()

    Enum.filter(Repo.all(from q in Quelle, where: q.an), fn q ->
      case @arten[q.art] do
        {_, nil} -> false
        {_, minuten} -> q.versucht == nil or DateTime.diff(jetzt, q.versucht) >= minuten * 60 - 20
      end
    end)
  end

  @doc "Ruft eine Quelle ab. Geht es schief, bleiben die alten Daten stehen."
  def abrufen(q) do
    ergebnis = holen(q)

    neu =
      case ergebnis do
        {:ok, inhalt, _} -> geholt(inhalt)
        {:error, text} -> %{versucht: DateTime.utc_now(:second), fehler: text}
      end

    # Die Quelle kann inzwischen gelöscht sein
    Repo.update_all(from(x in Quelle, where: x.id == ^q.id), set: Map.to_list(neu))
    if match?({:ok, _, _}, ergebnis), do: zusammenstellen(q.art)
    Phoenix.PubSub.broadcast(FamilyHub.PubSub, "displays", :quellen)
    with {:ok, _, text} <- ergebnis, do: {:ok, text}
  end

  defp geholt(inhalt) do
    jetzt = DateTime.utc_now(:second)
    %{inhalt: inhalt |> :zlib.gzip() |> Tresor.zu(), versucht: jetzt, zuletzt: jetzt, fehler: nil}
  end

  # Holt und prüft: {:ok, Inhalt, Beschreibung} oder {:error, Text}
  defp holen(%{art: "wlan"}), do: {:ok, "", "Gespeichert."}

  defp holen(q) do
    zone = Zugang.allgemein().zeitzone

    with {:ok, adresse} <- adresse(q, zone), {:ok, text} <- laden(adresse) do
      case {q.art, lesen(q, text, zone)} do
        {"kalender", {:ok, t}} -> {:ok, text, "Verbindung steht: #{length(t)} Termine in den nächsten Wochen."}
        {"meldungen", {:ok, m}} when m != [] -> {:ok, text, "Verbindung steht: #{length(m)} Meldungen."}
        {"meldungen", _} -> {:error, "Unter dem Link liegt kein Nachrichten-Feed (RSS oder Atom)."}
        {"wetter", {:ok, w}} -> {:ok, text, "Verbindung steht: in #{q.name} sind es #{w.jetzt.grad} °C."}
        {"wetter", _} -> {:error, "Der Wetterdienst hat unerwartet geantwortet."}
        {"kalender", _} -> {:error, "Unter dem Link liegt kein Kalender. Bitte den Link noch einmal kopieren."}
      end
    end
  end

  defp adresse(%{art: "wetter", offen: %{"lat" => a, "lon" => o}}, zone) when is_number(a) and is_number(o), do: {:ok, Wetter.adresse(a, o, zone)}
  defp adresse(%{art: "wetter"}, _), do: {:error, "Bitte einen Ort auswählen."}

  defp adresse(q, _) do
    case Tresor.auf(q.geheim) do
      {:ok, l} -> {:ok, l}
      :error -> {:error, "Der gespeicherte Link ist nicht lesbar (Schlüsseldatei passt nicht). Bitte Link ersetzen."}
    end
  end

  @doc "Holt eine Adresse: `{:ok, Status, Text}` oder `{:error, Grund}`. Status 413 heißt: zu groß."
  def anfragen(adresse, mehr \\ []) do
    sammeln = fn {:data, teil}, {anfrage, antwort} ->
      antwort = update_in(antwort.body, &(&1 <> teil))
      if byte_size(antwort.body) > @groesste, do: {:halt, {anfrage, %{antwort | status: 413}}}, else: {:cont, {anfrage, antwort}}
    end

    optionen =
      [url: adresse, into: sammeln, retry: false, decode_body: false, max_redirects: 5, connect_options: [timeout: 10_000], receive_timeout: 20_000,
       headers: [user_agent: "FamilyHub", accept: "*/*"]]
      |> Keyword.merge(mehr)
      |> Keyword.merge(Application.get_env(:family_hub, :abruf, []))

    case Req.get(optionen) do
      {:ok, %{status: s, body: b}} -> {:ok, s, b}
      {:error, %{reason: g}} -> {:error, g}
      {:error, _} -> {:error, :unbekannt}
    end
  end

  @doc "Lädt eine Adresse. Fehlertexte enthalten nie den Link."
  def laden(adresse) do
    case anfragen(adresse) do
      {:ok, 200, b} -> {:ok, b}
      {:ok, s, _} when s in [404, 410] -> {:error, "Link ungültig: Der Anbieter kennt ihn nicht (#{s})."}
      {:ok, s, _} when s in [401, 403] -> {:error, "Der Anbieter verweigert den Zugriff (#{s}). Ist der Kalender noch freigegeben?"}
      {:ok, 429, _} -> {:error, "Zu viele Anfragen, der Anbieter bremst. Es wird später erneut versucht."}
      {:ok, 413, _} -> {:error, "Die Datei ist zu groß."}
      {:ok, s, _} -> {:error, "Der Anbieter meldet einen Fehler (#{s})."}
      {:error, :nxdomain} -> {:error, "Diese Adresse gibt es nicht. Tippfehler, oder kein Internet?"}
      {:error, :timeout} -> {:error, "Der Anbieter antwortet nicht."}
      {:error, _} -> {:error, "Keine Verbindung zum Anbieter."}
    end
  end

  def orte_suchen(name) do
    with {:ok, t} <- laden(Wetter.suche(name)), do: {:ok, Wetter.orte(t)}
  end

  # ---- Lesen und zusammenstellen

  defp lesen(%{art: "kalender"}, text, zone) do
    heute = zone |> DateTime.now!() |> DateTime.to_date()
    # ab Montag dieser Woche (Monatsansicht) bis sechs Wochen voraus
    von = Date.beginning_of_week(heute)
    Ics.termine(text, von, Date.add(von, 49), zone)
  end

  defp lesen(%{art: "meldungen"}, text, _), do: Feed.lesen(text)
  defp lesen(%{art: "wetter"} = q, text, _), do: Wetter.lesen(text, q.name)

  def alles_zusammenstellen, do: @arten |> Map.keys() |> Enum.each(&zusammenstellen/1)

  def zusammenstellen(art) do
    {ziel, _} = @arten[art]
    quellen = Enum.filter(liste(art), & &1.an)
    Daten.setzen(ziel, if(quellen == [], do: nil, else: bauen(art, quellen)))
  end

  defp bauen("kalender", quellen) do
    worte = stichworte()

    termine =
      for q <- quellen, t <- gespeichert(q) do
        %{t | start: iso(t.start), ende: iso(t.ende)} |> Map.merge(%{kal: q.id, symbol: symbol(t.titel, worte)})
      end

    %{
      kalender: for(q <- quellen, do: %{id: q.id, name: q.name, farbe: q.farbe}),
      termine: Enum.sort_by(termine, &{&1.start, &1.titel})
    }
  end

  defp bauen("meldungen", quellen) do
    for(q <- quellen, m <- gespeichert(q), do: Map.put(m, :quelle, q.name))
    |> Enum.sort_by(&(&1.zeit && DateTime.to_unix(&1.zeit)), fn a, b -> (a || 0) >= (b || 0) end)
    |> Enum.uniq_by(& &1.titel)
    |> Enum.take(30)
    |> Enum.map(&%{&1 | zeit: &1.zeit && DateTime.to_iso8601(&1.zeit)})
  end

  defp bauen("wetter", [q | _]) do
    case gespeichert(q) do
      %{} = w -> w
      _ -> nil
    end
  end

  defp bauen("wlan", [q | _]) do
    case Tresor.auf(q.geheim) do
      {:ok, pw} -> %{name: q.name, qr: wlan_qr(q.name, pw)}
      :error -> nil
    end
  end

  defp gespeichert(q) do
    with {:ok, z} <- Tresor.auf(q.inhalt), {:ok, x} <- lesen(q, :zlib.gunzip(z), Zugang.allgemein().zeitzone), do: x, else: (_ -> [])
  end

  defp iso(%Date{} = d), do: Date.to_iso8601(d)
  defp iso(n), do: Calendar.strftime(n, "%Y-%m-%dT%H:%M")

  defp wlan_qr(name, pw) do
    sicher = &String.replace(&1, ~r/([\\;,:"])/, "\\\\\\1")
    text = if pw == "", do: "WIFI:T:nopass;S:#{sicher.(name)};;", else: "WIFI:T:WPA;S:#{sicher.(name)};P:#{sicher.(pw)};;"

    for z <- text |> EQRCode.encode() |> Map.fetch!(:matrix) |> Tuple.to_list(),
        do: z |> Tuple.to_list() |> Enum.map_join(&if(&1 == 1, do: "1", else: "0"))
  end

  # ---- Symbole nach Stichwort

  def stichworte do
    case Zugang.wert("stichworte") do
      nil -> @stichworte
      json -> Jason.decode!(json)
    end
  end

  def stichworte_speichern(liste) do
    Zugang.setzen("stichworte", Jason.encode!(for([w, s] <- liste, String.trim(w) != "", s in @symbole, do: [String.trim(w), s])))
    zusammenstellen("kalender")
  end

  defp symbol(titel, worte) do
    t = String.downcase(titel)
    Enum.find_value(worte, fn [w, s] -> if String.contains?(t, String.downcase(w)), do: s end)
  end
end
