defmodule FamilyHub.Bilder.Bearbeiten do
  @moduledoc "Zuschneiden und farblich Angleichen."
  alias Vix.Vips.{Image, Operation}

  @speichern [Q: 86, keep: [:VIPS_FOREIGN_KEEP_NONE]]

  @doc "Schneidet auf 1080 × 1920 zu, dreht richtig herum und entfernt alle Metadaten (auch den Ort)."
  def zuschneiden(von, nach) do
    with {:ok, b} <- Operation.thumbnail(von, 1080, height: 1920, crop: :VIPS_INTERESTING_CENTRE),
         {:ok, b} <- Operation.colourspace(b, :VIPS_INTERPRETATION_sRGB),
         {:ok, b} <- if(Image.has_alpha?(b), do: Operation.flatten(b), else: {:ok, b}),
         :ok <- Operation.jpegsave(b, nach, @speichern) do
      :ok
    else
      _ -> :error
    end
  end

  @doc "Helligkeit normieren, Sättigung senken, Schatten petrol, Lichter warm. `ton` in Prozent."
  def angleichen(von, nach, 0), do: File.cp!(von, nach)

  def angleichen(von, nach, ton) do
    a = ton / 100
    ab = a * 0.62
    v = 1 - 0.3 * a
    {:ok, bild} = Image.new_from_file(von)

    mittel = (Operation.avg!(helligkeit(bild)) / 255) |> max(0.04) |> min(0.96)
    g = (:math.log(0.33) / :math.log(mittel)) |> max(0.7) |> min(2.6)
    gm = 1 + (g - 1) * a

    heller = tabelle(for(i <- 0..255, do: <<round(255 * :math.pow(i / 255, gm))>>), 1, :VIPS_FORMAT_UCHAR)
    bild = Operation.maplut!(bild, heller)
    l = helligkeit(bild)

    # Der Farbton hängt nur von der Helligkeit ab, deshalb genügt eine Tabelle
    faerbung =
      tabelle(
        for i <- 0..255 do
          [r, g, b] = t = ton_bei(i / 255)
          tl = 0.299 * r + 0.587 * g + 0.114 * b
          f = (i / tl * 0.7 + 0.3) * ab
          for x <- t, into: <<>>, do: <<x * f::float-32-native>>
        end,
        3,
        :VIPS_FORMAT_FLOAT
      )

    k = v * (1 - ab)

    Operation.linear!(bild, [k, k, k], [0.0, 0.0, 0.0])
    |> Operation.add!(Operation.linear!(l, [(1 - v) * (1 - ab)], [0.0]))
    |> Operation.add!(Operation.maplut!(Operation.cast!(l, :VIPS_FORMAT_UCHAR), faerbung))
    |> Operation.cast!(:VIPS_FORMAT_UCHAR)
    |> Operation.copy!(interpretation: :VIPS_INTERPRETATION_sRGB)
    |> Operation.jpegsave(nach, @speichern)
    |> then(fn :ok -> :ok end)
  end

  defp helligkeit(b) do
    {:ok, m} = Image.new_matrix_from_array(3, 1, [[0.299, 0.587, 0.114]])
    Operation.recomb!(b, m)
  end

  defp tabelle(werte, baender, format) do
    {:ok, t} = Image.new_from_binary(IO.iodata_to_binary(werte), 256, 1, baender, format)
    t
  end

  defp ton_bei(t) when t < 0.5, do: mischen([16, 46, 62], [112, 116, 124], t * 2)
  defp ton_bei(t), do: mischen([112, 116, 124], [240, 205, 170], t * 2 - 1)
  defp mischen(p, q, u), do: Enum.zip_with(p, q, &(&1 + (&2 - &1) * u))
end
