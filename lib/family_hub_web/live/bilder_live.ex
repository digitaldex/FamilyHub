defmodule FamilyHubWeb.BilderLive do
  use FamilyHubWeb, :live
  alias FamilyHub.{Bilder, Displays}

  @impl true
  def mount(_, _, socket) do
    if connected?(socket), do: Displays.abonnieren()

    {:ok,
     socket
     |> assign(seite: :bilder, fragt: nil, nachweis: Map.new(Bilder.mitgeliefert(), &{&1["schluessel"], &1}))
     |> allow_upload(:foto,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 10,
       max_file_size: 30_000_000,
       auto_upload: true,
       progress: &fertig/3
     )
     |> laden()}
  end

  defp fertig(:foto, eintrag, socket) do
    if eintrag.done? do
      ergebnis = consume_uploaded_entry(socket, eintrag, &{:ok, Bilder.hinzufuegen(&1.path, eintrag.client_name)})

      socket =
        case ergebnis do
          {:ok, b} -> put_flash(socket, :info, "„#{b.name}“ ist dabei.")
          {:error, text} -> put_flash(socket, :error, text)
        end

      {:noreply, laden(socket)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info(_, socket), do: {:noreply, socket}

  @impl true
  def handle_event("einstellen", p, socket) do
    Bilder.einstellungen_speichern(p)
    {:noreply, laden(socket)}
  end

  def handle_event("naechstes", _, socket) do
    Bilder.naechstes()
    {:noreply, laden(socket)}
  end

  def handle_event("bild", %{"_id" => id} = p, socket) do
    if b = Bilder.hole(id), do: Bilder.aendern(b, p)
    {:noreply, laden(socket)}
  end

  def handle_event("hochladen", _, socket), do: {:noreply, socket}
  def handle_event("fragen", %{"id" => id}, socket), do: {:noreply, assign(socket, fragt: id)}

  def handle_event("entfernen", %{"id" => id}, socket) do
    if b = Bilder.hole(id), do: Bilder.entfernen(b)
    {:noreply, socket |> assign(fragt: nil) |> laden()}
  end

  defp laden(socket) do
    {gerade, _} = Bilder.aktuell(Displays.ortszeit())
    assign(socket, bilder: Bilder.liste(), e: Bilder.einstellungen(), gerade: gerade)
  end

  defp fehler(:too_large), do: "Das Foto ist größer als 30 MB."
  defp fehler(:too_many_files), do: "Bitte höchstens 10 Fotos auf einmal."
  defp fehler(:not_accepted), do: "Bitte JPG, PNG oder WebP verwenden."
  defp fehler(_), do: "Das Hochladen hat nicht geklappt."

  @impl true
  def render(assigns) do
    ~H"""
    <div class="kopf">
      <h1>Hintergründe</h1>
      <p>Gelten für alle Displays. Fotos werden im Hochformat zugeschnitten und an die Farbstimmung der Serie angeglichen.</p>
    </div>

    <section class="neu">
      <form id="bildwechsel" class="zeile" phx-change="einstellen" phx-auto-recover="ignore" phx-submit="einstellen">
        <label>
          Wechsel
          <select name="wechsel"><option :for={{t, w} <- Bilder.wechsel()} value={w} selected={w == @e["wechsel"]}>{t}</option></select>
        </label>
        <label>
          Reihenfolge
          <select name="folge"><option :for={f <- Bilder.folgen()} selected={f == @e["folge"]}>{f}</option></select>
        </label>
        <label>
          <span>Abdunkeln: <b>{@e["dunkel"]} %</b></span>
          <input type="range" name="dunkel" min="0" max="75" step="5" value={@e["dunkel"]} phx-debounce="250" />
        </label>
        <label>
          <span>Fotos farblich angleichen: <b>{@e["ton"]} %</b></span>
          <input type="range" name="ton" min="0" max="100" step="10" value={@e["ton"]} phx-debounce="400" />
        </label>
      </form>
      <div class="reihe"><button phx-click="naechstes">Nächstes Bild</button></div>
    </section>

    <section class="neu">
      <h2>Eigene Fotos</h2>
      <form id="hochladen" phx-change="hochladen" phx-submit="hochladen">
        <.live_file_input upload={@uploads.foto} aria-label="Fotos auswählen" />
      </form>
      <p :for={x <- @uploads.foto.entries}>{x.client_name}: {x.progress} %
        <span :for={f <- upload_errors(@uploads.foto, x)} class="fehlertext">{fehler(f)}</span>
      </p>
      <p :for={f <- upload_errors(@uploads.foto)} class="fehlertext" role="alert">{fehler(f)}</p>
      <p class="leise">Aufnahmeort und andere Zusatzangaben werden beim Hochladen entfernt.</p>
    </section>

    <div class="gal">
      <figure :for={b <- @bilder} class={!b.an && "off"} id={"bild-#{b.id}"}>
        <img src={"/anzeige/" <> Bilder.datei(b, @e["ton"])} alt={b.name} loading="lazy" />
        <figcaption>
          <strong>{b.name}</strong> <small :if={Bilder.datei(b, @e["ton"]) == @gerade}>· gerade zu sehen</small>
          <small :if={n = @nachweis[b.schluessel]["urheber"]}>
            <a href={@nachweis[b.schluessel]["quelle"]} target="_blank" rel="noreferrer">{n}</a>, {@nachweis[b.schluessel]["lizenz"]}
          </small>
        </figcaption>
        <form id={"bildform-#{b.id}"} class="reihe" phx-change="bild" phx-auto-recover="ignore">
          <input type="hidden" name="_id" value={b.id} />
          <select name="zeit" class="weit" aria-label="Tageszeit"><option :for={z <- Bilder.zeiten()} selected={z == b.zeit}>{z}</option></select>
          <input type="checkbox" class="schalter" name="an" value="true" checked={b.an} aria-label={"#{b.name} verwenden"} />
        </form>
        <button :if={b.art == "eigen" and @fragt != to_string(b.id)} phx-click="fragen" phx-value-id={b.id}>Entfernen</button>
        <button :if={b.art == "eigen" and @fragt == to_string(b.id)} class="haupt" phx-click="entfernen" phx-value-id={b.id}>Wirklich entfernen</button>
      </figure>
    </div>
    """
  end
end
