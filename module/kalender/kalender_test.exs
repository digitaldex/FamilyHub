defmodule FamilyHub.Modul.KalenderTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Kalender

  @standard %{
    "ansicht" => "Liste",
    "tage" => 14,
    "wochen" => 5,
    "ort" => true,
    "kw" => true,
    "kalender" => nil,
    "termingroesse" => 90
  }

  test "Standardwerte gelten ohne Angaben" do
    assert Modul.einstellungen(Kalender, %{}) == @standard
  end

  test "ungültige und unbekannte Angaben werden verworfen" do
    assert Modul.einstellungen(Kalender, %{
             "ansicht" => "Jahr",
             "tage" => 99,
             "wochen" => 1,
             "ort" => "ja",
             "kalender" => [1, "x"],
             "x" => 1
           }) == @standard

    assert Modul.einstellungen(Kalender, %{"ansicht" => "Monat", "wochen" => 3, "kw" => false, "kalender" => [1, 2]}) ==
             %{@standard | "ansicht" => "Monat", "wochen" => 3, "kw" => false, "kalender" => [1, 2]}
  end

  test "Beispiel hat das vereinbarte Format und ist kodierbar" do
    assert Kalender.datenbedarf() == :termine
    %{kalender: kalender, termine: termine} = Kalender.beispiel()
    ids = Enum.map(kalender, & &1.id)
    assert Enum.all?(kalender, &match?(%{id: _, name: _, farbe: "#" <> _}, &1))

    for t <- termine do
      assert %{titel: _, ort: _, ganztag: g, start: s, ende: e, kal: kal, symbol: sym} = t
      assert kal in ids
      assert sym in [nil, "Tonne", "Torte", "Schule", "Sport", "Arzt", "Koffer"]
      assert String.length(s) == if(g, do: 10, else: 16)
      assert String.length(e) == String.length(s)
    end

    assert termine == Enum.sort_by(termine, & &1.start)
    assert is_binary(Jason.encode!(Kalender.beispiel()))
  end

  test "bringt seine Web Component mit" do
    assert Kalender.skript() =~ ~s{customElements.define("kd-kalender"}
  end
end
