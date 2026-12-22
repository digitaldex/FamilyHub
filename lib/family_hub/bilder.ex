defmodule FamilyHub.Bilder do
  @moduledoc """
  Hintergründe: mitgelieferte Landschaften und Fotos sowie eigene Fotos. Das Display bekommt immer ein
  fertiges Bild in 1080 × 1920, zugeschnitten und farblich angeglichen.
  """
  use Ecto.Schema
  import Ecto.{Changeset, Query}
  alias FamilyHub.{Displays, Repo, Zugang}
  alias FamilyHub.Bilder.Bearbeiten

  schema "bilder" do
    field :schluessel, :string
    field :name, :string
    field :art, :string
    field :zeit, :string, default: "Immer"
    field :an, :boolean, default: true
    timestamps(type: :utc_datetime)
  end

  @zeiten ~w(Morgen Tag Abend Nacht)
  @folgen ["Passend zur Tageszeit", "Der Reihe nach", "Zufällig"]
  @wechsel [{"alle 5 Minuten", 5}, {"alle 30 Minuten", 30}, {"jede Stunde", 60}, {"alle 2 Stunden", 120}, {"täglich", 1440}]
  @standard %{"wechsel" => 120, "folge" => "Passend zur Tageszeit", "dunkel" => 40, "ton" => 60, "versatz" => 0}

  def zeiten, do: ["Immer" | @zeiten]
  def folgen, do: @folgen
  def wechsel, do: @wechsel
  def liste, do: Repo.all(from b in __MODULE__, order_by: [desc: b.art == "eigen", asc: b.id])
  def hole(id), do: Repo.get(__MODULE__, id)

  @doc "Trägt neue mitgelieferte Bilder ein. Geänderte Angaben bleiben, wie sie sind."
  def mitgelieferte_eintragen do
    da = Repo.all(from b in __MODULE__, select: b.schluessel)

    for b <- mitgeliefert(), b["schluessel"] not in da do
      Repo.insert!(%__MODULE__{schluessel: b["schluessel"], name: b["name"], art: b["art"], zeit: b["zeit"]})
    end
  end

  @doc "Angaben zu Urheber und Lizenz der mitgelieferten Bilder"
  def mitgeliefert, do: Path.join(vorrat(), "liste.json") |> File.read!() |> Jason.decode!()

  # ---- Einstellungen

  def einstellungen do
    case Zugang.wert("bilder") do
      nil -> @standard
      json -> Map.merge(@standard, Jason.decode!(json))
    end
  end

  def einstellungen_speichern(p) do
    alt = einstellungen()

    neu = %{
      "wechsel" => gueltig(ganz(p["wechsel"]), Enum.map(@wechsel, &elem(&1, 1)), alt["wechsel"]),
      "folge" => gueltig(p["folge"], @folgen, alt["folge"]),
      "dunkel" => gueltig(ganz(p["dunkel"]), 0..75, alt["dunkel"]),
      "ton" => gueltig(ganz(p["ton"]), 0..100, alt["ton"]),
      "versatz" => alt["versatz"]
    }

    speichern(neu)
  end

  def naechstes, do: einstellungen() |> Map.update!("versatz", &(&1 + 1)) |> speichern()

  defp speichern(e) do
    Zugang.setzen("bilder", Jason.encode!(e))
    Displays.alle_neu_zeichnen()
  end

  defp ganz(w) when is_binary(w), do: if(match?({_, ""}, Integer.parse(w)), do: String.to_integer(w))
  defp ganz(w), do: w
  defp gueltig(w, erlaubt, sonst), do: if(w in erlaubt, do: w, else: sonst)

  def aendern(b, p) do
    b
    |> change(%{an: p["an"] == "true", zeit: gueltig(p["zeit"], zeiten(), b.zeit)})
    |> Repo.update!()

    Displays.alle_neu_zeichnen()
  end

  # ---- Welches Bild gilt gerade?

  @doc "Dateiname und Abdunklung für diesen Zeitpunkt (Ortszeit)"
  def aktuell(%NaiveDateTime{} = jetzt) do
    e = einstellungen()
    {bild(jetzt, e, Enum.filter(liste(), & &1.an)), e["dunkel"]}
  end

  defp bild(_, _, []), do: nil

  defp bild(jetzt, e, alle) do
    nr = div(NaiveDateTime.diff(jetzt, ~N[2020-01-01 00:00:00], :minute), e["wechsel"]) + e["versatz"]

    passend = Enum.filter(alle, &(&1.zeit in ["Immer", tageszeit(jetzt.hour)]))
    vorrat = if e["folge"] == "Passend zur Tageszeit" and passend != [], do: passend, else: alle

    vorrat |> Enum.at(platz(e["folge"], nr, length(vorrat))) |> datei(e["ton"])
  end

  # Zufällig, aber nie zweimal hintereinander dasselbe
  defp platz("Zufällig", nr, n) when n > 2 do
    runde = div(nr, n)
    Enum.at(gemischt(runde, n), rem(nr, n))
  end

  defp platz(_, nr, n), do: rem(nr, n)

  defp gemischt(runde, n) do
    mischen = fn r -> Enum.sort_by(0..(n - 1), &:erlang.phash2({r, &1})) end
    [a, b | rest] = jetzige = mischen.(runde)
    if List.last(mischen.(runde - 1)) == a, do: [b, a | rest], else: jetzige
  end

  def tageszeit(h) when h in 5..9, do: "Morgen"
  def tageszeit(h) when h in 10..16, do: "Tag"
  def tageszeit(h) when h in 17..21, do: "Abend"
  def tageszeit(_), do: "Nacht"

  # ---- Dateien

  @doc "Name, unter dem das Display das Bild lädt. Der Ton gehört dazu, damit eine Änderung sofort gilt."
  def datei(%{art: "motiv"} = b, _), do: "bild-#{b.schluessel}.jpg"
  def datei(b, ton), do: "bild-#{b.schluessel}.t#{ton}.jpg"

  def inhalt("bild-" <> rest) do
    case Regex.run(~r/^([mfe]-[a-z0-9-]+)(?:\.t(\d{1,3}))?\.jpg$/, rest) do
      [_, k] -> lesen(roh(k))
      [_, k, ton] -> k |> fertig(String.to_integer(ton)) |> lesen()
      _ -> nil
    end
  end

  def inhalt(_), do: nil

  @doc "Prüfsumme für das Gerät"
  def summe(name) do
    case :persistent_term.get({__MODULE__, name}, nil) do
      nil ->
        if i = inhalt(name) do
          s = :crypto.hash(:sha256, i) |> Base.encode16(case: :lower)
          :persistent_term.put({__MODULE__, name}, s)
          s
        end

      s ->
        s
    end
  end

  defp lesen(nil), do: nil
  defp lesen(pfad), do: if(match?({:ok, _}, File.stat(pfad)), do: File.read!(pfad))

  defp roh("e-" <> _ = k), do: Path.join(eigene(), k <> ".jpg")
  defp roh(k), do: Path.join(vorrat(), k <> ".jpg")

  # angeglichene Fassung, wird einmal berechnet und aufgehoben
  defp fertig(k, ton) when ton in 0..100 do
    ziel = Path.join(ordner("fertig"), "#{k}.t#{ton}.jpg")

    cond do
      File.exists?(ziel) -> ziel
      # Rechnen nur für die eingestellte Stärke, nicht auf Zuruf von außen
      ton != einstellungen()["ton"] or not File.exists?(roh(k)) -> nil
      true ->
        neu = ziel <> ".#{System.unique_integer([:positive])}.jpg"
        Bearbeiten.angleichen(roh(k), neu, ton)
        File.rename!(neu, ziel)
        # Fassungen mit anderem Ton braucht niemand mehr
        for alt <- Path.wildcard(Path.join(ordner("fertig"), "#{k}.t*.jpg")), alt != ziel, not String.contains?(alt, ".t#{ton}."), do: File.rm(alt)
        ziel
    end
  end

  defp fertig(_, _), do: nil

  defp vorrat, do: Application.app_dir(:family_hub, "priv/bilder")
  defp eigene, do: ordner("eigene")

  defp ordner(name) do
    o = Path.join([Application.fetch_env!(:family_hub, :daten), "bilder", name])
    File.mkdir_p!(o)
    o
  end

  # ---- Eigene Fotos

  @doc "Nimmt ein hochgeladenes Foto auf. Der Name der Datei auf dem Server ist nicht zu erraten."
  def hinzufuegen(pfad, name) do
    k = "e-" <> (:crypto.strong_rand_bytes(12) |> Base.encode16(case: :lower))

    case Bearbeiten.zuschneiden(pfad, roh(k)) do
      :ok ->
        name = name |> Path.rootname() |> String.slice(0, 40)
        b = Repo.insert!(%__MODULE__{schluessel: k, name: if(name == "", do: "Foto", else: name), art: "eigen"})
        Displays.alle_neu_zeichnen()
        {:ok, b}

      :error ->
        {:error, "„#{name}“ konnte nicht gelesen werden. Bitte JPG, PNG oder WebP verwenden."}
    end
  end

  def original(b), do: lesen(roh(b.schluessel))

  def original_ablegen("e-" <> rest = k, inhalt) do
    if rest =~ ~r/^[0-9a-f]{24}$/, do: File.write!(roh(k), inhalt)
  end

  def original_ablegen(_, _), do: :ok

  def entfernen(%{art: "eigen"} = b) do
    Repo.delete!(b)
    File.rm(roh(b.schluessel))
    for f <- Path.wildcard(Path.join(ordner("fertig"), "#{b.schluessel}.t*.jpg")), do: File.rm(f)
    Displays.alle_neu_zeichnen()
  end

  def entfernen(_), do: :ok
end
