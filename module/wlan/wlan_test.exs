defmodule FamilyHub.Modul.WlanTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Wlan

  test "Standardwerte gelten ohne Angaben" do
    assert Modul.einstellungen(Wlan, %{}) == %{"titel" => "Gäste-WLAN", "name" => false}
  end

  test "ungültige und unbekannte Angaben werden verworfen" do
    assert Modul.einstellungen(Wlan, %{"titel" => String.duplicate("a", 41), "name" => "ja", "x" => 1}) ==
             %{"titel" => "Gäste-WLAN", "name" => false}

    assert Modul.einstellungen(Wlan, %{"titel" => "Zuhause", "name" => true}) ==
             %{"titel" => "Zuhause", "name" => true}
  end

  test "Beispiel hat das vereinbarte Format und ist kodierbar" do
    assert Wlan.datenbedarf() == :wlan
    %{name: "Gastnetz", qr: qr} = Wlan.beispiel()
    assert length(qr) == 21
    assert Enum.all?(qr, &(&1 =~ ~r/\A[01]{21}\z/))
    assert Jason.encode!(Wlan.beispiel()) =~ "\"qr\""
  end

  test "bringt seine Web Component mit" do
    assert Wlan.skript() =~ ~s{customElements.define("kd-wlan"}
  end
end
