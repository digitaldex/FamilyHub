defmodule FamilyHubWeb.EinstellungenLive do
  use FamilyHubWeb, :live
  alias FamilyHub.{Sicherung, Zugang}

  @impl true
  def mount(_, _, socket) do
    {:ok,
     socket
     |> assign(seite: :einstellungen, allgemein: Zugang.allgemein())
     |> allow_upload(:datei, accept: ~w(.json), max_entries: 1, max_file_size: 200_000_000)}
  end

  @impl true
  def handle_event("speichern", p, socket) do
    case Zugang.allgemein_speichern(p) do
      :ok -> {:noreply, socket |> sagen(:info, "Gespeichert.") |> assign(allgemein: Zugang.allgemein())}
      {:error, text} -> {:noreply, sagen(socket, :error, text)}
    end
  end

  def handle_event("gewaehlt", _, socket), do: {:noreply, socket}

  def handle_event("einspielen", %{"passwort" => pw}, socket) do
    case consume_uploaded_entries(socket, :datei, fn %{path: p}, _ -> {:ok, Sicherung.einspielen(File.read!(p), pw)} end) do
      [:ok] -> {:noreply, socket |> sagen(:info, "Die Sicherung ist eingespielt.") |> assign(allgemein: Zugang.allgemein())}
      [{:error, text}] -> {:noreply, sagen(socket, :error, text)}
      [] -> {:noreply, sagen(socket, :error, "Bitte zuerst eine Datei auswählen.")}
    end
  end

  defp sagen(socket, art, text), do: socket |> clear_flash() |> put_flash(art, text)

  @impl true
  def render(assigns) do
    ~H"""
    <div class="kopf">
      <h1>Einstellungen</h1>
      <p>Gelten für alle Displays.</p>
    </div>
    <section class="neu">
      <form id="allgemein" phx-submit="speichern" class="zeile">
        <.sprache_und_zone sprache={@allgemein.sprache} zeitzone={@allgemein.zeitzone} />
        <button class="haupt">Speichern</button>
      </form>
    </section>
    <section class="neu">
      <h2>Einstellungen sichern</h2>
      <p class="leise">
        Eine Datei mit allem, was du eingerichtet hast, auch Kalender-Links, WLAN- und MQTT-Passwort und eigene Fotos. Sie ist mit dem Passwort verschlüsselt, das du hier wählst. Ohne dieses Passwort lässt sie sich nicht mehr öffnen.
      </p>
      <form id="sichern" method="post" action="/sicherung" class="zeile">
        <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
        <label>Passwort für die Datei, mindestens 10 Zeichen <input type="password" name="passwort" minlength="10" autocomplete="new-password" required /></label>
        <button class="haupt">Herunterladen</button>
      </form>
      <h3>Sicherung einspielen</h3>
      <p class="leise">Ersetzt Layouts, Quellen, Displays und Bilder. Dein Zugang zum Backend bleibt, wie er ist.</p>
      <form id="einspielen" phx-change="gewaehlt" phx-submit="einspielen" class="zeile">
        <label>Datei <.live_file_input upload={@uploads.datei} /></label>
        <label id="f-einspielen" phx-update="ignore">Passwort der Datei <input type="password" name="passwort" autocomplete="off" required /></label>
        <button phx-disable-with="Wird eingespielt …">Einspielen und ersetzen</button>
      </form>
    </section>
    <section class="neu">
      <h2>Zugang</h2>
      <p>Angemeldet als <strong>{@benutzer.name}</strong></p>
      <form id="passwort" method="post" action="/passwort" class="zeile">
        <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
        <label>Bisheriges Passwort <input type="password" name="alt" autocomplete="current-password" required /></label>
        <label>Neues Passwort <input type="password" name="passwort" minlength="10" autocomplete="new-password" required /></label>
        <label>Wiederholen <input type="password" name="wiederholung" minlength="10" autocomplete="new-password" required /></label>
        <button>Passwort ändern</button>
      </form>
      <form method="post" action="/abmelden">
        <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
        <button>Abmelden</button>
      </form>
    </section>
    <p class="leise">
      FamilyHub {System.get_env("VERSION", "lokal")} · freie Software unter der AGPL-3.0 ·
      <a href="https://github.com/digitaldex/FamilyHub" target="_blank" rel="noreferrer">Quellcode</a>
    </p>
    """
  end
end
