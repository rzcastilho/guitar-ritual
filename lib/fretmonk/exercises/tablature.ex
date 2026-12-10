defmodule Fretmonk.Exercises.Tablature do
  @moduledoc """
  Pure rules for an exercise's tablature (data-model.md § 3): the signature catalog,
  decoding and validating the compact form value, and building the client payload.

  Any invalid value refuses the whole tablature (FR-016); nothing is partly accepted.
  """
  import Ecto.Changeset

  alias Fretmonk.Exercises.TabNote

  @signatures %{"4/4" => 16, "3/4" => 12, "6/8" => 12}
  @beats %{
    "4/4" => [{1, 1}, {5, 2}, {9, 3}, {13, 4}],
    "3/4" => [{1, 1}, {5, 2}, {9, 3}],
    "6/8" => [{1, 1}, {3, 2}, {5, 3}, {7, 4}, {9, 5}, {11, 6}]
  }
  @techniques ["h", "p", "/", "b", "~"]
  @min_measures 1
  @max_measures 16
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

  @doc "The supported time signatures."
  @spec signatures() :: [String.t()]
  def signatures, do: ["4/4", "3/4", "6/8"]

  @doc "Staff positions in one measure."
  @spec per_measure(String.t()) :: pos_integer()
  def per_measure(signature), do: Map.fetch!(@signatures, signature)

  @spec max_measures() :: pos_integer()
  def max_measures, do: @max_measures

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
         true <- is_integer(measures) and measures in @min_measures..@max_measures,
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
  Decodes `raw` and puts `tab_signature`, `tab_measures` and `tab_notes` on the changeset, or
  adds the single error `{:tablature, "tablature.error.invalid"}`.
  """
  @spec put_changes(Ecto.Changeset.t(), term()) :: Ecto.Changeset.t()
  def put_changes(%Ecto.Changeset{} = changeset, raw) do
    case decode(raw) do
      {:ok, %{signature: signature, measures: measures, notes: notes}} ->
        changeset
        |> put_change(:tab_signature, signature)
        |> put_change(:tab_measures, measures)
        |> put_embed(:tab_notes, Enum.map(notes, &struct!(TabNote, &1)))

      :error ->
        add_error(changeset, :tablature, "tablature.error.invalid")
    end
  end

  @doc "Whether the exercise has at least one stored note."
  @spec has_notes?(%{tab_notes: list()}) :: boolean()
  def has_notes?(%{tab_notes: notes}), do: notes != []

  @doc "The compact map sent to the client (contracts/editor-form.md § 2)."
  @spec to_payload(map()) :: map()
  def to_payload(exercise) do
    notes =
      exercise.tab_notes
      |> Enum.sort_by(&{&1.position, &1.string})
      |> Enum.map(fn note ->
        [note.string, note.position, if(note.muted, do: "x", else: note.fret), note.technique]
      end)

    %{
      tuning: to_string(exercise.tuning),
      signature: exercise.tab_signature,
      measures: exercise.tab_measures,
      notes: notes
    }
  end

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
