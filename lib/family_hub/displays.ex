defmodule FamilyHub.Displays do
  @moduledoc "Gekoppelte Bildschirme: anlegen, ändern, sperren und ihren Bildschirminhalt zusammenstellen."
  import Ecto.Query
  alias FamilyHub.{Anzeige, Bilder, Daten, Layout, Repo, Zugang}

  defmodule Display do
    use Ecto.Schema
    import Ecto.Changeset

    schema "displays" do
      field :name, :string
      field :schluessel_hash, :binary, redact: true
      field :drehung, :integer, default: 90
      # "auto" (nach Uhrzeit) oder die Nummer eines Layouts
      field :layout, :string, default: "auto"
      field :zuletzt, :utc_datetime
      field :mqtt_an, :boolean, default: false
      field :thema, :string, default: ""
      field :wert_an, :string, default: "1"
      field :wert_aus, :string, default: "0"
      field :verzoegerung, :integer, default: 0
      field :schaltart, :string, default: "cec"
      field :nach_start, :string, default: "an"
      field :ruhe, :boolean, default: false
      field :ruhe_von, :string, default: "23:00"
      field :ruhe_bis, :string, default: "06:00"
      field :gewollt, :boolean, default: true
      timestamps(type: :utc_datetime)
    end

    def changeset(d, p) do
      d
      |> cast(p, [:name, :drehung, :layout])
      |> update_change(:name, &String.trim(&1 || ""))
      |> validate_required([:name], message: "Bitte einen Namen eingeben.")
      |> validate_length(:name, max: 40, message: "Höchstens 40 Zeichen.")
      |> validate_inclusion(:drehung, [0, 90, 180, 270])
      |> validate_format(:layout, ~r/^(auto|\d+)$/)
    end

    @uhr ~r/^([01]\d|2[0-3]):[0-5]\d$/

    def schalten(d, p) do
      d
      |> cast(p, [:mqtt_an, :thema, :wert_an, :wert_aus, :verzoegerung, :schaltart, :nach_start, :ruhe,:ruhe_von, :ruhe_bis], empty_values: [])
      |> update_change(:thema, &String.trim/1)
      |> update_change(:wert_an, &String.trim/1)
      |> update_change(:wert_aus, &String.trim/1)
      |> validate_format(:thema, ~r/^[^+#\x00]{0,200}$/u, message: "Das Thema darf kein + oder # enthalten.")
      |> validate_length(:wert_an, min: 1, max: 50, message: "Die Nachricht für „an“ fehlt.")
      |> validate_length(:wert_aus, min: 1, max: 50, message: "Die Nachricht für „aus“ fehlt.")
      |> validate_number(:verzoegerung, greater_than_or_equal_to: 0, less_than_or_equal_to: 120, message: "Verzögerung: 0 bis 120 Minuten.")
      |> validate_inclusion(:nach_start, ~w(an aus letzter))
      |> validate_inclusion(:schaltart, ~w(cec signal))
      |> validate_format(:ruhe_von, @uhr, message: "Bitte eine Uhrzeit angeben.")
      |> validate_format(:ruhe_bis, @uhr, message: "Bitte eine Uhrzeit angeben.")
      |> then(fn cs ->
        cond do
          get_field(cs, :mqtt_an) and get_field(cs, :thema) == "" -> add_error(cs, :thema, "Bitte ein Thema angeben.")
          get_field(cs, :wert_an) == get_field(cs, :wert_aus) -> add_error(cs, :wert_aus, "„An“ und „aus“ brauchen verschiedene Nachrichten.")
          true -> cs
        end
      end)
    end
  end

  @pubsub FamilyHub.PubSub

  def liste, do: Repo.all(from d in Display, order_by: d.id)
  def hole(id), do: Repo.get(Display, id)

  @doc "Legt ein Display an und liefert den Schlüssel, der nur jetzt im Klartext vorliegt."
  def anlegen(name) do
    schluessel = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

    %Display{schluessel_hash: hash(schluessel)}
    |> Display.changeset(%{name: name})
    |> Repo.insert()
    |> case do
      {:ok, d} -> melden() && {:ok, d, schluessel}
      fehler -> fehler
    end
  end

  def aendern(%Display{} = d, p) do
    with {:ok, neu} <- d |> Display.changeset(p) |> Repo.update() do
      Phoenix.PubSub.broadcast(@pubsub, "display:#{d.id}", :neu)
      melden()
      {:ok, neu}
    end
  end

  @doc "Schaltverhalten ändern: MQTT-Thema, Verzögerung, Nachtruhe"
  def schalten_aendern(%Display{} = d, p) do
    case d |> Display.schalten(p) |> Repo.update() do
      {:ok, neu} ->
        FamilyHub.Schalter.pruefen()
        wichtig = &Map.take(&1, [:mqtt_an, :thema, :wert_an, :wert_aus])
        if wichtig.(d) != wichtig.(neu), do: FamilyHub.Mqtt.neu_verbinden()
        melden()
        {:ok, neu}

      {:error, cs} ->
        {:error, cs.errors |> hd() |> elem(1) |> elem(0)}
    end
  end

  @doc "Sperrt das Gerät: Sein Schlüssel gilt sofort nicht mehr, die Verbindung wird getrennt."
  def entfernen(id) do
    Repo.delete_all(from d in Display, where: d.id == ^id)
    FamilyHub.Mqtt.vergessen(id)
    Phoenix.PubSub.broadcast(@pubsub, "display:#{id}", :entfernt)
    melden()
  end

  def pruefen("" <> schluessel), do: Repo.get_by(Display, schluessel_hash: hash(schluessel))

  def gesehen(id) do
    jetzt = DateTime.utc_now(:second)
    Repo.update_all(from(d in Display, where: d.id == ^id), set: [zuletzt: jetzt])
  end

  def verbunden?(id), do: Registry.lookup(FamilyHub.Verbindungen, id) != []

  def abonnieren, do: Phoenix.PubSub.subscribe(@pubsub, "displays")
  def melden, do: Phoenix.PubSub.broadcast(@pubsub, "displays", :displays)

  def alle_neu_zeichnen, do: Enum.each(liste(), &neu_zeichnen(&1.id))
  def neu_zeichnen(id), do: Phoenix.PubSub.broadcast(@pubsub, "display:#{id}", :neu)

  @doc "Das Layout, das auf diesem Display gerade gilt"
  def layout(%Display{} = d), do: Layout.fuer(d.layout, NaiveDateTime.to_time(ortszeit()))

  def ortszeit, do: Zugang.allgemein().zeitzone |> DateTime.now!() |> DateTime.to_naive()

  @doc "Alles, was der Bildschirm zum Zeichnen braucht. Enthält nie Geheimnisse."
  def stand(%Display{} = d) do
    # beim Lesen noch einmal bereinigen, damit neue Einstellungen ihre Standardwerte bekommen
    module = layout(d).module |> Layout.bereinigen() |> Enum.reject(& &1["zu"])

    Zugang.allgemein()
    |> Map.merge(hintergrund())
    |> Map.merge(%{
      drehung: d.drehung,
      schirm: FamilyHub.Schalter.an?(d.id),
      cec: d.schaltart == "cec",
      module: module,
      bedarf: bedarf(),
      messwerte: messwerte(),
      daten: Daten.fuer(module)
    })
  end

  @doc "Aktuelles Bild und alle Dateien, die der Bildschirm braucht"
  def hintergrund do
    {bild, dunkel} = Bilder.aktuell(ortszeit())
    summe = bild && Bilder.summe(bild)
    dateien = Anzeige.verzeichnis()

    %{
      hintergrund: summe && bild,
      dunkel: dunkel,
      dateien: if(summe, do: Map.put(dateien, bild, summe), else: dateien)
    }
  end

  @doc "Module, die zusätzlich zu ihren Daten Messwerte bekommen"
  def messwerte, do: for(m <- FamilyHub.Modul.alle(), FamilyHub.Modul.messwertfelder(m) != [], do: m.steckbrief().schluessel)

  @doc "Modul => Art der Daten, die es bekommt"
  def bedarf, do: for(m <- FamilyHub.Modul.alle(), a = m.datenbedarf(), into: %{}, do: {m.steckbrief().schluessel, a})

  defp hash(s), do: :crypto.hash(:sha256, s)
end
