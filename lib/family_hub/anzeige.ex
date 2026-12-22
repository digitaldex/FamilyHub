defmodule FamilyHub.Anzeige do
  @moduledoc """
  Die Dateien, aus denen der Bildschirm besteht (Seite, Schriften, Module). Das Gerät lädt sie vom
  Server und behält sie, deshalb braucht der Pi bei neuen Modulen kein Update.
  """
  @typen %{
    ".html" => "text/html; charset=utf-8",
    ".js" => "text/javascript; charset=utf-8",
    ".jpg" => "image/jpeg",
    ".woff2" => "font/woff2"
  }

  def hole("bild-" <> _ = name) do
    if i = FamilyHub.Bilder.inhalt(name), do: %{inhalt: i, typ: "image/jpeg"}
  end

  def hole(name), do: Map.get(alle(), name)

  @doc "Name => Prüfsumme"
  def verzeichnis, do: Map.new(alle(), fn {n, d} -> {n, d.summe} end)

  defp alle do
    case :persistent_term.get(__MODULE__, nil) do
      nil -> tap(einlesen(), &:persistent_term.put(__MODULE__, &1))
      dateien -> dateien
    end
  end

  defp einlesen do
    ordner = Application.app_dir(:family_hub, "priv/anzeige")
    fest = for n <- File.ls!(ordner), do: {n, File.read!(Path.join(ordner, n))}
    module = for m <- FamilyHub.Modul.alle(), do: {"kd-#{m.steckbrief().schluessel}.js", m.skript()}

    for {n, inhalt} <- fest ++ module, typ = @typen[Path.extname(n)], into: %{} do
      summe = :crypto.hash(:sha256, inhalt) |> Base.encode16(case: :lower)
      {n, %{inhalt: inhalt, typ: typ, summe: summe}}
    end
  end
end
