defmodule FamilyHub.LayoutTest do
  use FamilyHub.Fall
  alias FamilyHub.{Displays, Layout, Repo}

  test "Unbekanntes und Ungültiges vom Browser wird verworfen oder begrenzt" do
    [m] =
      Layout.bereinigen([
        %{"modul" => "gibtsnicht"},
        "quatsch",
        %{
          "modul" => "uhr",
          "x" => 99,
          "y" => -5,
          "b" => 1,
          "h" => "x",
          "einstellungen" => %{"sekunden" => "ja", "fremd" => 1},
          "stil" => %{"farbe" => "red;background:url(x)", "groesse" => 9999, "ausrichtung" => "schief"}
        }
      ])

    assert %{"x" => 30, "y" => 0, "b" => 6, "h" => 3, "zu" => false} = m
    assert m["einstellungen"] == %{"sekunden" => true, "datum" => true}
    assert %{"farbe" => "#ffffff", "groesse" => 400, "ausrichtung" => "left"} = m["stil"]
    assert Layout.bereinigen(nil) == []
    assert length(Layout.bereinigen(List.duplicate(%{"modul" => "uhr"}, 100))) == 60
  end

  test "Zeitfenster haben Vorrang, auch über Mitternacht" do
    [alltag] = Layout.liste()
    morgens = Repo.insert!(%Layout{name: "Morgens", von: "06:00", bis: "08:00"})
    nachts = Repo.insert!(%Layout{name: "Nachts", von: "22:00", bis: "05:00"})

    for {zeit, soll} <- [
          {~T[05:59:59], alltag},
          {~T[06:00:00], morgens},
          {~T[07:59:59], morgens},
          {~T[08:00:00], alltag},
          {~T[23:30:00], nachts},
          {~T[04:59:00], nachts}
        ],
        do: assert(Layout.fuer("auto", zeit).id == soll.id)

    assert Layout.fuer("#{nachts.id}", ~T[12:00:00]).id == nachts.id
    assert Layout.fuer("4711", ~T[12:00:00]).id == alltag.id
  end

  test "Speichern im Editor erreicht das Display, Ausgeblendetes nicht", %{conn: conn} do
    {:ok, d, _} = Displays.anlegen("Küche")
    Phoenix.PubSub.subscribe(FamilyHub.PubSub, "display:#{d.id}")
    [l] = Layout.liste()
    {:ok, lv, html} = conn |> angemeldet() |> live("/")
    assert html =~ "Zeit und Datum"

    render_hook(lv, "speichern", %{
      layouts: [%{id: l.id, module: [%{modul: "uhr", x: 3, y: 4, b: 10, h: 5}, %{modul: "uhr", zu: true}]}]
    })

    assert_receive :neu
    assert [%{"x" => 3, "y" => 4}] = Displays.stand(d).module
    render_hook(lv, "speichern", %{layouts: [%{id: 4711, module: []}, "x"]})
  end

  test "Layouts verwalten, das letzte bleibt", %{conn: conn} do
    [l] = Layout.liste()
    assert {:error, :letztes} = Layout.loeschen(l)
    {:ok, lv, _} = conn |> angemeldet() |> live("/displays")
    lv |> element("button", "Kopieren") |> render_click()
    assert [_, %{name: "Alltag Kopie"} = k] = Layout.liste()
    lv |> form("#layoutform-#{k.id}", %{name: "Morgens", von: "06:00", bis: "08:00"}) |> render_change()
    assert %{name: "Morgens", von: "06:00"} = Layout.hole(k.id)
    assert lv |> form("#layoutform-#{k.id}", %{name: " "}) |> render_change() =~ "braucht einen Namen"
    lv |> element("#layout-#{k.id} button", "Löschen") |> render_click()
    lv |> element("button", "Wirklich löschen") |> render_click()
    assert [_] = Layout.liste()
  end
end
