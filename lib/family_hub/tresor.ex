defmodule FamilyHub.Tresor do
  @moduledoc "Verschlüsselt Links, Passwörter und geholte Inhalte (AES-256-GCM) für die Datenbank."
  @zusatz "familyhub-quelle"

  def oeffnen(hauptschluessel) do
    schluessel = :crypto.mac(:hmac, :sha256, hauptschluessel, "tresor")
    :persistent_term.put(__MODULE__, schluessel)
  end

  def zu(text) when is_binary(text) do
    iv = :crypto.strong_rand_bytes(12)
    {c, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, schluessel(), iv, text, @zusatz, true)
    <<1, iv::binary, tag::binary, c::binary>>
  end

  @doc "Liefert `:error`, wenn der Schlüssel nicht passt oder die Daten verändert wurden."
  def auf(<<1, iv::binary-size(12), tag::binary-size(16), c::binary>>) do
    case :crypto.crypto_one_time_aead(:aes_256_gcm, schluessel(), iv, c, @zusatz, tag, false) do
      :error -> :error
      text -> {:ok, text}
    end
  end

  def auf(_), do: :error

  defp schluessel, do: :persistent_term.get(__MODULE__)
end
