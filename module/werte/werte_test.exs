defmodule FamilyHub.Modul.WerteTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Werte

  test "Standardwerte und ungültige Angaben" do
    standard = %{"werte" => nil, "beschriftung" => false, "pille" => true}
    assert Modul.einstellungen(Werte, %{}) == standard
    assert Modul.einstellungen(Werte, %{"werte" => ["x"], "pille" => 1}) == standard
    assert Modul.einstellungen(Werte, %{"werte" => [2]})["werte"] == [2]
  end

  test "Beispiel und Web Component" do
    assert %{"werte" => [%{"wert" => 432.0} | _]} = Werte.beispiel() |> Jason.encode!() |> Jason.decode!()
    assert Werte.skript() =~ ~s{customElements.define("kd-werte"}
  end
end
