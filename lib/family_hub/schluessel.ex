defmodule FamilyHub.Schluessel do
  @moduledoc """
  Hauptschlüssel des Programms. Wird beim ersten Start erzeugt und liegt nur im Datenordner.
  Für jeden Zweck wird daraus ein eigener Schlüssel abgeleitet.
  """
  @datei "schluessel"

  def laden!(ordner) do
    pfad = Path.join(ordner, @datei)

    case File.read(pfad) do
      {:ok, text} ->
        case Base.decode64(String.trim(text)) do
          {:ok, <<schluessel::binary-size(64)>>} -> schluessel
          _ -> raise "Die Schlüsseldatei #{pfad} ist beschädigt. Bitte aus der Sicherung zurückholen."
        end

      {:error, :enoent} ->
        erzeugen!(pfad)

      {:error, grund} ->
        raise "Die Schlüsseldatei #{pfad} ist nicht lesbar: #{:file.format_error(grund)}"
    end
  end

  def ableiten(schluessel, zweck) do
    :crypto.mac(:hmac, :sha512, schluessel, zweck) |> Base.encode64()
  end

  defp erzeugen!(pfad) do
    schluessel = :crypto.strong_rand_bytes(64)
    # Erst mit engen Rechten anlegen, dann füllen, dann an den richtigen Platz schieben
    neu = pfad <> ".neu"
    File.write!(neu, "")
    File.chmod!(neu, 0o600)
    File.write!(neu, Base.encode64(schluessel))
    File.rename!(neu, pfad)
    schluessel
  end
end
