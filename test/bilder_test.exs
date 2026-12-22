defmodule FamilyHub.BilderTest do
  use FamilyHub.Fall
  alias FamilyHub.{Bilder, Displays, Repo}
  alias Vix.Vips.{Image, Operation}

  setup do
    Repo.delete_all(Bilder)
    Bilder.mitgelieferte_eintragen()
    :ok
  end

  defp foto(breite, hoehe, datei) do
    pfad = Path.join(System.tmp_dir!(), datei)
    b = Operation.black!(breite, hoehe, bands: 3) |> Operation.linear!([1.0], [200.0, 90.0, 40.0]) |> Operation.cast!(:VIPS_FORMAT_UCHAR)
    :ok = Image.write_to_file(b, pfad)
    pfad
  end

  defp stunde(h), do: NaiveDateTime.new!(~D[2026-12-22], Time.new!(h, 0, 0))

  test "alle mitgelieferten Bilder sind da, haben das richtige Maß und einen Nachweis" do
    nachweis = File.read!("BILDNACHWEIS.md")

    for b <- Bilder.mitgeliefert() do
      {:ok, bild} = b["schluessel"] |> then(&"bild-#{&1}.jpg") |> Bilder.inhalt() |> Image.new_from_buffer()
      assert {Image.width(bild), Image.height(bild)} == {1080, 1920}
      if b["art"] == "foto", do: assert(b["lizenz"] in ["CC0", "Public domain"] and nachweis =~ b["schluessel"])
    end
  end

  test "Bild passt zur Tageszeit, bleibt zwei Stunden und wechselt dann" do
    zeit = fn h -> {n, 40} = Bilder.aktuell(stunde(h)); Enum.find(Bilder.liste(), &(Bilder.datei(&1, 60) == n)).zeit end
    assert Enum.map([6, 12, 19, 23, 3], zeit) == ["Morgen", "Tag", "Abend", "Nacht", "Nacht"]
    assert Bilder.aktuell(~N[2026-12-22 12:00:00]) == Bilder.aktuell(~N[2026-12-22 13:59:59])
    assert Bilder.aktuell(~N[2026-12-22 12:00:00]) != Bilder.aktuell(~N[2026-12-22 14:00:00])
  end

  test "zufällig wiederholt sich nie direkt und zeigt jedes Bild" do
    Bilder.einstellungen_speichern(%{"folge" => "Zufällig", "wechsel" => "60"})
    folge = for n <- 0..89, do: ~N[2026-12-01 00:00:00] |> NaiveDateTime.add(n, :hour) |> Bilder.aktuell() |> elem(0)
    refute Enum.zip(folge, tl(folge)) |> Enum.any?(fn {a, b} -> a == b end)
    assert folge |> Enum.uniq() |> length() == 15
  end

  test "ohne Bilder bleibt der Bildschirm schwarz" do
    Repo.update_all(Bilder, set: [an: false])
    assert {nil, 40} = Bilder.aktuell(stunde(12))
    {:ok, d, _} = Displays.anlegen("Küche")
    assert %{hintergrund: nil} = Displays.stand(d)
  end

  test "ungültige Einstellungen werden ignoriert" do
    Bilder.einstellungen_speichern(%{"wechsel" => "7", "dunkel" => "99", "ton" => "x", "folge" => "?"})
    assert %{"wechsel" => 120, "dunkel" => 40, "ton" => 60, "folge" => "Passend zur Tageszeit"} = Bilder.einstellungen()
  end

  test "eigenes Foto: zugeschnitten, angeglichen, auf dem Display, beim Entfernen ganz weg" do
    {:ok, b} = foto(3000, 2000, "Urlaub.png") |> Bilder.hinzufuegen("Urlaub.png")
    assert b.name == "Urlaub"
    Repo.update_all(Bilder, set: [an: false])
    Bilder.aendern(Bilder.hole(b.id), %{"an" => "true", "zeit" => "Immer"})
    {:ok, d, _} = Displays.anlegen("Küche")
    %{hintergrund: n, dateien: dateien} = Displays.stand(d)
    assert dateien[n] == :crypto.hash(:sha256, Bilder.inhalt(n)) |> Base.encode16(case: :lower)
    {:ok, bild} = n |> Bilder.inhalt() |> Image.new_from_buffer()
    assert {1080, 1920, 3} == {Image.width(bild), Image.height(bild), Image.bands(bild)}

    # 60 % angeglichen: Helligkeit in die Mitte, das kräftige Orange wird ruhiger
    [r, g, bl] = Operation.getpoint!(bild, 500, 900)
    assert r > g and g > bl and r - bl < 100

    Bilder.entfernen(b)
    assert Bilder.inhalt(n) == nil
  end

  test "kein Bild, fremde Pfade, fremde Tonstufen" do
    pfad = Path.join(System.tmp_dir!(), "kaputt.jpg")
    File.write!(pfad, "kein Bild")
    assert {:error, text} = Bilder.hinzufuegen(pfad, "kaputt.jpg")
    assert text =~ "konnte nicht gelesen werden"
    for n <- ["bild-../../schluessel", "bild-m-../x.jpg", "bild-f-see-1.t17.jpg", "bild-e-1.t60.jpg"], do: assert(Bilder.inhalt(n) == nil)
  end

  test "Hochladen in der Oberfläche", %{conn: conn} do
    {:ok, lv, _} = conn |> angemeldet() |> live("/bilder")
    inhalt = foto(1200, 1600, "strand.jpg") |> File.read!()
    lv |> file_input("#hochladen", :foto, [%{name: "strand.jpg", content: inhalt, type: "image/jpeg"}]) |> render_upload("strand.jpg")
    assert render(lv) =~ "„strand“ ist dabei"
    [%{art: "eigen"} = b | _] = Bilder.liste()
    lv |> element("#bild-#{b.id} button", "Entfernen") |> render_click()
    lv |> element("#bild-#{b.id} button", "Wirklich entfernen") |> render_click()
    assert Enum.all?(Bilder.liste(), &(&1.art != "eigen"))
  end
end
