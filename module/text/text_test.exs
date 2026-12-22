defmodule FamilyHub.Modul.TextTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Text

  test "Standardwerte gelten ohne Angaben" do
    assert Modul.einstellungen(Text, %{}) == %{"text" => "Willkommen zu Hause"}
  end

  test "ungültige und unbekannte Angaben werden verworfen" do
    assert Modul.einstellungen(Text, %{"text" => 5, "x" => 1}) == %{"text" => "Willkommen zu Hause"}
    assert Modul.einstellungen(Text, %{"text" => String.duplicate("a", 501)}) == %{"text" => "Willkommen zu Hause"}
    assert Modul.einstellungen(Text, %{"text" => "Hallo\nWelt"}) == %{"text" => "Hallo\nWelt"}
  end

  test "braucht keine Daten" do
    assert Text.datenbedarf() == nil
    assert Text.beispiel() == nil
  end

  test "bringt seine Web Component mit" do
    assert Text.skript() =~ ~s{customElements.define("kd-text"}
  end
end
