defmodule FamilyHubWeb.DisplaysLive do
  use FamilyHubWeb, :live
  alias FamilyHub.{Displays, Kopplung, Laufzeit, Layout, Mqtt, Schalter, Zugang}

  @impl true
  def mount(_, _, socket) do
    if connected?(socket), do: Displays.abonnieren()

    {:ok,
     socket
     |> assign(seite: :displays, zone: Zugang.allgemein().zeitzone, fehler: nil, fragt: nil)
     |> assign(schaltfehler: nil, mqttfehler: nil, prueft: false)
     |> laden()}
  end

  @impl true
  def handle_info({:werte, _}, socket), do: {:noreply, socket}
  def handle_info(_, socket), do: {:noreply, laden(socket)}

  @impl true
  def handle_event("koppeln", %{"code" => code, "name" => name}, socket) do
    case Kopplung.bestaetigen(code, name) do
      {:ok, d} ->
        {:noreply,
         socket |> assign(fehler: nil) |> put_flash(:info, "„#{d.name}“ ist gekoppelt.") |> laden()}

      {:error, text} ->
        {:noreply, assign(socket, fehler: text)}
    end
  end

  def handle_event("im_browser", %{"name" => name}, socket) do
    # Der Schlüssel wird nicht gebraucht: Im Browser gilt die Anmeldung am Backend
    case Displays.anlegen(name) do
      {:ok, d, _} -> {:noreply, socket |> clear_flash() |> put_flash(:info, "„#{d.name}“ ist angelegt.") |> laden()}
      _ -> {:noreply, put_flash(socket, :error, "Bitte einen Namen mit höchstens 40 Zeichen eingeben.")}
    end
  end

  def handle_event("aendern", %{"_id" => id} = p, socket) do
    with %{} = d <- Displays.hole(id), {:ok, _} <- Displays.aendern(d, p) do
      {:noreply, socket |> clear_flash() |> laden()}
    else
      _ -> {:noreply, socket |> put_flash(:error, "Bitte einen Namen mit höchstens 40 Zeichen eingeben.") |> laden()}
    end
  end

  def handle_event("fragen", %{"id" => id}, socket),
    do: {:noreply, assign(socket, fragt: String.to_integer(id))}

  def handle_event("doch_nicht", _, socket), do: {:noreply, assign(socket, fragt: nil)}

  def handle_event("entfernen", %{"id" => id}, socket) do
    Displays.entfernen(String.to_integer(id))
    {:noreply, socket |> assign(fragt: nil) |> put_flash(:info, "Display entfernt. Sein Schlüssel gilt nicht mehr.") |> laden()}
  end

  def handle_event("layout_neu", _, socket) do
    Layout.anlegen("Neues Layout")
    {:noreply, laden(socket)}
  end

  def handle_event("layout_aendern", %{"_id" => id} = p, socket) do
    with %{} = l <- Layout.hole(id), {:ok, _} <- Layout.aendern(l, p) do
      {:noreply, socket |> clear_flash() |> laden()}
    else
      _ -> {:noreply, socket |> put_flash(:error, "Ein Layout braucht einen Namen mit höchstens 40 Zeichen.") |> laden()}
    end
  end

  def handle_event("layout_kopieren", %{"id" => id}, socket) do
    if l = Layout.hole(id), do: Layout.kopieren(l)
    {:noreply, laden(socket)}
  end

  def handle_event("layout_loeschen", %{"id" => id}, socket) do
    if l = Layout.hole(id), do: Layout.loeschen(l)
    {:noreply, socket |> assign(fragt: nil) |> laden()}
  end

  def handle_event("layout_fragen", %{"id" => id}, socket), do: {:noreply, assign(socket, fragt: {:layout, id})}

  def handle_event("schalten_aendern", %{"_id" => id} = p, socket) do
    d = Displays.hole(id)
    # beim ersten Einschalten ist das Themenfeld noch nicht zu sehen
    p = if d && d.thema == "", do: Map.put_new(p, "thema", "familyhub/bildschirm"), else: p

    case d && Displays.schalten_aendern(d, p) do
      {:error, text} -> {:noreply, assign(socket, schaltfehler: {id, text})}
      _ -> {:noreply, socket |> assign(schaltfehler: nil) |> laden()}
    end
  end

  def handle_event("schalten", %{"id" => id, "an" => an}, socket) do
    Schalter.schalten(String.to_integer(id), an == "true")
    {:noreply, laden(socket)}
  end

  def handle_event("mqtt", p, socket),
    do: {:noreply, socket |> assign(prueft: true, mqttfehler: nil) |> start_async(:mqtt, fn -> Mqtt.speichern(p) end)}

  @impl true
  def handle_async(:mqtt, {:ok, {:ok, text}}, socket),
    do: {:noreply, socket |> assign(prueft: false) |> clear_flash() |> put_flash(:info, text) |> laden()}

  def handle_async(:mqtt, {:ok, {:error, text}}, socket), do: {:noreply, assign(socket, prueft: false, mqttfehler: text)}

  def handle_async(:mqtt, _, socket),
    do: {:noreply, assign(socket, prueft: false, mqttfehler: "Das hat nicht geklappt. Bitte noch einmal versuchen.")}

  defp laden(socket) do
    liste =
      for d <- Displays.liste() do
        %{
          d: d,
          an: Displays.verbunden?(d.id),
          werte: Laufzeit.werte(d.id),
          stand: d |> Displays.stand() |> Jason.encode!()
        }
      end

    assign(socket, liste: liste, layouts: Layout.liste(), mqtt: Mqtt.einstellungen(), lage: Mqtt.lage())
  end

  defp zuletzt(nil, _), do: "noch nie verbunden"

  defp zuletzt(t, zone),
    do: "zuletzt verbunden " <> (t |> DateTime.shift_zone!(zone) |> Calendar.strftime("%d.%m.%Y %H:%M Uhr"))

  @impl true
  def render(assigns) do
    ~H"""
    <div class="kopf">
      <h1>Displays</h1>
      <p>Ein Display läuft in einem Browserfenster oder auf einem Raspberry Pi. Eingestellt wird alles hier.</p>
    </div>

    <section :for={x <- @liste} class="neu" id={"display-#{x.d.id}"}>
      <div class="reihe">
        <div class="weit">
          <h2>{x.d.name}</h2>
          <small>
            <span class={["lampe", x.an && "an"]}></span>
            {if x.an, do: "verbunden", else: zuletzt(x.d.zuletzt, @zone)}
          </small>
          <small :if={x.an && x.werte not in [nil, %{}]}>
            · Last {x.werte["last"]} · frei {x.werte["frei_mb"]} MiB · Swap {x.werte["swap_mb"]} MiB{if g = x.werte["grad"], do: " · #{g} °C"}
          </small>
        </div>
        <a class="knopf haupt" href={"/bildschirm/#{x.d.id}"} target="_blank">Im Browser öffnen</a>
        <button :if={@fragt != x.d.id} phx-click="fragen" phx-value-id={x.d.id}>Entfernen</button>
        <span :if={@fragt == x.d.id} class="reihe">
          Wirklich entfernen?
          <button class="haupt" phx-click="entfernen" phx-value-id={x.d.id}>Ja, entfernen</button>
          <button phx-click="doch_nicht">Nein</button>
        </span>
      </div>
      <div class="zwei">
        <form id={"form-#{x.d.id}"} phx-change="aendern" phx-auto-recover="ignore" phx-submit="aendern">
          <input type="hidden" name="_id" value={x.d.id} />
          <label>
            Name <input type="text" name="name" value={x.d.name} maxlength="40" phx-debounce="blur" />
          </label>
          <label>
            Layout
            <select name="layout">
              <option value="auto">Automatisch nach Uhrzeit</option>
              <option :for={l <- @layouts} value={l.id} selected={to_string(l.id) == x.d.layout}>{l.name}</option>
            </select>
          </label>
          <label>
            Drehung des Bildes
            <select name="drehung">
              <option :for={g <- [0, 90, 180, 270]} value={g} selected={g == x.d.drehung}>{g} Grad</option>
            </select>
          </label>
          <p class="leise">Änderungen wirken sofort. Steht das Bild auf dem Kopf, nimm 270 statt 90 Grad.</p>
        </form>
        <div class="vorschau" id={"vorschau-#{x.d.id}"} phx-hook="Vorschau" data-stand={x.stand}>
          <div id={"buehne-#{x.d.id}"} phx-update="ignore" class="buehne"></div>
        </div>
      </div>
      <div class="gr">
        <div class="reihe">
          <h3 class="weit">Bildschirm schalten</h3>
          <small>Zustand: <b>{if Schalter.an?(x.d.id), do: "an", else: "aus"}</b></small>
          <button :if={x.d.mqtt_an} phx-click="schalten" phx-value-id={x.d.id} phx-value-an={to_string(!x.d.gewollt)}>
            {if x.d.gewollt, do: "Ausschalten testen", else: "Einschalten testen"}
          </button>
        </div>
        <form id={"schalten-#{x.d.id}"} class="stapel" phx-change="schalten_aendern" phx-auto-recover="ignore" phx-submit="schalten_aendern">
          <input type="hidden" name="_id" value={x.d.id} />
          <input type="hidden" name="mqtt_an" value="false" />
          <label class="q">
            Per MQTT schalten <input type="checkbox" class="schalter" name="mqtt_an" value="true" checked={x.d.mqtt_an} />
          </label>
          <div :if={x.d.mqtt_an} class="zeile">
            <label>Thema <input type="text" name="thema" value={x.d.thema} phx-debounce="blur" /></label>
            <label>Nachricht für an <input type="text" name="wert_an" value={x.d.wert_an} phx-debounce="blur" /></label>
            <label>Nachricht für aus <input type="text" name="wert_aus" value={x.d.wert_aus} phx-debounce="blur" /></label>
            <label>
              Ausschalten verzögern (Minuten)
              <input type="number" name="verzoegerung" min="0" max="120" value={x.d.verzoegerung} phx-debounce="blur" />
            </label>
            <label>
              Nach Neustart des Servers
              <select name="nach_start">
                <option :for={{w, t} <- [{"an", "Eingeschaltet"}, {"aus", "Ausgeschaltet"}, {"letzter", "Letzter Zustand"}]} value={w} selected={w == x.d.nach_start}>{t}</option>
              </select>
            </label>
          </div>
          <p :if={x.d.mqtt_an} class="leise">Rückmeldung des Zustands auf <b>{x.d.thema}/status</b></p>
          <input type="hidden" name="ruhe" value="false" />
          <label class="q">
            Nachtruhe: Bildschirm bleibt aus <input type="checkbox" class="schalter" name="ruhe" value="true" checked={x.d.ruhe} />
          </label>
          <div :if={x.d.ruhe} class="reihe">
            <input type="time" name="ruhe_von" value={x.d.ruhe_von} aria-label="Ruhe von" /> bis
            <input type="time" name="ruhe_bis" value={x.d.ruhe_bis} aria-label="Ruhe bis" />
          </div>
          <label :if={x.d.mqtt_an or x.d.ruhe}>
            Was wird geschaltet? (nur am Raspberry Pi)
            <select name="schaltart">
              <option :for={{w, t} <- [{"cec", "Fernseher per CEC und Bildsignal"}, {"signal", "Nur Bildsignal, für Monitore ohne CEC"}]} value={w} selected={w == x.d.schaltart}>{t}</option>
            </select>
          </label>
          <p :if={@schaltfehler && elem(@schaltfehler, 0) == to_string(x.d.id)} class="fehlertext" role="alert">{elem(@schaltfehler, 1)}</p>
        </form>
      </div>
    </section>

    <section class="neu">
      <h2>MQTT-Broker</h2>
      <p class="leise">
        Einmal für alle Displays, damit z. B. ein Bewegungsmelder den Bildschirm schaltet. Der Benutzer darf derselbe sein wie bei anderen Geräten.
      </p>
      <small>
        <span class={["lampe", @lage == :verbunden && "an"]}></span>
        {case @lage do
          :verbunden -> "verbunden mit #{@mqtt["host"]}"
          :aus -> "nicht eingerichtet"
          {:fehler, t} -> t
        end}
      </small>
      <form id="mqtt" class="zeile" phx-submit="mqtt">
        <div class="felder" id="f-mqtt" phx-update="ignore">
          <label>Adresse <input type="text" name="host" value={@mqtt["host"]} placeholder="z. B. 192.168.1.10" /></label>
          <label>Port <input type="number" name="port" value={@mqtt["port"]} min="1" max="65535" /></label>
          <label>Benutzer <input type="text" name="user" value={@mqtt["user"]} autocomplete="off" /></label>
          <label>
            Passwort
            <input type="password" name="passwort" autocomplete="new-password" placeholder={@mqtt["passwort"] && "gespeichert, leer lassen"} />
          </label>
          <label class="q">
            In Home Assistant als Schalter anlegen <input type="checkbox" class="schalter" name="ha" value="true" checked={@mqtt["ha"]} />
          </label>
        </div>
        <button class="haupt" disabled={@prueft}>{if @prueft, do: "Prüfe …", else: "Prüfen und speichern"}</button>
      </form>
      <p :if={@mqttfehler} class="fehlertext" role="alert">{@mqttfehler}</p>
    </section>

    <section class="neu">
      <h2>Layouts und Zeiten</h2>
      <p class="leise">
        Ohne Zeitfenster gilt ein Layout immer. Mit Zeitfenster hat es in dieser Zeit Vorrang, wenn das Display auf „Automatisch“ steht.
      </p>
      <div>
        <div :for={l <- @layouts} class="layoutzeile" id={"layout-#{l.id}"}>
          <form id={"layoutform-#{l.id}"} class="reihe weit" phx-change="layout_aendern" phx-auto-recover="ignore" phx-submit="layout_aendern">
            <input type="hidden" name="_id" value={l.id} />
            <input type="text" name="name" value={l.name} maxlength="40" aria-label="Name" phx-debounce="blur" />
            <input type="time" name="von" value={l.von} aria-label="Von" /> bis
            <input type="time" name="bis" value={l.bis} aria-label="Bis" />
          </form>
          <button phx-click="layout_kopieren" phx-value-id={l.id}>Kopieren</button>
          <button :if={length(@layouts) > 1 and @fragt != {:layout, "#{l.id}"}} phx-click="layout_fragen" phx-value-id={l.id}>
            Löschen
          </button>
          <button :if={@fragt == {:layout, "#{l.id}"}} class="haupt" phx-click="layout_loeschen" phx-value-id={l.id}>
            Wirklich löschen
          </button>
        </div>
      </div>
      <div class="reihe"><button phx-click="layout_neu">Layout hinzufügen</button></div>
    </section>

    <section class="neu">
      <h2>Display im Browser anlegen</h2>
      <p class="leise">Ohne Raspberry Pi. Nach dem Anlegen „Im Browser öffnen“ wählen und das Fenster auf den gewünschten Monitor ziehen.</p>
      <form id="im-browser" phx-submit="im_browser" class="zeile">
        <label>Name <input type="text" name="name" placeholder="z. B. Testmonitor" maxlength="40" required /></label>
        <button class="haupt">Anlegen</button>
      </form>
    </section>

    <section class="neu">
      <h2>Raspberry Pi koppeln</h2>
      <p class="leise">Das neue Gerät zeigt nach dem Einschalten einen sechsstelligen Code.</p>
      <p :if={@fehler} class="meldung fehler" role="alert">{@fehler}</p>
      <form id="koppeln" phx-submit="koppeln" class="zeile">
        <label>Code <input type="text" name="code" inputmode="numeric" autocomplete="off" maxlength="7" required /></label>
        <label>Name <input type="text" name="name" placeholder="z. B. Küche" maxlength="40" required /></label>
        <button class="haupt">Koppeln</button>
      </form>
    </section>
    """
  end
end
