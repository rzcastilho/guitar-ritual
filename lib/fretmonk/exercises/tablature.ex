defmodule Fretmonk.Exercises.Tablature do
  @moduledoc """
  Pure rules for an exercise's tablatures (049 data-model.md § 3, 021 data-model.md § 3): the
  signature catalog, decoding and validating the compact form value of one tablature or of the
  list, and building the client payload.

  Any invalid value refuses the whole tablature or list (FR-016, FR-002); nothing is partly
  accepted.
  """
  alias Fretmonk.Entitlements

  @signatures %{"4/4" => 16, "3/4" => 12, "6/8" => 12}
  @beats %{
    "4/4" => [{1, 1}, {5, 2}, {9, 3}, {13, 4}],
    "3/4" => [{1, 1}, {5, 2}, {9, 3}],
    "6/8" => [{1, 1}, {3, 2}, {5, 3}, {7, 4}, {9, 5}, {11, 6}]
  }
  @techniques ["h", "p", "/", "b", "~"]
  @min_measures 1
  @max_notes 1536
  @keys ["signature", "measures", "notes"]

  @type note :: %{
          string: 1..6,
          position: pos_integer(),
          fret: 0..24 | nil,
          muted: boolean(),
          technique: String.t() | nil
        }
  @type t :: %{signature: String.t(), measures: pos_integer(), notes: [note()]}
  @type variation :: %{
          label: String.t() | nil,
          signature: String.t(),
          measures: pos_integer(),
          tempo_hint: 40..240 | nil,
          notes: [note()]
        }
  @type error_code ::
          :invalid
          | :limit
          | :invalid_named
          | :tempo_hint_range
          | :label_too_long
          | :label_required
          | :label_duplicate

  @doc "The supported time signatures."
  @spec signatures() :: [String.t()]
  def signatures, do: ["4/4", "3/4", "6/8"]

  @doc "Staff positions in one measure."
  @spec per_measure(String.t()) :: pos_integer()
  def per_measure(signature), do: Map.fetch!(@signatures, signature)

  @spec max_measures() :: pos_integer()
  def max_measures, do: Entitlements.safety(:measures_per_tablature)

  @spec min_measures() :: pos_integer()
  def min_measures, do: @min_measures

  @doc "A blank tablature."
  @spec default() :: t()
  def default, do: %{signature: "4/4", measures: 2, notes: []}

  @doc "`{position_in_measure, label}` for each beat of a measure."
  @spec beats(String.t()) :: [{pos_integer(), pos_integer()}]
  def beats(signature), do: Map.fetch!(@beats, signature)

  @doc "`{measure, position_in_measure}` of a staff position."
  @spec locate(pos_integer(), String.t()) :: {pos_integer(), pos_integer()}
  def locate(position, signature) do
    per = per_measure(signature)
    {div(position - 1, per) + 1, rem(position - 1, per) + 1}
  end

  @doc """
  Decodes the form value (compact JSON string, or the equivalent map) and validates it.
  Notes come back sorted by `(position, string)`.
  """
  @spec decode(String.t() | map() | term()) :: {:ok, t()} | :error
  def decode(raw) when is_binary(raw) do
    case Jason.decode(raw) do
      {:ok, %{} = map} -> decode(map)
      _ -> :error
    end
  end

  def decode(%{} = map) do
    with true <- map |> Map.keys() |> Enum.sort() == Enum.sort(@keys),
         %{"signature" => sig, "measures" => measures, "notes" => notes} <- map,
         true <- is_binary(sig) and Map.has_key?(@signatures, sig),
         true <- is_integer(measures) and measures in @min_measures..max_measures(),
         true <-
           is_list(notes) and length(notes) <= min(@max_notes, measures * per_measure(sig) * 6),
         {:ok, notes} <- decode_notes(notes, measures * per_measure(sig)),
         true <- unique_cells?(notes) do
      {:ok,
       %{
         signature: sig,
         measures: measures,
         notes: Enum.sort_by(notes, &{&1.position, &1.string})
       }}
    else
      _ -> :error
    end
  end

  def decode(_), do: :error

  @doc """
  Decodes the editor's list value (JSON array string, or the equivalent list of maps) and
  validates it (data-model.md § 3, rules L1–L7; the first failure refuses the whole value).

  Returns the list of `%{label, signature, measures, tempo_hint, notes}` with labels trimmed
  (an empty label becomes `nil`) and notes sorted, or `{:error, {code, detail}}`: `detail` is
  `nil` for `:invalid`, the maximum count for `:limit`, and the tablature's name otherwise.
  """
  @spec decode_list(String.t() | list() | term(), pos_integer() | :unlimited) ::
          {:ok, [variation()]} | {:error, {error_code(), term()}}
  def decode_list(raw, max) do
    case decode_list_at(raw, max) do
      {:ok, list} -> {:ok, list}
      {:error, {code, detail, _position}} -> {:error, {code, detail}}
    end
  end

  @doc """
  Like `decode_list/2`, with the 1-based position of the failing tablature (`nil` when the
  failure concerns the whole value) as the third element of the error.
  """
  @spec decode_list_at(String.t() | list() | term(), pos_integer() | :unlimited) ::
          {:ok, [variation()]} | {:error, {error_code(), term(), pos_integer() | nil}}
  def decode_list_at(raw, max) when is_binary(raw) do
    case Jason.decode(raw) do
      {:ok, list} when is_list(list) -> decode_list_at(list, max)
      _ -> {:error, {:invalid, nil, nil}}
    end
  end

  def decode_list_at(list, max) when is_list(list) do
    with :ok <- check_shape(list),
         :ok <- check_count(list, max),
         {:ok, decoded} <- decode_variations(list),
         :ok <- check_tempo_hints(decoded),
         :ok <- check_label_lengths(decoded),
         :ok <- check_labels_present(decoded),
         :ok <- check_labels_unique(decoded) do
      {:ok, Enum.map(decoded, &store/1)}
    end
  end

  def decode_list_at(_, _max), do: {:error, {:invalid, nil, nil}}

  @doc """
  The lowest free default label, "Variation N" (pt-BR "Variação N"), among `labels`
  (compared trimmed and case-insensitively; `nil` entries are ignored).
  """
  @spec default_label([String.t() | nil], String.t()) :: String.t()
  def default_label(labels, locale) do
    taken = for label <- labels, is_binary(label), into: MapSet.new(), do: label_key(label)
    prefix = if String.starts_with?(to_string(locale), "pt"), do: "Variação", else: "Variation"

    1
    |> Stream.iterate(&(&1 + 1))
    |> Stream.map(&"#{prefix} #{&1}")
    |> Enum.find(&(not MapSet.member?(taken, label_key(&1))))
  end

  @doc """
  Whether any tablature has at least one stored note, visible or hidden. Takes the list or
  anything with a `tablatures` list.
  """
  @spec has_notes?([%{notes: list()}] | %{tablatures: [%{notes: list()}]}) :: boolean()
  def has_notes?(%{tablatures: tablatures}), do: has_notes?(tablatures)

  def has_notes?(tablatures) when is_list(tablatures),
    do: Enum.any?(tablatures, &(&1.notes != []))

  @doc """
  SQL twin of `has_notes?/1` for a `tablatures` column: true when any tablature has a note
  (data-model.md § 1). Use it inside a query expression, after `require`.
  """
  defmacro has_tablature(tablatures) do
    quote do
      fragment("jsonb_path_exists(?, '$[*].notes[0]')", unquote(tablatures))
    end
  end

  @doc "The compact map sent to the client (contracts/editor-form.md § 4)."
  @spec to_payload(%{tuning: atom() | String.t(), tablatures: [map()]}) :: map()
  def to_payload(%{tuning: tuning, tablatures: tablatures}) do
    # A new exercise has no stored tablature yet: the editor starts with one blank.
    tablatures =
      if tablatures == [],
        do: [Map.merge(default(), %{label: nil, tempo_hint: nil})],
        else: tablatures

    %{tuning: to_string(tuning), tablatures: Enum.map(tablatures, &variation_payload/1)}
  end

  @doc "The compact map of one tablature (practice, read-only and editor payloads)."
  @spec variation_payload(map()) :: map()
  def variation_payload(variation) do
    notes =
      variation.notes
      |> Enum.sort_by(&{&1.position, &1.string})
      |> Enum.map(fn note ->
        [note.string, note.position, if(note.muted, do: "x", else: note.fret), note.technique]
      end)

    %{
      label: variation.label,
      signature: variation.signature,
      measures: variation.measures,
      tempo_hint: variation.tempo_hint,
      notes: notes
    }
  end

  @variation_keys ["label", "measures", "notes", "signature", "tempo_hint"]
  @tab_keys ["signature", "measures", "notes"]
  @max_label 40
  @min_tempo_hint 40
  @max_tempo_hint 240

  defp check_shape(list) do
    valid? =
      Enum.all?(list, fn
        %{} = map ->
          Enum.sort(Map.keys(map)) == @variation_keys and
            (is_nil(map["label"]) or is_binary(map["label"]))

        _ ->
          false
      end)

    if valid?, do: :ok, else: {:error, {:invalid, nil, nil}}
  end

  defp check_count([], max), do: {:error, {:limit, max, nil}}
  defp check_count(_list, :unlimited), do: :ok
  defp check_count(list, max) when length(list) <= max, do: :ok
  defp check_count(_list, max), do: {:error, {:limit, max, nil}}

  # L3: every element passes the 021 per-tablature decode.
  defp decode_variations(list) do
    list
    |> Enum.with_index(1)
    |> Enum.reduce_while({:ok, []}, fn {map, position}, {:ok, acc} ->
      label = normalize_label(map["label"])

      case decode(Map.take(map, @tab_keys)) do
        {:ok, tab} ->
          variation = Map.merge(tab, %{label: label, tempo_hint: map["tempo_hint"]})
          {:cont, {:ok, [{position, variation} | acc]}}

        :error ->
          {:halt, {:error, {:invalid_named, name(label, position), position}}}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  defp check_tempo_hints(decoded) do
    bad =
      Enum.find(decoded, fn {_, %{tempo_hint: hint}} ->
        not (is_nil(hint) or (is_integer(hint) and hint in @min_tempo_hint..@max_tempo_hint))
      end)

    case bad do
      nil ->
        :ok

      {position, variation} ->
        {:error, {:tempo_hint_range, name(variation.label, position), position}}
    end
  end

  defp check_label_lengths(decoded) do
    case Enum.find(decoded, fn {_, %{label: label}} ->
           is_binary(label) and codepoint_count(label) > @max_label
         end) do
      nil ->
        :ok

      {position, %{label: label}} ->
        {:error, {:label_too_long, first_codepoints(label, @max_label) <> "…", position}}
    end
  end

  defp check_labels_present(decoded) when length(decoded) < 2, do: :ok

  defp check_labels_present(decoded) do
    case Enum.find(decoded, fn {_, %{label: label}} -> is_nil(label) end) do
      nil ->
        :ok

      {position, variation} ->
        {:error, {:label_required, name(variation.label, position), position}}
    end
  end

  defp check_labels_unique(decoded) do
    decoded
    |> Enum.reduce_while(MapSet.new(), fn
      {_, %{label: nil}}, seen ->
        {:cont, seen}

      {position, %{label: label}}, seen ->
        key = label_key(label)

        if MapSet.member?(seen, key),
          do: {:halt, {:error, {:label_duplicate, label, position}}},
          else: {:cont, MapSet.put(seen, key)}
    end)
    |> case do
      {:error, _} = error -> error
      _ -> :ok
    end
  end

  defp codepoint_count(string), do: string |> String.to_charlist() |> length()

  defp first_codepoints(string, count),
    do: string |> String.codepoints() |> Enum.take(count) |> Enum.join()

  defp store({_position, variation}), do: variation

  defp normalize_label(nil), do: nil

  defp normalize_label(label) do
    case String.trim(label) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp label_key(label), do: label |> String.trim() |> String.downcase()

  # The label, or "Tablature N" (1-based position) when it is empty.
  defp name(nil, position),
    do: Gettext.dgettext(FretmonkWeb.Gettext, "errors", "tablature.error.unnamed", n: position)

  defp name(label, _position), do: label

  defp decode_notes(notes, capacity) do
    Enum.reduce_while(notes, {:ok, []}, fn raw, {:ok, acc} ->
      case decode_note(raw, capacity) do
        {:ok, note} -> {:cont, {:ok, [note | acc]}}
        :error -> {:halt, :error}
      end
    end)
  end

  defp decode_note([string, position, fret, technique], capacity)
       when is_integer(string) and string in 1..6 and is_integer(position) and position >= 1 and
              position <= capacity do
    case {fret, technique} do
      {"x", nil} ->
        {:ok, note(string, position, nil, true, nil)}

      {fret, technique}
      when is_integer(fret) and fret in 0..24 and (is_nil(technique) or technique in @techniques) ->
        {:ok, note(string, position, fret, false, technique)}

      _ ->
        :error
    end
  end

  defp decode_note(_, _), do: :error

  defp note(string, position, fret, muted, technique),
    do: %{string: string, position: position, fret: fret, muted: muted, technique: technique}

  defp unique_cells?(notes) do
    cells = Enum.map(notes, &{&1.string, &1.position})
    length(cells) == length(Enum.uniq(cells))
  end
end
