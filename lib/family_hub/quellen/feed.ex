defmodule FamilyHub.Quellen.Feed do
  @moduledoc "Liest RSS- und Atom-Feeds. Liefert reinen Text, nie HTML."

  @doc "`{:ok, [%{titel:, text:, zeit:}]}`, Zeit als `DateTime` in UTC oder `nil`"
  def lesen(xml) do
    with {:ok, baum} <- xml |> als_utf8() |> Saxy.SimpleForm.parse_string(expand_entity: :keep),
         {wurzel, _, _} when wurzel in ["rss", "feed", "rdf:RDF"] <- baum do
      {:ok, baum |> eintraege() |> Enum.map(&eintrag/1) |> Enum.reject(&(&1.titel == ""))}
    else
      _ -> {:error, :kein_feed}
    end
  end

  # Ältere Feeds sind in Latin-1. Die Kopfzeile fällt weg, danach ist immer alles UTF-8.
  defp als_utf8(xml) do
    xml = String.replace_prefix(xml, "﻿", "")
    kopf = xml |> binary_part(0, min(200, byte_size(xml))) |> String.downcase(:ascii)
    latin = kopf =~ ~r/encoding=["'](iso-8859-1|iso-8859-15|windows-1252)/

    text = if latin or not String.valid?(xml), do: :unicode.characters_to_binary(xml, :latin1), else: xml
    String.replace(text, ~r/^\s*<\?xml.*?\?>\s*/s, "")
  end

  defp eintraege({name, _, _} = e) when name in ["item", "entry"], do: [e]
  defp eintraege({_, _, kinder}), do: Enum.flat_map(kinder, &eintraege/1)
  defp eintraege(_), do: []

  defp eintrag({_, _, kinder}) do
    %{
      titel: kinder |> feld(["title"]) |> klartext(200),
      text: kinder |> feld(["description", "summary", "content"]) |> klartext(400),
      zeit: kinder |> feld(["pubDate", "published", "updated", "dc:date"]) |> zeit()
    }
  end

  defp feld(kinder, namen) do
    Enum.find_value(namen, "", fn n ->
      Enum.find_value(kinder, fn
        {^n, _, inhalt} -> inhalt |> roh() |> String.trim() |> leer_nil()
        _ -> nil
      end)
    end)
  end

  defp leer_nil(""), do: nil
  defp leer_nil(t), do: t

  defp roh(liste) when is_list(liste), do: Enum.map_join(liste, &roh/1)
  defp roh({:cdata, t}), do: t
  defp roh({_, _, kinder}), do: " " <> roh(kinder) <> " "
  defp roh(t) when is_binary(t), do: t
  defp roh(_), do: ""

  @zeichen %{"amp" => "&", "lt" => "<", "gt" => ">", "quot" => "\"", "apos" => "'", "nbsp" => " ", "shy" => "",
             "ndash" => "–", "mdash" => "—", "hellip" => "…", "bdquo" => "„", "ldquo" => "“", "rdquo" => "”",
             "laquo" => "«", "raquo" => "»", "euro" => "€", "auml" => "ä", "ouml" => "ö", "uuml" => "ü",
             "Auml" => "Ä", "Ouml" => "Ö", "Uuml" => "Ü", "szlig" => "ß", "eacute" => "é"}

  @doc false
  def klartext(t, laenge) do
    t =
      t
      |> String.replace(~r/<(script|style)\b.*?<\/\1>/is, " ")
      |> String.replace(~r/<[a-zA-Z\/!][^>]*>/s, " ")
      |> then(&Regex.replace(~r/&(#x?[0-9a-fA-F]+|[a-zA-Z]+);/, &1, fn ganz, n -> zeichen(n, ganz) end))
      |> String.replace(~r/\s+/u, " ")
      |> String.trim()

    if String.length(t) > laenge, do: String.slice(t, 0, laenge) <> "…", else: t
  end

  defp zeichen("#x" <> h, ganz), do: nummer(Integer.parse(h, 16), ganz)
  defp zeichen("#" <> d, ganz), do: nummer(Integer.parse(d), ganz)
  defp zeichen(name, ganz), do: Map.get(@zeichen, name, ganz)

  defp nummer({n, ""}, _) when n in 32..0xD7FF or n in 0xE000..0x10FFFF, do: <<n::utf8>>
  defp nummer(_, ganz), do: ganz

  @monate ~w(jan feb mar apr may jun jul aug sep oct nov dec)

  @doc false
  def zeit(""), do: nil

  def zeit(t) do
    case DateTime.from_iso8601(t) do
      {:ok, dt, _} -> DateTime.truncate(dt, :second)
      _ -> rfc822(t)
    end
  end

  defp rfc822(t) do
    with [_, tag, mon, jahr, h, m, s, z] <-
           Regex.run(~r/(\d{1,2}) ([A-Za-z]{3})[a-z]* (\d{4}) (\d{1,2}):(\d{2})(?::(\d{2}))?\s*(.*)$/, t),
         i when i != nil <- Enum.find_index(@monate, &(&1 == String.downcase(mon))),
         {:ok, d} <- Date.new(String.to_integer(jahr), i + 1, String.to_integer(tag)),
         {:ok, u} <- Time.new(String.to_integer(h), String.to_integer(m), if(s == "", do: 0, else: String.to_integer(s))) do
      DateTime.new!(d, u) |> DateTime.add(-versatz(String.trim(z)))
    else
      _ -> nil
    end
  end

  defp versatz(<<v, h::binary-size(2), m::binary-size(2)>>) when v in [?+, ?-] do
    n = String.to_integer(h) * 3600 + String.to_integer(m) * 60
    if v == ?-, do: -n, else: n
  end

  defp versatz(z), do: Map.get(%{"EST" => -18_000, "EDT" => -14_400, "PST" => -28_800, "PDT" => -25_200, "CET" => 3600, "CEST" => 7200}, z, 0)
end
