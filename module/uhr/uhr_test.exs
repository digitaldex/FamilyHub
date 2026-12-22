defmodule FamilyHub.Modul.UhrTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Uhr

  test "Standardwerte gelten ohne Angaben" do
    assert Modul.einstellungen(Uhr, %{}) == %{"sekunden" => true, "datum" => true}
  end

  test "ungültige und unbekannte Angaben werden verworfen" do
    assert Modul.einstellungen(Uhr, %{"sekunden" => "ja", "datum" => false, "x" => 1}) ==
             %{"sekunden" => true, "datum" => false}
  end

  test "bringt seine Web Component mit" do
    assert Uhr.skript() =~ ~s{customElements.define("kd-uhr"}
  end
end
