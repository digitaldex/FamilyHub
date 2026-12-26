defmodule FamilyHub.Modul.StatusTest do
  use ExUnit.Case, async: true
  alias FamilyHub.Modul
  alias FamilyHub.Modul.Status

  test "Standardwerte und ungültige Angaben" do
    standard = %{"zustaende" => nil, "fenster" => "Namen, ab 4 die Anzahl", "alles_zu" => true, "werte" => [], "streifen" => true}
    assert Modul.einstellungen(Status, %{}) == standard
    assert Modul.einstellungen(Status, %{"zustaende" => ["x"], "fenster" => "?", "werte" => 1}) == standard
    # nil heißt „alle“ und darf nicht zum Standard „keine“ werden
    assert %{"zustaende" => [2], "werte" => nil} = Modul.einstellungen(Status, %{"zustaende" => [2], "werte" => nil})
  end

  test "Beispiel und Web Component" do
    assert %{"werte" => [_ | _], "zustaende" => [%{"aktiv" => true} | _]} = Status.beispiel() |> Jason.encode!() |> Jason.decode!()
    assert Status.skript() =~ ~s{customElements.define("kd-status"}
  end
end
