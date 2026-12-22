defmodule FamilyHub.Zugang do
  @moduledoc "Zugang zum Backend und die allgemeinen Einstellungen (Sprache, Zeitzone)."
  import Ecto.Query
  alias FamilyHub.Repo

  defmodule Benutzer do
    use Ecto.Schema

    schema "benutzer" do
      field :name, :string
      field :passwort_hash, :string, redact: true
      timestamps(type: :utc_datetime)
    end
  end

  defmodule Einstellung do
    use Ecto.Schema
    @primary_key {:name, :string, autogenerate: false}
    schema "einstellungen" do
      field :wert, :string
    end
  end

  @sprachen %{"de" => "Deutsch", "en" => "Englisch"}
  def sprachen, do: @sprachen

  def eingerichtet?, do: Repo.exists?(Benutzer)

  @doc "Erster Start: legt Zugang, Sprache und Zeitzone gemeinsam an. Geht nur ein einziges Mal."
  def einrichten(%{"name" => name, "passwort" => pw, "wiederholung" => w} = p) do
    name = String.trim(name)
    zone = String.trim(p["zeitzone"] || "")

    cond do
      name == "" -> {:error, "Bitte einen Benutzernamen eingeben."}
      String.length(pw) < 10 -> {:error, "Das Passwort braucht mindestens 10 Zeichen."}
      pw != w -> {:error, "Die beiden Passwörter sind verschieden."}
      not is_map_key(@sprachen, p["sprache"]) -> {:error, "Diese Sprache gibt es nicht."}
      not zeitzone?(zone) -> {:error, "Diese Zeitzone ist unbekannt. Beispiel: Europe/Berlin"}
      true -> anlegen(name, pw, p["sprache"], zone)
    end
  end

  def einrichten(_), do: {:error, "Bitte alle Felder ausfüllen."}

  defp anlegen(name, pw, sprache, zone) do
    hash = Argon2.hash_pwd_salt(pw)

    Repo.transaction(
      fn ->
        if eingerichtet?(), do: Repo.rollback("FamilyHub ist bereits eingerichtet.")
        setzen("sprache", sprache)
        setzen("zeitzone", zone)
        Repo.insert!(%Benutzer{name: name, passwort_hash: hash})
      end,
      mode: :immediate
    )
  end

  def anmelden(name, pw) when is_binary(name) and is_binary(pw) do
    b = Repo.get_by(Benutzer, name: String.trim(name))

    cond do
      b && Argon2.verify_pass(pw, b.passwort_hash) -> {:ok, b}
      b -> :error
      # gleiche Rechenzeit, damit man gültige Namen nicht an der Dauer erkennt
      true ->
        Argon2.no_user_verify()
        :error
    end
  end

  def anmelden(_, _), do: :error

  @doc "Inhalt der Sitzung. Der Stempel hängt am Passwort: Nach einer Änderung sind alle anderen Sitzungen ungültig."
  def sitzung(b), do: %{"benutzer" => b.id, "stempel" => stempel(b)}

  def aus_sitzung(%{"benutzer" => id, "stempel" => s}) when is_binary(s) do
    b = Repo.get(Benutzer, id)
    if b && Plug.Crypto.secure_compare(stempel(b), s), do: b
  end

  def aus_sitzung(_), do: nil

  defp stempel(b), do: :crypto.hash(:sha256, b.passwort_hash) |> Base.encode64()

  def passwort_aendern(b, %{"alt" => alt, "passwort" => pw, "wiederholung" => w})
      when is_binary(alt) and is_binary(pw) do
    cond do
      not Argon2.verify_pass(alt, b.passwort_hash) -> {:error, "Das bisherige Passwort stimmt nicht."}
      String.length(pw) < 10 -> {:error, "Das Passwort braucht mindestens 10 Zeichen."}
      pw != w -> {:error, "Die beiden neuen Passwörter sind verschieden."}
      true -> b |> Ecto.Changeset.change(passwort_hash: Argon2.hash_pwd_salt(pw)) |> Repo.update()
    end
  end

  def passwort_aendern(_, _), do: {:error, "Bitte alle Felder ausfüllen."}

  def allgemein do
    werte = Repo.all(from e in Einstellung, select: {e.name, e.wert}) |> Map.new()
    %{sprache: werte["sprache"] || "de", zeitzone: werte["zeitzone"] || "Europe/Berlin"}
  end

  def allgemein_speichern(%{"sprache" => s, "zeitzone" => z}) do
    z = String.trim(z)

    cond do
      not is_map_key(@sprachen, s) -> {:error, "Diese Sprache gibt es nicht."}
      not zeitzone?(z) -> {:error, "Diese Zeitzone ist unbekannt. Beispiel: Europe/Berlin"}
      true ->
        setzen("sprache", s)
        setzen("zeitzone", z)
        FamilyHub.Quellen.zusammenstellen("kalender")
        FamilyHub.Displays.alle_neu_zeichnen()
        :ok
    end
  end

  def zeitzone?(zone), do: String.contains?(zone, "/") and match?({:ok, _}, DateTime.now(zone))

  def wert(name), do: Repo.one(from e in Einstellung, where: e.name == ^name, select: e.wert)

  def setzen(name, wert) do
    Repo.insert!(%Einstellung{name: name, wert: wert},
      on_conflict: {:replace, [:wert]},
      conflict_target: :name
    )
  end
end
