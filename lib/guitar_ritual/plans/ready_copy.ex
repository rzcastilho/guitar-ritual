defmodule GuitarRitual.Plans.ReadyCopy do
  @moduledoc """
  The pure rules of copying a ready-made plan (data-model.md §§ 6–7): final exercise names,
  grapheme-safe shortening and dense block positions. No Repo access.
  """
  alias GuitarRitual.Exercises.NameKey

  @max_name 100

  @doc """
  Final names of the copied exercises. `templates` is `[%{id, name}]` in first-use order,
  `taken_keys` the `MapSet` of normalised names the user already owns, `mark` the clash mark.
  Names assigned earlier count as taken. Returns `%{template_id => final_name}`.
  """
  @spec assign_names([%{id: term(), name: String.t()}], MapSet.t(), String.t()) :: %{
          term() => String.t()
        }
  def assign_names(templates, %MapSet{} = taken_keys, mark) do
    {names, _taken} =
      Enum.reduce(templates, {%{}, taken_keys}, fn %{id: id, name: name}, {names, taken} ->
        final = free_name(name, mark, taken)
        {Map.put_new(names, id, final), MapSet.put(taken, NameKey.normalize(final))}
      end)

    names
  end

  defp free_name(name, mark, taken) do
    if MapSet.member?(taken, NameKey.normalize(name)) do
      Stream.concat([mark], Stream.map(2..1_000_000//1, &"#{mark} #{&1}"))
      |> Stream.map(&fit(name, &1))
      |> Enum.find(&(not MapSet.member?(taken, NameKey.normalize(&1))))
    else
      name
    end
  end

  @doc """
  `original` shortened by whole graphemes (then right-trimmed) so that
  `original <> suffix` has at most `max` code points; `suffix` stays intact.
  """
  @spec fit(String.t(), String.t(), pos_integer()) :: String.t()
  def fit(original, suffix, max \\ @max_name) do
    room = max(max - codepoints(suffix), 0)
    shortened = original |> String.graphemes() |> take_within(room) |> String.trim_trailing()
    shortened <> suffix
  end

  defp take_within(graphemes, room) do
    {kept, _used} =
      Enum.reduce_while(graphemes, {[], 0}, fn grapheme, {kept, used} ->
        used = used + codepoints(grapheme)
        if used <= room, do: {:cont, {[grapheme | kept], used}}, else: {:halt, {kept, used}}
      end)

    kept |> Enum.reverse() |> Enum.join()
  end

  defp codepoints(string), do: string |> String.to_charlist() |> length()

  @doc "Blocks with dense `position` `0..m-1` per day, in `(day, position)` order."
  @spec positions([map()]) :: [map()]
  def positions(blocks) do
    blocks
    |> Enum.sort_by(&{&1.day, &1.position})
    |> Enum.group_by(& &1.day)
    |> Enum.sort_by(fn {day, _} -> day end)
    |> Enum.flat_map(fn {_day, day_blocks} ->
      day_blocks |> Enum.with_index() |> Enum.map(fn {b, i} -> %{b | position: i} end)
    end)
  end

  @doc "The templates of `blocks` (`template_id`) in first-use order, each once."
  @spec distinct_templates([map()]) :: [term()]
  def distinct_templates(blocks) do
    blocks
    |> Enum.sort_by(&{&1.day, &1.position})
    |> Enum.map(& &1.template_id)
    |> Enum.uniq()
  end
end
