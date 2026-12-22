defmodule FamilyHub.Quellen.Wetter do
  @moduledoc "Wetter von Open-Meteo (Daten CC BY 4.0, ohne Anmeldung). Nur die Koordinaten des Ortes gehen hin."

  def adresse(lat, lon, zone) do
    "https://api.open-meteo.com/v1/forecast?" <>
      URI.encode_query(
        latitude: lat,
        longitude: lon,
        timezone: zone,
        forecast_days: 7,
        current: "temperature_2m,apparent_temperature,weather_code,is_day",
        daily: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
      )
  end

  def suche(name), do: "https://geocoding-api.open-meteo.com/v1/search?" <> URI.encode_query(name: name, count: 6, language: "de")

  def orte(text) do
    case Jason.decode(text) do
      {:ok, %{"results" => l}} when is_list(l) ->
        for %{"name" => n, "latitude" => a, "longitude" => o} = x <- l do
          %{name: n, zusatz: [x["admin1"], x["country"]] |> Enum.reject(&is_nil/1) |> Enum.join(", "), lat: a, lon: o}
        end

      _ ->
        []
    end
  end

  def lesen(text, ort) do
    with {:ok, %{"current" => j, "daily" => %{"time" => zeiten} = d}} <- Jason.decode(text) do
      tage =
        Enum.zip_with(
          [zeiten, d["temperature_2m_max"], d["temperature_2m_min"], d["precipitation_probability_max"], d["weather_code"]],
          fn [t, max, min, regen, code] -> %{datum: t, max: rund(max), min: rund(min), regen: rund(regen), bild: bild(code, 1)} end
        )

      {:ok,
       %{
         ort: ort,
         jetzt: %{grad: rund(j["temperature_2m"]), gefuehlt: rund(j["apparent_temperature"]), bild: bild(j["weather_code"], j["is_day"])},
         tage: tage
       }}
    else
      _ -> {:error, :kein_wetter}
    end
  end

  defp rund(n) when is_number(n), do: round(n)
  defp rund(_), do: nil

  # Wetterschlüssel der WMO
  defp bild(c, tag) when c in [0, 1], do: if(tag == 0, do: "mond", else: "sonne")
  defp bild(2, _), do: "halb"
  defp bild(c, _) when c in [45, 48], do: "nebel"
  defp bild(c, _) when c in 51..67 or c in 80..82, do: "regen"
  defp bild(c, _) when c in 71..77 or c in 85..86, do: "schnee"
  defp bild(c, _) when c in 95..99, do: "gewitter"
  defp bild(_, _), do: "wolken"
end
