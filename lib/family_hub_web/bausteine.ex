defmodule FamilyHubWeb.Bausteine do
  @moduledoc "Seitenrahmen und wiederkehrende Teile des Backends."
  use Phoenix.Component

  def grund(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="de">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width,initial-scale=1" />
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <title>FamilyHub</title>
        <link rel="icon" href="/logo.svg" type="image/svg+xml" />
        <link rel="stylesheet" href="/backend.css" />
        <script defer src="/js/phoenix/phoenix.min.js">
        </script>
        <script defer src="/js/live_view/phoenix_live_view.min.js">
        </script>
        <script type="module" src="/backend.js">
        </script>
      </head>
      <body>{@inner_content}</body>
    </html>
    """
  end

  def rahmen(assigns) do
    ~H"""
    <div class="huelle">
      <nav aria-label="Bereiche">
        <b>FamilyHub</b>
        <.punkt ziel="/" aktiv={@seite == :editor} text="Editor">
          <path d="M5 2h14v20H5zM5 9h14M12 9v13" />
        </.punkt>
        <.punkt ziel="/quellen" aktiv={@seite == :quellen} text="Quellen">
          <path d="M3 5h18v16H3zM3 10h18M8 2v5M16 2v5" />
        </.punkt>
        <.punkt ziel="/bilder" aktiv={@seite == :bilder} text="Bilder">
          <path d="M3 4h18v16H3zM3 17l6-7 5 6 3-3 4 4M16 8h.01" />
        </.punkt>
        <.punkt ziel="/displays" aktiv={@seite == :displays} text="Displays">
          <path d="M3 4h18v13H3zM8 21h8M12 17v4" />
        </.punkt>
        <.punkt ziel="/einstellungen" aktiv={@seite == :einstellungen} text="Einstellungen">
          <circle cx="12" cy="12" r="3" /><path d="M12 2v4M12 18v4M2 12h4M18 12h4M5 5l3 3M16 16l3 3M5 19l3-3M16 8l3-3" />
        </.punkt>
      </nav>
      <main>
        {if assigns[:voll], do: @inner_content}
        <div :if={!assigns[:voll]} class="seite">
          <p :if={t = Phoenix.Flash.get(@flash, :info)} class="meldung" role="status">{t}</p>
          <p :if={t = Phoenix.Flash.get(@flash, :error)} class="meldung fehler" role="alert">{t}</p>
          {@inner_content}
        </div>
      </main>
    </div>
    """
  end

  attr :ziel, :string, required: true
  attr :aktiv, :boolean, required: true
  attr :text, :string, required: true
  slot :inner_block

  defp punkt(assigns) do
    ~H"""
    <.link navigate={@ziel} aria-current={@aktiv && "page"}>
      <svg viewBox="0 0 24 24" aria-hidden="true">{render_slot(@inner_block)}</svg>{@text}
    </.link>
    """
  end

  attr :sprache, :string, required: true
  attr :zeitzone, :string, required: true

  def sprache_und_zone(assigns) do
    ~H"""
    <label>
      Sprache der Anzeige
      <select name="sprache">
        <option :for={{k, n} <- FamilyHub.Zugang.sprachen()} value={k} selected={k == @sprache}>{n}</option>
      </select>
    </label>
    <label>
      Zeitzone
      <input type="text" name="zeitzone" value={@zeitzone} list="zonen" required />
    </label>
    <datalist id="zonen">
      <option :for={z <- ~w(Europe/Berlin Europe/Vienna Europe/Zurich Europe/London America/New_York)} value={z} />
    </datalist>
    """
  end
end
