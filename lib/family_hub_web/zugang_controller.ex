defmodule FamilyHubWeb.ZugangController do
  use FamilyHubWeb, :controller
  import Phoenix.Component, only: [sigil_H: 2]
  alias FamilyHub.{Laufzeit, Zugang}

  def einrichtung(conn, _), do: wenn_offen(conn, fn -> assistent(conn, %{}, nil) end)

  def einrichten(conn, p) do
    wenn_offen(conn, fn ->
      case Zugang.einrichten(p) do
        {:ok, b} -> anmelden_als(conn, b)
        {:error, text} -> conn |> put_status(422) |> assistent(p, text)
      end
    end)
  end

  def anmelden(conn, _) do
    cond do
      not Zugang.eingerichtet?() -> redirect(conn, to: "/einrichtung")
      Zugang.aus_sitzung(get_session(conn)) -> redirect(conn, to: "/")
      true -> formular(conn, "", nil)
    end
  end

  def anmeldung(conn, p) do
    ip = conn.remote_ip

    if Laufzeit.gesperrt?(ip) do
      conn
      |> put_status(429)
      |> formular(p["name"], "Zu viele Fehlversuche. Bitte in 5 Minuten noch einmal versuchen.")
    else
      case Zugang.anmelden(p["name"], p["passwort"]) do
        {:ok, b} ->
          Laufzeit.erfolg(ip)
          anmelden_als(conn, b)

        :error ->
          Laufzeit.fehlversuch(ip)
          conn |> put_status(401) |> formular(p["name"], "Benutzername oder Passwort stimmt nicht.")
      end
    end
  end

  def abmelden(conn, _),
    do: conn |> configure_session(drop: true) |> redirect(to: "/anmelden")

  def passwort(conn, p) do
    case Zugang.passwort_aendern(Zugang.aus_sitzung(get_session(conn)), p) do
      {:ok, b} -> conn |> sitzung(b) |> put_flash(:info, "Passwort geändert. Andere Geräte müssen sich neu anmelden.")
      {:error, text} -> put_flash(conn, :error, text)
    end
    |> redirect(to: "/einstellungen")
  end

  def sicherung(conn, %{"passwort" => pw}) when is_binary(pw) and byte_size(pw) >= 10 do
    tag = FamilyHub.Displays.ortszeit() |> Calendar.strftime("%Y-%m-%d")
    send_download(conn, {:binary, FamilyHub.Sicherung.erstellen(pw)}, filename: "familyhub-#{tag}.json", content_type: "application/json")
  end

  def sicherung(conn, _),
    do: conn |> put_flash(:error, "Das Passwort für die Sicherung braucht mindestens 10 Zeichen.") |> redirect(to: "/einstellungen")

  defp sitzung(conn, b) do
    Enum.reduce(Zugang.sitzung(b), configure_session(conn, renew: true), fn {k, v}, c -> put_session(c, k, v) end)
  end

  defp wenn_offen(conn, tun),
    do: if(Zugang.eingerichtet?(), do: redirect(conn, to: "/anmelden"), else: tun.())

  defp anmelden_als(conn, b) do
    conn |> sitzung(b) |> redirect(to: "/")
  end

  defp assistent(conn, p, fehler) do
    assigns = %{p: p, fehler: fehler}

    zeige(conn, ~H"""
    <main class="karte">
      <h1>Willkommen bei FamilyHub</h1>
      <p class="leise">Lege deinen Zugang an. Alles Weitere richtest du danach in der Oberfläche ein.</p>
      <p :if={@fehler} class="meldung fehler" role="alert">{@fehler}</p>
      <form method="post" action="/einrichtung">
        <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
        <label>
          Benutzername <input type="text" name="name" value={feldtext(@p["name"])} autocomplete="username" required />
        </label>
        <label>
          Passwort, mindestens 10 Zeichen
          <input type="password" name="passwort" minlength="10" autocomplete="new-password" required />
        </label>
        <label>
          Passwort wiederholen
          <input type="password" name="wiederholung" minlength="10" autocomplete="new-password" required />
        </label>
        <.sprache_und_zone sprache={feldtext(@p["sprache"], "de")} zeitzone={feldtext(@p["zeitzone"], "Europe/Berlin")} />
        <button class="haupt">Einrichten</button>
      </form>
    </main>
    """)
  end

  defp formular(conn, name, fehler) do
    assigns = %{name: feldtext(name), fehler: fehler}

    zeige(conn, ~H"""
    <main class="karte">
      <h1>Anmelden</h1>
      <p :if={@fehler} class="meldung fehler" role="alert">{@fehler}</p>
      <form method="post" action="/anmelden">
        <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
        <label>
          Benutzername <input type="text" name="name" value={@name} autocomplete="username" required />
        </label>
        <label>
          Passwort <input type="password" name="passwort" autocomplete="current-password" required />
        </label>
        <button class="haupt">Anmelden</button>
      </form>
    </main>
    """)
  end

  defp feldtext(w, sonst \\ ""), do: if(is_binary(w), do: w, else: sonst)

  defp zeige(conn, inhalt) do
    seite = FamilyHubWeb.Bausteine.grund(%{inner_content: inhalt, __changed__: nil})

    conn
    |> put_resp_content_type("text/html")
    |> send_resp(conn.status || 200, Phoenix.HTML.Safe.to_iodata(seite))
  end
end
