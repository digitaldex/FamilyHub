defmodule FamilyHubWeb.HomeAssistantTeil do
  @moduledoc "Abschnitt „Home Assistant“ auf der Seite „Quellen“"
  use Phoenix.LiveComponent
  alias FamilyHub.{Daten, HomeAssistant}

  @impl true
  def update(_, socket) do
    {:ok, socket |> assign_new(:treffer, fn -> nil end) |> assign_new(:ztreffer, fn -> nil end) |> assign_new(:fehler, fn -> nil end) |> assign_new(:arbeitet, fn -> nil end) |> assign_new(:fragt, fn -> false end) |> laden()}
  end

  defp laden(socket) do
    daten = Daten.hole(:werte) || %{werte: [], zustaende: []}
    staende = for w <- daten.werte ++ daten.zustaende, into: %{}, do: {w.id, w}
    assign(socket, e: HomeAssistant.einstellungen(), lage: HomeAssistant.lage(), staende: staende)
  end

  @impl true
  def handle_event("verbinden", p, socket),
    do: {:noreply, socket |> assign(arbeitet: :verbinden, fehler: nil) |> start_async(:verbinden, fn -> HomeAssistant.verbinden(p) end)}

  def handle_event("suchen", %{"text" => t}, socket),
    do: {:noreply, socket |> assign(arbeitet: :suchen, fehler: nil) |> start_async(:suchen, fn -> HomeAssistant.suchen(t) end)}

  def handle_event("dazu", %{"entity" => e, "name" => n, "einheit" => u}, socket) do
    case HomeAssistant.wert_dazu(e, n, u) do
      :ok -> {:noreply, socket |> assign(treffer: nil, fehler: nil) |> laden()}
      {:error, t} -> {:noreply, assign(socket, fehler: t)}
    end
  end

  def handle_event("wert", %{"_id" => id} = p, socket) do
    HomeAssistant.wert_aendern(String.to_integer(id), p)
    {:noreply, laden(socket)}
  end

  def handle_event("weg", %{"id" => id}, socket) do
    HomeAssistant.wert_weg(String.to_integer(id))
    {:noreply, laden(socket)}
  end

  def handle_event("zsuchen", %{"text" => t}, socket),
    do: {:noreply, socket |> assign(arbeitet: :zsuchen, fehler: nil) |> start_async(:zsuchen, fn -> HomeAssistant.suchen(t, "binary_sensor.", 30) end)}

  # Die Treffer bleiben stehen, meist kommen mehrere Fenster nacheinander dazu
  def handle_event("zdazu", %{"entity" => e, "name" => n, "einheit" => u, "klasse" => k}, socket) do
    case HomeAssistant.zustand_dazu(e, n, u, k) do
      :ok -> {:noreply, socket |> assign(ztreffer: Enum.reject(socket.assigns.ztreffer || [], &(&1.entity == e)), fehler: nil) |> laden()}
      {:error, t} -> {:noreply, assign(socket, fehler: t)}
    end
  end

  def handle_event("zfertig", _, socket), do: {:noreply, assign(socket, ztreffer: nil)}

  def handle_event("zustand", %{"_id" => id} = p, socket) do
    HomeAssistant.zustand_aendern(String.to_integer(id), p)
    {:noreply, laden(socket)}
  end

  def handle_event("zweg", %{"id" => id}, socket) do
    HomeAssistant.zustand_weg(String.to_integer(id))
    {:noreply, laden(socket)}
  end

  def handle_event("fragen", _, socket), do: {:noreply, assign(socket, fragt: true)}

  def handle_event("trennen", _, socket) do
    HomeAssistant.trennen()
    {:noreply, socket |> assign(fragt: false, treffer: nil, ztreffer: nil) |> laden()}
  end

  @impl true
  def handle_async(:verbinden, {:ok, {:ok, _}}, socket), do: {:noreply, socket |> assign(arbeitet: nil) |> laden()}
  def handle_async(:suchen, {:ok, {:ok, l}}, socket), do: {:noreply, assign(socket, arbeitet: nil, treffer: l)}
  def handle_async(:zsuchen, {:ok, {:ok, l}}, socket), do: {:noreply, assign(socket, arbeitet: nil, ztreffer: l)}
  def handle_async(_, {:ok, {:error, t}}, socket), do: {:noreply, assign(socket, arbeitet: nil, fehler: if(is_binary(t), do: t, else: "Nicht gefunden."))}
  def handle_async(_, _, socket), do: {:noreply, assign(socket, arbeitet: nil, fehler: "Das hat nicht geklappt. Bitte noch einmal versuchen.")}

  defp stand(nil), do: "wird abgefragt"
  defp stand(%{aktiv: nil}), do: "kein Wert"
  defp stand(%{aktiv: a, art: "Fenster"}), do: if(a, do: "jetzt offen", else: "jetzt zu")
  defp stand(%{aktiv: a}), do: if(a, do: "wird gerade angezeigt", else: "gerade nichts zu melden")
  defp stand(%{wert: nil}), do: "kein Wert"
  defp stand(%{wert: w, einheit: e}), do: String.trim("jetzt #{if is_number(w), do: zahl(w), else: w} #{e}")

  # 2000.0 -> "2000", 6.4 -> "6,4", nie "2.0e3"
  defp zahl(n), do: :erlang.float_to_binary(n / 1, [:compact, decimals: 3]) |> String.trim_trailing(".0") |> String.replace(".", ",")

  @impl true
  def render(assigns) do
    ~H"""
    <section class="neu" id="home-assistant">
      <h2>Home Assistant</h2>
      <p class="leise">Einzelne Messwerte anzeigen, z. B. den Stromverbrauch oder die Außentemperatur. FamilyHub liest nur und schaltet nichts.</p>
      <small>
        <span class={["lampe", @lage == :verbunden && "an"]}></span>
        {case @lage do
          :verbunden -> "verbunden mit #{@e["url"]}"
          :aus -> "nicht eingerichtet"
          {:fehler, t} -> t
        end}
      </small>
      <form id="ha-verbinden" class="zeile" phx-submit="verbinden" phx-target={@myself}>
        <div class="felder" id="f-ha" phx-update="ignore">
          <label>Adresse <input type="text" name="url" value={@e["url"]} placeholder="http://homeassistant.local:8123" required /></label>
          <label>
            Zugangsschlüssel
            <input type="password" name="token" autocomplete="off" placeholder={@e["token"] && "gespeichert, leer lassen"} />
          </label>
        </div>
        <button class="haupt" disabled={@arbeitet == :verbinden}>{if @arbeitet == :verbinden, do: "Prüfe …", else: "Prüfen und speichern"}</button>
      </form>
      <p class="leise">
        Schlüssel anlegen: in Home Assistant auf dein Profil (unten links), Reiter „Sicherheit“, „Langlebige Zugriffstoken“. Am besten mit einem eigenen Benutzer ohne Administratorrechte.
      </p>
      <p :if={@fehler} class="fehlertext" role="alert">{@fehler}</p>

      <div :for={w <- @e["werte"]} class="quelle" id={"wert-#{w["id"]}"}>
        <form id={"wertform-#{w["id"]}"} class="zeile weit" phx-change="wert" phx-auto-recover="ignore" phx-submit="wert" phx-target={@myself}>
          <input type="hidden" name="_id" value={w["id"]} />
          <label>Name <input type="text" name="name" value={w["name"]} maxlength="30" phx-debounce="blur" /></label>
          <label>
            Symbol
            <select name="symbol"><option :for={s <- HomeAssistant.symbole()} value={s} selected={s == w["symbol"]}>{s}</option></select>
          </label>
          <label>
            Nachkommastellen
            <select name="stellen"><option :for={n <- 0..3} value={n} selected={n == w["stellen"]}>{n}</option></select>
          </label>
          <label>Farbig ab <input type="text" name="grenze" value={w["grenze"] && zahl(w["grenze"])} inputmode="decimal" placeholder="nie" phx-debounce="blur" /></label>
          <label>Farbe <input type="color" name="farbe" value={w["farbe"]} /></label>
        </form>
        <button phx-click="weg" phx-value-id={w["id"]} phx-target={@myself}>Entfernen</button>
        <small class="ganz">{w["entity"]} · {stand(@staende[w["id"]])}</small>
      </div>

      <form :if={@e["url"] != ""} id="ha-suchen" class="zeile" phx-submit="suchen" phx-target={@myself}>
        <div class="felder" id="f-hasuche" phx-update="ignore">
          <label>Wert hinzufügen <input type="text" name="text" placeholder="z. B. Außentemperatur" required /></label>
        </div>
        <button disabled={@arbeitet == :suchen}>{if @arbeitet == :suchen, do: "Suche …", else: "Suchen"}</button>
      </form>
      <p :if={@treffer == []}>Nichts gefunden.</p>
      <div :if={@treffer not in [nil, []]} class="stapel">
        <button :for={t <- @treffer} class="treffer" phx-click="dazu" phx-value-entity={t.entity} phx-value-name={t.name} phx-value-einheit={t.einheit} phx-target={@myself}>
          {t.name} <small>{t.entity} · {t.stand}</small>
        </button>
      </div>
      <h3 :if={@e["url"] != ""}>Zustände für die Statusleiste</h3>
      <p :if={@e["url"] != ""} class="leise">
        Offene Fenster, die Alarmanlage oder „Waschmaschine fertig“. Bei einem Gerät wählst du seinen Betriebszustand oder, falls es keinen gibt, den Leistungssensor in Watt. Steht bei einem geschlossenen Fenster „jetzt offen“, meldet der Sensor umgekehrt.
      </p>
      <div :for={z <- @e["zustaende"]} class="quelle" id={"zustand-#{z["id"]}"}>
        <form id={"zustandform-#{z["id"]}"} class="zeile weit" phx-change="zustand" phx-auto-recover="ignore" phx-submit="zustand" phx-target={@myself}>
          <input type="hidden" name="_id" value={z["id"]} />
          <label>Text <input type="text" name="name" value={z["name"]} maxlength="30" phx-debounce="blur" /></label>
          <label>
            Art
            <select name="art"><option :for={a <- HomeAssistant.arten()} value={a} selected={a == z["art"]}>{a}</option></select>
          </label>
          <label>
            Symbol
            <select name="symbol"><option :for={s <- HomeAssistant.zustandssymbole()} value={s} selected={s == z["symbol"]}>{s}</option></select>
          </label>
          <label>Farbe <input type="color" name="farbe" value={z["farbe"]} /></label>
        </form>
        <button phx-click="zweg" phx-value-id={z["id"]} phx-target={@myself}>Entfernen</button>
        <small class="ganz">{z["entity"]} · {stand(@staende[z["id"]])}</small>
      </div>
      <form :if={@e["url"] != ""} id="ha-zsuchen" class="zeile" phx-submit="zsuchen" phx-target={@myself}>
        <div class="felder" id="f-hazsuche" phx-update="ignore">
          <label>Zustand hinzufügen <input type="text" name="text" placeholder="z. B. Fenster" required /></label>
        </div>
        <button disabled={@arbeitet == :zsuchen}>{if @arbeitet == :zsuchen, do: "Suche …", else: "Suchen"}</button>
      </form>
      <p :if={@ztreffer == []}>Nichts (mehr) gefunden.</p>
      <div :if={@ztreffer not in [nil, []]} class="stapel">
        <button :for={t <- @ztreffer} class="treffer" phx-click="zdazu" phx-value-entity={t.entity} phx-value-name={t.name} phx-value-einheit={t.einheit} phx-value-klasse={t.klasse} phx-target={@myself}>
          {t.name} <small>{t.entity} · {t.stand}</small>
        </button>
        <button phx-click="zfertig" phx-target={@myself}>Fertig</button>
      </div>
      <div :if={@e["url"] != ""} class="reihe">
        <button :if={!@fragt} phx-click="fragen" phx-target={@myself}>Home Assistant entfernen</button>
        <button :if={@fragt} class="haupt" phx-click="trennen" phx-target={@myself}>Wirklich entfernen, samt Werten</button>
      </div>
    </section>
    """
  end
end
