defmodule FamilyHubWeb.HomeAssistantTeil do
  @moduledoc "Abschnitt „Home Assistant“ auf der Seite „Quellen“"
  use Phoenix.LiveComponent
  alias FamilyHub.{Daten, HomeAssistant}

  @impl true
  def update(_, socket) do
    {:ok, socket |> assign_new(:treffer, fn -> nil end) |> assign_new(:fehler, fn -> nil end) |> assign_new(:arbeitet, fn -> nil end) |> assign_new(:fragt, fn -> false end) |> laden()}
  end

  defp laden(socket) do
    staende = for w <- (Daten.hole(:werte) || %{werte: []}).werte, into: %{}, do: {w.id, w}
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

  def handle_event("fragen", _, socket), do: {:noreply, assign(socket, fragt: true)}

  def handle_event("trennen", _, socket) do
    HomeAssistant.trennen()
    {:noreply, socket |> assign(fragt: false, treffer: nil) |> laden()}
  end

  @impl true
  def handle_async(:verbinden, {:ok, {:ok, _}}, socket), do: {:noreply, socket |> assign(arbeitet: nil) |> laden()}
  def handle_async(:suchen, {:ok, {:ok, l}}, socket), do: {:noreply, assign(socket, arbeitet: nil, treffer: l)}
  def handle_async(_, {:ok, {:error, t}}, socket), do: {:noreply, assign(socket, arbeitet: nil, fehler: if(is_binary(t), do: t, else: "Nicht gefunden."))}
  def handle_async(_, _, socket), do: {:noreply, assign(socket, arbeitet: nil, fehler: "Das hat nicht geklappt. Bitte noch einmal versuchen.")}

  defp stand(nil), do: "wird abgefragt"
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
      <div :if={@e["url"] != ""} class="reihe">
        <button :if={!@fragt} phx-click="fragen" phx-target={@myself}>Home Assistant entfernen</button>
        <button :if={@fragt} class="haupt" phx-click="trennen" phx-target={@myself}>Wirklich entfernen, samt Werten</button>
      </div>
    </section>
    """
  end
end
