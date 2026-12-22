defmodule FamilyHub.Modul.NachrichtenTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Nachrichten

  test "Standardwerte gelten ohne Angaben" do
    assert Modul.einstellungen(Nachrichten, %{}) == %{"anzahl" => 10, "text" => true, "quelle" => true, "scrollen" => true, "tempo" => "Langsam"}
  end

  test "ungültige und unbekannte Angaben werden verworfen" do
    assert Modul.einstellungen(Nachrichten, %{"anzahl" => 31, "tempo" => "Rasend", "text" => "ja", "quelle" => false, "x" => 1}) ==
             %{"anzahl" => 10, "text" => true, "quelle" => false, "scrollen" => true, "tempo" => "Langsam"}
  end

  test "Beispiel hat das vereinbarte Format und ist kodierbar" do
    assert Nachrichten.datenbedarf() == :meldungen
    beispiel = Nachrichten.beispiel()
    assert [_ | _] = beispiel

    for m <- beispiel do
      assert %{titel: t, text: x, quelle: q, zeit: z} = m
      assert is_binary(t) and is_binary(x) and is_binary(q)
      assert {:ok, _, 0} = DateTime.from_iso8601(z)
    end

    assert is_binary(Jason.encode!(beispiel))
  end

  test "bringt seine Web Component mit" do
    assert Nachrichten.skript() =~ ~s{customElements.define("kd-nachrichten"}
  end
end
