defmodule FamilyHub.Modul.WetterTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Wetter

  @bilder ~w(sonne mond halb wolken regen schnee nebel gewitter)

  test "Standardwerte gelten ohne Angaben" do
    assert Modul.einstellungen(Wetter, %{}) ==
             %{"jetzt" => true, "gefuehlt" => true, "ort" => false, "tage" => 5, "regen" => true, "fuehler" => nil}
  end

  test "ungültige und unbekannte Angaben werden verworfen" do
    assert Modul.einstellungen(Wetter, %{"tage" => 8, "jetzt" => "ja", "ort" => true, "x" => 1}) ==
             %{"jetzt" => true, "gefuehlt" => true, "ort" => true, "tage" => 5, "regen" => true, "fuehler" => nil}

    assert Modul.einstellungen(Wetter, %{"tage" => 0})["tage"] == 0
  end

  test "Beispiel hat das vereinbarte Format und ist kodierbar" do
    assert Wetter.datenbedarf() == :wetter
    %{ort: "Berlin", jetzt: jetzt, tage: tage} = Wetter.beispiel()
    assert %{grad: _, gefuehlt: _, bild: b} = jetzt
    assert b in @bilder
    assert length(tage) == 7
    assert hd(tage).datum == Date.to_iso8601(Date.utc_today())

    for t <- tage do
      assert %{datum: _, max: _, min: _, regen: _, bild: bild} = t
      assert bild in @bilder
    end

    assert is_binary(Jason.encode!(Wetter.beispiel()))
  end

  test "bringt seine Web Component mit" do
    assert Wetter.skript() =~ ~s{customElements.define("kd-wetter"}
  end
end
