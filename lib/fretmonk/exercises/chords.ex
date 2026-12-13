defmodule Fretmonk.Exercises.Chords do
  @moduledoc """
  Validation of an exercise's chord diagrams (data-model.md § 1.2–1.5).

  Pure functions with no Repo access. A chord is a map with string keys `name`,
  `starting_fret`, `strings` (six string objects, 6th string first) and `barre`.
  """

  import Ecto.Changeset, only: [add_error: 3, put_change: 3]

  @max_chords 12
  @max_name 30
  @chord_keys ~w(name starting_fret strings barre)
  @roots ~w(C C# D D# E F F# G G# A A# B)
  @variations ~w(maj m 7 maj7 m7 sus2 sus4 6 m6 add9 9 dim m7b5 dim7 aug 5)
  @fingers [1, 2, 3, 4, "T"]

  @type chord :: %{required(String.t()) => term()}

  @doc "The most chords an exercise may hold."
  @spec max_chords() :: 12
  def max_chords, do: @max_chords

  @doc "The longest chord name, in codepoints."
  @spec max_name() :: 30
  def max_name, do: @max_name

  @doc "The twelve root ids, C to B, sharps only."
  @spec roots() :: [String.t()]
  def roots, do: @roots

  @doc "The sixteen variation ids, in the order of the design (§28.7)."
  @spec variations() :: [String.t()]
  def variations, do: @variations

  @doc """
  Decodes a JSON string (form param) or a list of maps into a validated, normalized list.

  More than 12 elements is `{:error, :limit}`, checked before any element.
  """
  @spec decode(String.t() | [map()] | nil) :: {:ok, [chord]} | {:error, :invalid | :limit}
  def decode(nil), do: {:ok, []}
  def decode(""), do: {:ok, []}

  def decode(raw) when is_binary(raw) do
    case Jason.decode(raw) do
      {:ok, list} when is_list(list) -> decode(list)
      _ -> {:error, :invalid}
    end
  end

  def decode(list) when is_list(list) do
    list = Enum.map(list, &stringify/1)

    cond do
      length(list) > @max_chords -> {:error, :limit}
      Enum.all?(list, &valid_chord?/1) -> {:ok, normalize(list)}
      true -> {:error, :invalid}
    end
  end

  def decode(_), do: {:error, :invalid}

  @doc """
  Trims names, drops absent `finger` keys, fills `barre: nil` and keeps `root`/`variation`
  only when present (both `nil` drops them); idempotent.
  """
  @spec normalize([chord]) :: [chord]
  def normalize(chords) when is_list(chords), do: Enum.map(chords, &normalize_chord/1)

  @doc "Whether `chord` has exactly the expected shape and values."
  @spec valid_chord?(term()) :: boolean()
  def valid_chord?(%{} = chord) do
    chord = stringify(chord)
    keys = chord |> Map.keys() |> Enum.sort()
    required = @chord_keys -- ["barre"]
    pair? = "root" in keys or "variation" in keys
    base = keys -- ["root", "variation"]

    keys_ok? = base == Enum.sort(required) or base == Enum.sort(@chord_keys)

    keys_ok? and valid_pair?(chord, pair?) and valid_name?(chord["name"]) and
      valid_fret?(chord["starting_fret"]) and
      valid_strings?(chord["strings"]) and valid_barre?(Map.get(chord, "barre")) and
      fretted_or_barre?(chord)
  end

  def valid_chord?(_), do: false

  @doc "Puts the decoded list on the changeset, or adds the matching error to `:chords`."
  @spec put_change(Ecto.Changeset.t(), term()) :: Ecto.Changeset.t()
  def put_change(changeset, raw) do
    case decode(raw) do
      {:ok, chords} -> put_change(changeset, :chords, chords)
      {:error, :invalid} -> add_error(changeset, :chords, "chords.error.invalid")
      {:error, :limit} -> add_error(changeset, :chords, "chords.error.limit")
    end
  end

  # Semitones and omittable tones per variation, in the §28.7 order (mirrors
  # `assets/js/music/chords.ts` VARIATIONS; recognition tries them in this order).
  @variation_tones [
    {"maj", [0, 4, 7], []},
    {"m", [0, 3, 7], []},
    {"7", [0, 4, 7, 10], [7]},
    {"maj7", [0, 4, 7, 11], [7]},
    {"m7", [0, 3, 7, 10], [7]},
    {"sus2", [0, 2, 7], []},
    {"sus4", [0, 5, 7], []},
    {"6", [0, 4, 7, 9], [7]},
    {"m6", [0, 3, 7, 9], [7]},
    {"add9", [0, 4, 7, 2], []},
    {"9", [0, 4, 7, 10, 2], [7]},
    {"dim", [0, 3, 6], []},
    {"m7b5", [0, 3, 6, 10], []},
    {"dim7", [0, 3, 6, 9], []},
    {"aug", [0, 4, 8], []},
    {"5", [0, 7], []}
  ]

  # Open-string pitch classes in standard tuning, 6th → 1st.
  @standard_open [4, 9, 2, 7, 11, 4]

  @doc """
  Recognizes the root and variation of a drawn shape (standard tuning), as the editor's
  `recognize` does: the bass is tried first as root, then the other pitch classes in string
  order; for each root the variations in §28.7 order; the first match wins. Needs at least
  two sounding strings. Returns `{root, variation}` or `nil`.
  """
  @spec recognize(chord) :: {String.t(), String.t()} | nil
  def recognize(%{"starting_fret" => start, "strings" => strings}) when is_list(strings) do
    pcs =
      strings
      |> Enum.zip(@standard_open)
      |> Enum.flat_map(fn
        {%{"state" => "open"}, open} -> [open]
        {%{"state" => "fretted", "row" => row}, open} -> [rem(open + start + row - 1, 12)]
        _ -> []
      end)

    with [bass | _] when length(pcs) >= 2 <- pcs do
      set = Enum.uniq(pcs)

      Enum.find_value([bass | List.delete(set, bass)], fn root ->
        Enum.find_value(@variation_tones, fn {id, semitones, omittable} ->
          tones = Enum.map(semitones, &rem(root + &1, 12))
          need = for s <- semitones, s not in omittable, do: rem(root + s, 12)

          if Enum.all?(set, &(&1 in tones)) and Enum.all?(need, &(&1 in set)),
            do: {Enum.at(@roots, root), id}
        end)
      end)
    else
      _ -> nil
    end
  end

  def recognize(_), do: nil

  @doc """
  Fills `root` and `variation` on chords saved without them (before the root/variation
  editor), from the recognized shape. Chords that already have a root, or whose shape is not
  recognized, are returned unchanged.
  """
  @spec backfill_roots([chord]) :: [chord]
  def backfill_roots(chords) when is_list(chords), do: Enum.map(chords, &backfill_root/1)

  defp backfill_root(%{"root" => root} = chord) when is_binary(root), do: chord

  defp backfill_root(%{} = chord) do
    case recognize(chord) do
      {root, variation} -> Map.merge(chord, %{"root" => root, "variation" => variation})
      nil -> chord
    end
  end

  defp backfill_root(other), do: other

  @doc "The real fret of a relative `row`: `starting_fret + row - 1`."
  @spec real_fret(chord, 1..5) :: pos_integer()
  def real_fret(%{"starting_fret" => start}, row), do: start + row - 1

  defp normalize_chord(chord) do
    chord = stringify(chord)

    base = %{
      "name" => String.trim(chord["name"]),
      "starting_fret" => chord["starting_fret"],
      "strings" => Enum.map(chord["strings"], &normalize_string/1),
      "barre" => Map.get(chord, "barre")
    }

    case {Map.get(chord, "root"), Map.get(chord, "variation")} do
      {root, variation} when is_binary(root) and is_binary(variation) ->
        Map.merge(base, %{"root" => root, "variation" => variation})

      _ ->
        base
    end
  end

  # Both keys absent or both nil, or both from the closed lists; one without the other is invalid.
  defp valid_pair?(_chord, false), do: true

  defp valid_pair?(chord, true) do
    case {Map.get(chord, "root"), Map.get(chord, "variation")} do
      {nil, nil} -> true
      {root, variation} -> root in @roots and variation in @variations
    end
  end

  defp normalize_string(%{"state" => "fretted"} = string) do
    case string do
      %{"finger" => finger} when not is_nil(finger) ->
        %{"state" => "fretted", "row" => string["row"], "finger" => finger}

      _ ->
        %{"state" => "fretted", "row" => string["row"]}
    end
  end

  defp normalize_string(%{"state" => state}), do: %{"state" => state}

  defp valid_name?(name) when is_binary(name) do
    len = name |> String.trim() |> String.length()
    len >= 1 and len <= @max_name
  end

  defp valid_name?(_), do: false

  defp valid_fret?(fret), do: in_range?(fret, 1, 15)

  defp valid_strings?([_, _, _, _, _, _] = strings), do: Enum.all?(strings, &valid_string?/1)
  defp valid_strings?(_), do: false

  defp valid_string?(%{"state" => state} = string) when state in ["muted", "open"],
    do: map_size(string) == 1

  defp valid_string?(%{"state" => "fretted", "row" => row} = string) do
    keys = string |> Map.keys() |> Enum.sort()

    in_range?(row, 1, 5) and
      case keys do
        ["row", "state"] -> true
        ["finger", "row", "state"] -> string["finger"] in @fingers
        _ -> false
      end
  end

  defp valid_string?(_), do: false

  defp valid_barre?(nil), do: true

  defp valid_barre?(%{"row" => row, "from" => from} = barre),
    do: map_size(barre) == 2 and in_range?(row, 1, 5) and in_range?(from, 2, 6)

  defp valid_barre?(_), do: false

  defp fretted_or_barre?(chord) do
    not is_nil(Map.get(chord, "barre")) or
      Enum.any?(chord["strings"], &(&1["state"] == "fretted"))
  end

  defp in_range?(value, min, max), do: is_integer(value) and value >= min and value <= max

  defp stringify(%{} = map) when not is_struct(map) do
    Map.new(map, fn {key, value} -> {to_string(key), stringify(value)} end)
  end

  defp stringify(list) when is_list(list), do: Enum.map(list, &stringify/1)
  defp stringify(other), do: other
end
