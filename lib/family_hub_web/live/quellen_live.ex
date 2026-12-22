defmodule FamilyHubWeb.QuellenLive do
  @moduledoc "Alle Datenquellen einrichten und prüfen. Links und Passwörter werden nie wieder angezeigt."
  use FamilyHubWeb, :live
  alias FamilyHub.{Displays, Quellen, Zugang}

  @hilfe %{
    "iCloud" => "Kalender-App: beim Kalender auf das Info-Symbol tippen, „Öffentlicher Kalender“ einschalten und den Link hier einfügen. Wer den Link kennt, kann mitlesen.",
    "Google" => "Google Kalender am PC: Einstellungen des Kalenders öffnen und die „Privatadresse im iCal-Format“ kopieren.",
    "ICS-Link" => "Jeder Kalender-Link im ICS-Format, zum Beispiel vom Abfallentsorger."
  }

  @impl true
  def mount(_, _, socket) do
    if connected?(socket), do: Displays.abonnieren()

    {:ok,
     socket
     |> assign(seite: :quellen, zone: Zugang.allgemein().zeitzone, anbieter: "iCloud", arbeitet: nil)
     |> assign(fehler: %{}, ersetzen: nil, fragt: nil, orte: nil, leer: %{"kalender" => 0, "meldungen" => 0, "wlan" => 0})
     |> laden()}
  end

  @impl true
  def handle_info(_, socket), do: {:noreply, laden(socket)}

  @impl true
  def handle_event("anbieter", p, socket), do: {:noreply, assign(socket, anbieter: p["anbieter"] || "iCloud")}

  def handle_event("anlegen", %{"art" => art} = p, socket) when art in ["kalender", "meldungen", "wlan"],
    do: {:noreply, starten(socket, art, fn -> Quellen.anlegen(art, p) end)}

  def handle_event("ort_suchen", %{"ort" => ort}, socket) do
    {:noreply, socket |> assign(arbeitet: "wetter") |> start_async(:orte, fn -> Quellen.orte_suchen(ort) end)}
  end

  def handle_event("ort_nehmen", %{"nr" => nr}, socket) do
    case Enum.at(socket.assigns.orte || [], String.to_integer(nr)) do
      nil -> {:noreply, socket}
      o -> {:noreply, starten(socket, "wetter", fn -> Quellen.anlegen("wetter", %{"name" => o.name, "lat" => o.lat, "lon" => o.lon}) end)}
    end
  end

  def handle_event("testen", %{"id" => id}, socket),
    do: mit(socket, id, &starten(socket, "q#{&1.id}", fn -> Quellen.abrufen(&1) end))

  def handle_event("ersetzen", %{"id" => id}, socket), do: {:noreply, assign(socket, ersetzen: id)}

  def handle_event("link", %{"_id" => id, "link" => l}, socket),
    do: mit(socket, id, &starten(socket, "q#{&1.id}", fn -> Quellen.link_ersetzen(&1, l) end))

  def handle_event("aendern", %{"_id" => id} = p, socket) do
    p = Map.put(p, "an", p["an"] == "true")
    mit(socket, id, fn q -> Quellen.aendern(q, p) && laden(socket) end)
  end

  def handle_event("fragen", %{"id" => id}, socket), do: {:noreply, assign(socket, fragt: id)}

  def handle_event("entfernen", %{"id" => id}, socket),
    do: mit(socket, id, fn q -> Quellen.entfernen(q) && socket |> assign(fragt: nil) |> laden() end)

  def handle_event("wort_neu", %{"wort" => w, "symbol" => s}, socket) do
    Quellen.stichworte_speichern(socket.assigns.worte ++ [[w, s]])
    {:noreply, laden(socket)}
  end

  def handle_event("wort_weg", %{"nr" => nr}, socket) do
    Quellen.stichworte_speichern(List.delete_at(socket.assigns.worte, String.to_integer(nr)))
    {:noreply, laden(socket)}
  end

  defp mit(socket, id, tun) do
    case Quellen.hole(id) do
      nil -> {:noreply, laden(socket)}
      q -> {:noreply, tun.(q)}
    end
  end

  # Abrufe dauern, deshalb im Hintergrund. "wo" sagt, neben welchem Formular die Antwort erscheint
  defp starten(socket, wo, tun) do
    socket |> clear_flash() |> assign(arbeitet: wo, fehler: %{}) |> start_async({:abruf, wo}, tun)
  end

  @impl true
  def handle_async({:abruf, wo}, {:ok, {:ok, text}}, socket) do
    leer = Map.replace_lazy(socket.assigns.leer, wo, &(&1 + 1))
    {:noreply, socket |> assign(arbeitet: nil, ersetzen: nil, orte: nil, leer: leer) |> put_flash(:info, text) |> laden()}
  end

  def handle_async({:abruf, wo}, {:ok, {:error, text}}, socket),
    do: {:noreply, socket |> assign(arbeitet: nil, fehler: %{wo => text}) |> laden()}

  def handle_async(:orte, {:ok, {:ok, []}}, socket),
    do: {:noreply, assign(socket, arbeitet: nil, orte: nil, fehler: %{"wetter" => "Kein Ort mit diesem Namen gefunden."})}

  def handle_async(:orte, {:ok, {:ok, orte}}, socket), do: {:noreply, assign(socket, arbeitet: nil, orte: orte, fehler: %{})}

  def handle_async(:orte, {:ok, {:error, text}}, socket),
    do: {:noreply, assign(socket, arbeitet: nil, fehler: %{"wetter" => text})}

  def handle_async(name, {:exit, _}, socket) do
    wo = if name == :orte, do: "wetter", else: elem(name, 1)
    {:noreply, assign(socket, arbeitet: nil, fehler: %{wo => "Das hat nicht geklappt. Bitte noch einmal versuchen."})}
  end

  defp laden(socket) do
    assign(socket,
      kalender: Quellen.liste("kalender"),
      meldungen: Quellen.liste("meldungen"),
      wetter: Quellen.liste("wetter"),
      wlan: Quellen.liste("wlan"),
      worte: Quellen.stichworte(),
      ha: System.unique_integer()
    )
  end

  defp stand(%{zuletzt: nil}, _), do: "noch nicht abgerufen"
  defp stand(%{zuletzt: t}, zone), do: "abgerufen " <> (t |> DateTime.shift_zone!(zone) |> Calendar.strftime("%d.%m. %H:%M Uhr"))

  attr :q, :map, required: true
  attr :zone, :string, required: true
  attr :arbeitet, :string
  attr :fehler, :map
  attr :fragt, :string
  attr :ersetzen, :string

  defp quelle(assigns) do
    ~H"""
    <div class="quelle" id={"quelle-#{@q.id}"}>
      <form id={"form-q#{@q.id}"} class="reihe weit" phx-change="aendern" phx-auto-recover="ignore" phx-submit="aendern">
        <input type="hidden" name="_id" value={@q.id} />
        <input :if={@q.art == "kalender"} type="color" name="farbe" value={@q.farbe} aria-label="Farbe" />
        <input :if={@q.art in ["kalender", "meldungen"]} type="text" class="weit" name="name" value={@q.name} maxlength="60" aria-label="Name" phx-debounce="blur" />
        <strong :if={@q.art in ["wetter", "wlan"]} class="weit">{@q.name}</strong>
        <input type="checkbox" class="schalter" name="an" value="true" checked={@q.an} aria-label={"#{@q.name} aktiv"} />
      </form>
      <button :if={@q.art != "wlan"} phx-click="testen" phx-value-id={@q.id} disabled={@arbeitet == "q#{@q.id}"}>
        {if @arbeitet == "q#{@q.id}", do: "Prüfe …", else: "Verbindung testen"}
      </button>
      <button :if={@q.art in ["kalender", "meldungen"]} phx-click="ersetzen" phx-value-id={@q.id}>Link ersetzen</button>
      <button :if={@fragt != to_string(@q.id)} phx-click="fragen" phx-value-id={@q.id}>Entfernen</button>
      <button :if={@fragt == to_string(@q.id)} class="haupt" phx-click="entfernen" phx-value-id={@q.id}>Wirklich entfernen</button>
      <small :if={@q.art != "wlan"} class="ganz">{@q.anbieter} · {stand(@q, @zone)}</small>
      <p :if={f = @fehler["q#{@q.id}"] || @q.fehler} class="ganz fehlertext" role="alert">{f}</p>
      <form :if={@ersetzen == to_string(@q.id)} id={"link-#{@q.id}"} class="zeile ganz" phx-submit="link">
        <.felder id={"f-link-#{@q.id}"}>
        <input type="hidden" name="_id" value={@q.id} />
        <label>Neuer Link <input type="text" name="link" autocomplete="off" required /></label>
        </.felder>
        <button class="haupt">Prüfen und ersetzen</button>
      </form>
    </div>
    """
  end

  attr :id, :string, required: true
  slot :inner_block

  # Eingaben gehören dem Browser: Eine Aktualisierung vom Server darf sie nicht leeren
  defp felder(assigns) do
    ~H"""
    <div id={@id} phx-update="ignore" class="felder">{render_slot(@inner_block)}</div>
    """
  end

  attr :wo, :string, required: true
  attr :arbeitet, :string
  attr :text, :string, default: "Prüfen und hinzufügen"

  defp knopf(assigns) do
    ~H"""
    <button class="haupt" disabled={@arbeitet == @wo}>{if @arbeitet == @wo, do: "Prüfe …", else: @text}</button>
    """
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, hilfe: @hilfe[assigns.anbieter])

    ~H"""
    <div class="kopf">
      <h1>Quellen</h1>
      <p>Einmal anlegen, in beliebig vielen Modulen nutzen. Links und Passwörter werden verschlüsselt gespeichert und nicht mehr angezeigt.</p>
    </div>

    <section class="neu">
      <h2>Kalender</h2>
      <.quelle :for={q <- @kalender} q={q} zone={@zone} arbeitet={@arbeitet} fehler={@fehler} fragt={@fragt} ersetzen={@ersetzen} />
      <h3>Kalender hinzufügen</h3>
      <form id={"neu-kalender-#{@leer["kalender"]}"} class="zeile" phx-change="anbieter" phx-submit="anlegen">
        <.felder id={"f-kalender-#{@leer["kalender"]}"}>
        <input type="hidden" name="art" value="kalender" />
        <label>
          Anbieter
          <select name="anbieter">
            <option :for={a <- ["iCloud", "Google", "ICS-Link"]} selected={a == @anbieter}>{a}</option>
          </select>
        </label>
        <label>Name <input type="text" name="name" maxlength="60" placeholder="z. B. Familie" required /></label>
        <label>Farbe <input type="color" name="farbe" value="#4d97d1" /></label>
        <label>Link <input type="text" name="link" autocomplete="off" placeholder="webcal://…" required /></label>
        </.felder>
        <.knopf wo="kalender" arbeitet={@arbeitet} />
      </form>
      <p :if={@fehler["kalender"]} class="fehlertext" role="alert">{@fehler["kalender"]}</p>
      <p class="leise">{@hilfe}</p>
    </section>

    <section class="neu">
      <h2>Symbole nach Stichwort</h2>
      <p class="leise">Kommt das Stichwort im Titel eines Termins vor, erscheint das Symbol davor.</p>
      <div class="reihe">
        <span :for={{[w, s], i} <- Enum.with_index(@worte)} class="marke">
          {w} → {s}
          <button phx-click="wort_weg" phx-value-nr={i} aria-label={"#{w} entfernen"}>×</button>
        </span>
      </div>
      <form id={"wort-#{length(@worte)}"} class="zeile" phx-submit="wort_neu">
        <.felder id={"f-wort-#{length(@worte)}"}>
        <label>Stichwort <input type="text" name="wort" maxlength="40" required /></label>
        <label>
          Symbol
          <select name="symbol"><option :for={s <- Quellen.symbole()}>{s}</option></select>
        </label>
        </.felder>
        <button>Hinzufügen</button>
      </form>
    </section>

    <section class="neu">
      <h2>Nachrichten</h2>
      <.quelle :for={q <- @meldungen} q={q} zone={@zone} arbeitet={@arbeitet} fehler={@fehler} fragt={@fragt} ersetzen={@ersetzen} />
      <form id={"neu-meldungen-#{@leer["meldungen"]}"} class="zeile" phx-submit="anlegen">
        <.felder id={"f-meldungen-#{@leer["meldungen"]}"}>
        <input type="hidden" name="art" value="meldungen" />
        <label>Name <input type="text" name="name" maxlength="60" placeholder="z. B. Spiegel" required /></label>
        <label>Link zum Feed (RSS oder Atom) <input type="text" name="link" autocomplete="off" placeholder="https://…" required /></label>
        </.felder>
        <.knopf wo="meldungen" arbeitet={@arbeitet} />
      </form>
      <p :if={@fehler["meldungen"]} class="fehlertext" role="alert">{@fehler["meldungen"]}</p>
    </section>

    <section class="neu">
      <h2>Wetter</h2>
      <.quelle :for={q <- @wetter} q={q} zone={@zone} arbeitet={@arbeitet} fehler={@fehler} fragt={@fragt} ersetzen={@ersetzen} />
      <form id="neu-wetter" class="zeile" phx-submit="ort_suchen">
        <.felder id="f-wetter">
        <label>Ort <input type="text" name="ort" maxlength="60" required /></label>
        </.felder>
        <.knopf wo="wetter" arbeitet={@arbeitet} text="Ort suchen" />
      </form>
      <div :if={@orte} class="reihe">
        <button :for={{o, i} <- Enum.with_index(@orte)} phx-click="ort_nehmen" phx-value-nr={i}>{o.name}, {o.zusatz}</button>
      </div>
      <p :if={@fehler["wetter"]} class="fehlertext" role="alert">{@fehler["wetter"]}</p>
      <p class="leise">
        Wetterdaten von <a href="https://open-meteo.com/" target="_blank" rel="noreferrer">Open-Meteo.com</a> (CC BY 4.0). Dorthin gehen nur die Koordinaten des Ortes.
      </p>
    </section>

    <.live_component module={FamilyHubWeb.HomeAssistantTeil} id="ha" stand={@ha} />

    <section class="neu">
      <h2>Gäste-WLAN</h2>
      <.quelle :for={q <- @wlan} q={q} zone={@zone} arbeitet={@arbeitet} fehler={@fehler} fragt={@fragt} ersetzen={@ersetzen} />
      <form id={"neu-wlan-#{@leer["wlan"]}"} class="zeile" phx-submit="anlegen">
        <.felder id={"f-wlan-#{@leer["wlan"]}"}>
        <input type="hidden" name="art" value="wlan" />
        <label>Netzname, genau wie im Router <input type="text" name="name" maxlength="32" required /></label>
        <label>Passwort <input type="password" name="passwort" maxlength="63" autocomplete="off" /></label>
        </.felder>
        <.knopf wo="wlan" arbeitet={@arbeitet} text={if @wlan == [], do: "Speichern", else: "Ersetzen"} />
      </form>
      <p :if={@fehler["wlan"]} class="fehlertext" role="alert">{@fehler["wlan"]}</p>
      <p class="leise">Der QR-Code auf dem Display enthält das Passwort. Nimm deshalb nur das Gästenetz.</p>
    </section>
    """
  end
end
