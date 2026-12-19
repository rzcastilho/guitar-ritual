defmodule Fretmonk.Templates.Material do
  @moduledoc """
  The comparable material of a template (data-model.md § 5): tuning, tablatures, diagram, clips
  and audio items in one normalized value.

  Pure: built from a stored template (`from_exercise/1`, with `clips` and `audio_items`
  preloaded) and from a validated item (`from_input/1`). Equal values mean no material change
  (FR-005). The tablatures are an ordered list of `{label, signature, measures, tempo_hint, notes}`, with
  the notes sorted by position and string; clips and audio keep their order.
  """

  alias Fretmonk.Exercises.{ChordLabelMode, Chords, Fretboard}

  @type t :: %{
          tuning: atom(),
          tablatures: [
            {String.t() | nil, String.t(), pos_integer(), pos_integer() | nil, [tuple()]}
          ],
          fretboard: map() | nil,
          chords: [map()],
          chord_label_mode: String.t(),
          clips: [tuple()],
          audio: [tuple()]
        }

  @doc "The material of a stored template whose `clips` and `audio_items` are preloaded."
  @spec from_exercise(struct()) :: t()
  def from_exercise(exercise) do
    build(
      exercise.tuning,
      exercise.tablatures,
      exercise.fretboard,
      Map.get(exercise, :chords),
      Map.get(exercise, :chord_label_mode),
      exercise.clips,
      exercise.audio_items
    )
  end

  @doc "The material of a validated template item (`Fretmonk.Templates.Input`)."
  @spec from_input(map()) :: t()
  def from_input(item) do
    build(
      item.tuning,
      item.tablatures,
      item.fretboard,
      Map.get(item, :chords),
      Map.get(item, :chord_label_mode),
      item.clips,
      item.audio_items
    )
  end

  defp build(
         tuning,
         tablatures,
         fretboard,
         chords,
         label_mode,
         clips,
         audio_items
       ) do
    %{
      tuning: tuning || :standard,
      tablatures: Enum.map(tablatures || [], &tablature/1),
      fretboard: normalize_fretboard(fretboard),
      chords: Chords.normalize(chords || []),
      chord_label_mode: ChordLabelMode.read(label_mode),
      clips: Enum.map(clips, &clip/1),
      audio: Enum.map(audio_items, &audio/1)
    }
  end

  defp tablature(tab) do
    {name(tab.label), tab.signature, tab.measures, tab.tempo_hint,
     tab.notes |> Enum.map(&note/1) |> Enum.sort()}
  end

  defp note(note),
    do: {note.string, note.position, note.fret, note.muted == true, note.technique}

  defp normalize_fretboard(nil), do: nil
  defp normalize_fretboard(fretboard), do: Fretboard.normalize(fretboard)

  defp clip(clip),
    do: {clip.video_id, clip.start_seconds, clip.end_seconds, name(clip.name), loop(clip.loop)}

  defp audio(item) do
    {item.url, item.start_seconds, item.end_seconds, name(item.name), item.kind || :backing,
     loop(item.loop)}
  end

  defp name(nil), do: nil

  defp name(name) do
    case String.trim(name) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp loop(loop), do: loop == true
end
