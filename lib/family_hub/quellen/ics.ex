defmodule FamilyHub.Quellen.Ics do
  @moduledoc """
  Liest Kalenderdateien (iCalendar) und rechnet Serien für einen Zeitraum aus.
  Gerechnet wird in der Ortszeit der Serie, damit
  19:00 Uhr auch nach der Zeitumstellung 19:00 Uhr bleibt.
  """
  require Logger

  @windows %{
    "W. Europe Standard Time" => "Europe/Berlin",
    "Romance Standard Time" => "Europe/Paris",
    "Central Europe Standard Time" => "Europe/Budapest",
    "GMT Standard Time" => "Europe/London",
    "Central European Standard Time" => "Europe/Warsaw",
    "UTC" => "Etc/UTC"
  }

  @doc """
  Termine, die den Zeitraum `von` bis `bis` (Datum, bis ausschließlich) berühren, in Ortszeit:
  `%{titel:, ort:, ganztag:, start:, ende:}` mit `Date` bzw. `NaiveDateTime`.
  """
  def termine(text, von, bis, zone) do
    text = String.replace_prefix(text, "﻿", "")

    if text |> String.slice(0, 2000) |> String.upcase() |> String.contains?("BEGIN:VCALENDAR"),
      do: {:ok, text |> vevents() |> aufloesen({von, bis, zone})},
      else: {:error, :kein_kalender}
  end

  # ---- Datei zerlegen

  defp vevents(text) do
    text
    |> String.replace(["\r\n", "\r"], "\n")
    |> String.replace(~r/\n[ \t]/, "")
    |> String.split("\n")
    |> Enum.reduce({[], nil, []}, &zeile/2)
    |> elem(2)
    |> Enum.reverse()
  end

  # Zustand: offene Blöcke, aktueller Termin, fertige Termine
  defp zeile(zeile, {offen, ev, fertig} = z) do
    case zerlegen(zeile) do
      {"BEGIN", _, art} ->
        art = art |> String.trim() |> String.upcase()
        {[art | offen], if(art == "VEVENT", do: %{}, else: ev), fertig}

      {"END", _, art} ->
        ende = art |> String.trim() |> String.upcase() == "VEVENT" and ev != nil
        {Enum.drop(offen, 1), if(ende, do: nil, else: ev), if(ende, do: [ev | fertig], else: fertig)}

      {name, params, wert} when ev != nil and hd(offen) == "VEVENT" ->
        {offen, Map.update(ev, name, [{params, wert}], &(&1 ++ [{params, wert}])), fertig}

      _ ->
        z
    end
  end

  # NAME;PARAM=WERT:INHALT, Doppelpunkte und Semikolons in "..." zählen nicht
  defp zerlegen(zeile) do
    case Regex.run(~r/^([^:;"]+)((?:;[^=;:"]+=(?:"[^"]*"|[^";:]*)(?:,(?:"[^"]*"|[^";:]*))*)*):(.*)$/s, zeile) do
      [_, name, params, wert] ->
        p =
          for [_, k, w] <- Regex.scan(~r/;([^=;:"]+)=((?:"[^"]*"|[^";])*)/, params), into: %{} do
            {String.upcase(k), String.trim(w, "\"")}
          end

        {String.upcase(name), p, wert}

      _ ->
        nil
    end
  end

  # ---- Werte lesen

  defp zeit({p, w}, lokal) do
    w = String.trim(w)

    if p["VALUE"] == "DATE" or String.length(w) == 8 do
      datum!(w)
    else
      <<d::binary-size(8), "T", h::binary-size(2), m::binary-size(2), s::binary-size(2), rest::binary>> = w
      n = NaiveDateTime.new!(datum!(d), Time.new!(zahl(h), zahl(m), min(zahl(s), 59)))

      cond do
        String.starts_with?(rest, "Z") -> {n, "Etc/UTC"}
        p["TZID"] -> {n, zone(p["TZID"], lokal)}
        true -> {n, lokal}
      end
    end
  end

  defp datum!(<<j::binary-size(4), m::binary-size(2), t::binary-size(2), _::binary>>),
    do: Date.new!(zahl(j), zahl(m), zahl(t))

  defp zahl(s), do: String.to_integer(s)

  defp zone(id, lokal) do
    id = Map.get(@windows, id, id)
    # z. B. "/freeassociation.sourceforge.net/Europe/Berlin"
    kurz = List.first(Regex.run(~r/[A-Z][A-Za-z_]+\/[A-Za-z_]+$/, id) || [])
    Enum.find([id, kurz], lokal, &(&1 && match?({:ok, _}, DateTime.now(&1))))
  end

  defp dauer(s) do
    case Regex.run(~r/^([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/, String.trim(s)) do
      [_, vz | teile] ->
        n = Enum.zip_reduce(teile, [604_800, 86_400, 3600, 60, 1], 0, fn t, f, a -> a + if(t == "", do: 0, else: zahl(t) * f) end)
        if vz == "-", do: -n, else: n

      _ ->
        0
    end
  end

  defp text(ev, name) do
    case ev[name] do
      [{_, w} | _] -> Regex.replace(~r/\\(.)/s, w, fn _, z -> if z in ["n", "N"], do: "\n", else: z end) |> String.trim()
      _ -> ""
    end
  end

  defp lokal(%Date{} = d, _), do: d
  defp lokal({n, z}, z), do: n
  defp lokal({n, z}, ziel), do: n |> in_zone(z) |> DateTime.shift_zone!(ziel) |> DateTime.to_naive()

  defp in_zone(n, zone) do
    case DateTime.from_naive(n, zone) do
      {:ok, dt} -> dt
      {:ambiguous, erste, _} -> erste
      # in der Lücke der Zeitumstellung
      {:gap, _, danach} -> danach
    end
  end

  # ---- Serien auflösen

  defp aufloesen(evs, {_, _, zone} = f) do
    {ausnahmen, serien} = Enum.split_with(evs, &is_map_key(&1, "RECURRENCE-ID"))

    ersetzt =
      for ev <- ausnahmen, k = sicher(ev, fn -> lokal(zeit(hd(ev["RECURRENCE-ID"]), zone), zone) end),
        into: MapSet.new(), do: {uid(ev), k}

    einzeln = Enum.flat_map(ausnahmen, fn ev -> sicher(ev, fn -> {s, e} = grenzen(ev, zone); ausgeben(ev, s, e, f) end) || [] end)
    viele = Enum.flat_map(serien, fn ev -> sicher(ev, fn -> serie(ev, ersetzt, f) end) || [] end)
    einzeln ++ viele
  end

  defp uid(ev), do: text(ev, "UID")

  # Ein kaputter Termin darf die anderen nicht mitreißen. Titel sind privat, deshalb nicht ins Protokoll.
  defp sicher(_ev, tun) do
    tun.()
  rescue
    e ->
      Logger.warning("Termin übersprungen: #{inspect(e.__struct__)}")
      nil
  end

  defp grenzen(ev, zone) do
    start = zeit(hd(ev["DTSTART"]), zone)

    ende =
      case ev do
        %{"DTEND" => [w | _]} -> zeit(w, zone)
        %{"DURATION" => [{_, w} | _]} -> plus(start, dauer(w))
        _ -> start
      end

    ende = if is_struct(ende, Date) == is_struct(start, Date), do: ende, else: start

    case {start, ende} do
      {%Date{}, %Date{}} -> {start, if(Date.after?(ende, start), do: ende, else: Date.add(start, 1))}
      {{sn, sz}, {en, ez}} -> if vor?(en, ez, sn, sz), do: {start, start}, else: {start, ende}
    end
  end

  defp vor?(a, az, b, bz), do: DateTime.before?(in_zone(a, az), in_zone(b, bz))
  defp plus(%Date{} = d, sek), do: Date.add(d, div(sek, 86_400))
  defp plus({n, z}, sek), do: {NaiveDateTime.add(n, sek), z}

  defp serie(%{"DTSTART" => _} = ev, ersetzt, {von, bis, zone} = f) do
    {start, ende} = grenzen(ev, zone)

    if ev["RRULE"] || ev["RDATE"] do
      {basis, reihenzone} = if is_struct(start, Date), do: {NaiveDateTime.new!(start, ~T[00:00:00]), nil}, else: start
      ganztag = reihenzone == nil

      laenge =
        if ganztag, do: Date.diff(ende, start), else: NaiveDateTime.diff(lokal(ende, reihenzone), basis)

      tage = if ganztag, do: laenge, else: div(laenge, 86_400) + 1
      ab = NaiveDateTime.new!(Date.add(von, -tage - 1), ~T[00:00:00])
      bis_n = NaiveDateTime.new!(Date.add(bis, 1), ~T[00:00:00])

      aus = for {p, w} <- ev["EXDATE"] || [], x <- String.split(w, ",", trim: true), into: MapSet.new(), do: lokal(zeit({p, x}, zone), zone)

      feste =
        for {p, w} <- ev["RDATE"] || [], x <- String.split(w, ",", trim: true) do
          case zeit({p, x |> String.split("/") |> hd()}, zone) do
            %Date{} = d -> NaiveDateTime.new!(d, NaiveDateTime.to_time(basis))
            {n, z} -> lokal({n, z}, reihenzone || zone)
          end
        end

      regeln = ev["RRULE"] || []
      wiederholt = Enum.flat_map(regeln, fn {_, r} -> regel(r, basis, reihenzone || zone, ab, bis_n) end)
      erster = if regeln == [], do: [basis], else: []

      for n <- Enum.uniq(erster ++ feste ++ wiederholt),
          s = if(ganztag, do: NaiveDateTime.to_date(n), else: {n, reihenzone}),
          k = lokal(s, zone),
          k not in aus,
          {uid(ev), k} not in ersetzt,
          t <- ausgeben(ev, s, if(ganztag, do: Date.add(s, laenge), else: plus(s, laenge)), f),
          do: t
    else
      if {uid(ev), lokal(start, zone)} in ersetzt, do: [], else: ausgeben(ev, start, ende, f)
    end
  end

  defp serie(_, _, _), do: []

  # rrule rechnet in "UTC", das hier für die Ortszeit der Serie steht
  defp regel(r, basis, zone, ab, bis) do
    r = r |> String.trim() |> String.upcase()

    # Sekündlich oder minütlich würde den Server minutenlang beschäftigen und ist im Kalender Unsinn
    erlaubt = r =~ ~r/^[A-Z0-9=;,+-]+$/ and r =~ ~r/FREQ=(DAILY|WEEKLY|MONTHLY|YEARLY)/ and not (r =~ ~r/BY(SECOND|MINUTE)/)
    if not erlaubt, do: raise(ArgumentError, "Regel nicht unterstützt")

    r = Regex.replace(~r/UNTIL=([0-9TZ]+)/, r, fn _, u -> "UNTIL=" <> kurz(bis_wann(u, zone)) <> "Z" end)

    case RRule.all_between("DTSTART:#{kurz(basis)}Z\nRRULE:#{r}", DateTime.from_naive!(ab, "Etc/UTC"), DateTime.from_naive!(bis, "Etc/UTC")) do
      {:ok, {liste, _}} -> Enum.map(liste, &DateTime.to_naive/1)
      # z. B. Ende vor dem Anfang
      {:error, _} -> []
    end
  end

  defp bis_wann(u, zone) do
    case zeit({%{}, u}, zone) do
      %Date{} = d -> NaiveDateTime.new!(d, ~T[23:59:59])
      z -> lokal(z, zone)
    end
  end

  defp kurz(n), do: Calendar.strftime(n, "%Y%m%dT%H%M%S")

  defp ausgeben(ev, start, ende, {von, bis, zone}) do
    s = lokal(start, zone)
    e = lokal(ende, zone)
    {sn, en} = {mitternacht(s), mitternacht(e)}
    {vn, bn} = {mitternacht(von), mitternacht(bis)}

    beruehrt =
      NaiveDateTime.before?(sn, bn) and
        (NaiveDateTime.after?(en, vn) or (en == vn and sn == en))

    if beruehrt and String.upcase(text(ev, "STATUS")) != "CANCELLED" do
      titel = text(ev, "SUMMARY")
      [%{titel: if(titel == "", do: "(ohne Titel)", else: titel), ort: text(ev, "LOCATION"), ganztag: is_struct(s, Date), start: s, ende: e}]
    else
      []
    end
  end

  defp mitternacht(%Date{} = d), do: NaiveDateTime.new!(d, ~T[00:00:00])
  defp mitternacht(n), do: n
end
