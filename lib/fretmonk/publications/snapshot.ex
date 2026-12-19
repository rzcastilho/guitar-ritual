defmodule Fretmonk.Publications.Snapshot do
  @moduledoc """
  Builds, fingerprints and reads the frozen document of a publication (data-model.md § 2).

  Pure: it takes already-loaded rows and touches no database. The document is assembled from an
  explicit allow-list of fields, so a column added to a row later (block notes, ids, owner,
  tempo history) can never leak into a publication (research R-04).

  Inputs to `build/2`, both lists of maps or structs:

    * block rows: `:day`, `:position`, `:duration_minutes`, `:start_bpm`, `:target_bpm`,
      `:tools`, `:exercise_id`;
    * exercise rows: `:id`, `:name`, `:category`, `:default_duration_minutes`,
      `:default_start_bpm`, `:default_target_bpm`, `:instructions`, `:tuning`, `:tablatures`
      (`TabVariation` structs), `:fretboard`, `:clips` and `:audio_items` (in position order).
  """

  alias Fretmonk.Exercises.{
    AudioItem,
    AudioLink,
    Category,
    ChordLabelMode,
    TabNote,
    TabVariation,
    VideoClip,
    YouTubeLink
  }

  alias Fretmonk.Plans
  alias Fretmonk.Plans.Tool

  @version 1

  @type document :: %{String.t() => term()}

  @doc """
  The snapshot document of the plan, or `{:error, :no_blocks}` for an empty plan, or
  `{:error, {:invalid_media, exercise_name}}` for the first exercise (in first-use order) whose
  video id is not a YouTube video or whose audio link is not a valid `https` address.
  """
  @spec build([map()], [map()]) ::
          {:ok, document()} | {:error, :no_blocks | {:invalid_media, String.t()}}
  def build([], _exercises), do: {:error, :no_blocks}

  def build(blocks, exercises) do
    blocks = Enum.sort_by(blocks, &{&1.day, &1.position})
    by_id = Map.new(exercises, &{&1.id, &1})
    used = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()
    refs = used |> Enum.with_index(1) |> Map.new(fn {id, n} -> {id, Integer.to_string(n)} end)

    used_exercises = Enum.map(used, &Map.fetch!(by_id, &1))

    with :ok <- validate_media(used_exercises) do
      {:ok,
       %{
         "v" => @version,
         "blocks" => blocks |> dense_positions() |> Enum.map(&block(&1, refs)),
         "exercises" => Enum.map(used_exercises, &exercise(&1, Map.fetch!(refs, &1.id)))
       }}
    end
  end

  @doc """
  SHA-256 of the deterministic encoding of the document and the form values (title,
  description, level, topics). The preview and the confirmation compute it the same way.
  """
  @spec digest(document(), map()) :: binary()
  def digest(document, form) do
    values = Map.take(form, [:title, :description, :level, :topics])
    :crypto.hash(:sha256, :erlang.term_to_binary({document, values}, [:deterministic]))
  end

  @doc """
  The document as it reads back from the database (string keys, JSON scalars): the form to
  compare a freshly built document with a stored one.
  """
  @spec normalize(document()) :: document()
  def normalize(document), do: document |> Jason.encode!() |> Jason.decode!()

  @doc """
  A stored document as it reads today: the legacy `fretboard_scales` tool and `note_reader` are
  dropped from every block, so a snapshot taken before they were retired or added compares equal
  to a fresh build (R-12).
  """
  @spec readable(document()) :: document()
  def readable(%{"blocks" => blocks} = document) when is_list(blocks) do
    blocks =
      Enum.map(blocks, fn block ->
        Map.update(block, "tools", [], fn tools ->
          tools |> Tool.publishable() |> Enum.map(&Atom.to_string/1)
        end)
      end)

    %{document | "blocks" => blocks}
  end

  def readable(document), do: document

  @doc "Days with at least one block, minutes of the week."
  @spec summary(document()) :: %{study_days: non_neg_integer(), weekly_minutes: non_neg_integer()}
  def summary(%{"blocks" => blocks}) do
    %{
      study_days: blocks |> Enum.map(& &1["day"]) |> Enum.uniq() |> length(),
      weekly_minutes: blocks |> Enum.map(& &1["duration_minutes"]) |> Enum.sum()
    }
  end

  @doc """
  The read model of a publication's content (data-model.md § 8): blocks with the exercise name
  and category, exercises with material counts, and `totals`. Works on a document built here or
  read back from the database.
  """
  @spec detail(document()) :: map()
  def detail(%{"blocks" => blocks, "exercises" => exercises} = document) do
    by_ref = Map.new(exercises, &{&1["ref"], &1})

    detail_blocks =
      Enum.map(blocks, fn block ->
        exercise = Map.fetch!(by_ref, block["exercise"])

        %{
          day: block["day"],
          position: block["position"],
          duration_minutes: block["duration_minutes"],
          start_bpm: block["start_bpm"],
          target_bpm: block["target_bpm"],
          tools: tools(block["tools"]),
          template: %{
            key: exercise["ref"],
            name: exercise["name"],
            category: category(exercise["category"])
          }
        }
      end)

    %{
      blocks: detail_blocks,
      exercises: Enum.map(exercises, &detail_exercise/1),
      totals: Plans.totals(%{blocks: detail_blocks})
    }
    |> Map.merge(summary(document))
  end

  @tunings [:standard, :drop_d, :half_step_down]

  @doc """
  One frozen exercise of the document as the read-only views and the copy consume it: category,
  tuning and kinds as atoms, tablature notes, clips and audio as the schema structs (their `id`
  is the position in the list; nothing is ever read back by it), and the material counts.
  """
  @spec template(map()) :: map()
  def template(exercise) do
    %{
      key: exercise["ref"],
      name: exercise["name"],
      category: category(exercise["category"]),
      default_duration_minutes: exercise["default_duration_minutes"],
      default_start_bpm: exercise["default_start_bpm"],
      default_target_bpm: exercise["default_target_bpm"],
      instructions: exercise["instructions"],
      tuning: Enum.find(@tunings, :standard, &(Atom.to_string(&1) == exercise["tuning"])),
      tablatures: exercise |> tablatures() |> Enum.map(&tab_variation_struct/1),
      fretboard: exercise["fretboard"],
      chords: chords(exercise),
      chord_label_mode: ChordLabelMode.read(exercise["chord_label_mode"]),
      clips: exercise["clips"] |> Enum.with_index() |> Enum.map(&clip_struct/1),
      audio_items: exercise["audio"] |> Enum.with_index() |> Enum.map(&audio_struct/1),
      material: detail_exercise(exercise).material
    }
  end

  # The frozen tablatures of an exercise for both document shapes (contracts/sharing-formats.md
  # § 1): `"tablatures"` when present, otherwise the legacy keys of a single unlabeled tablature
  # with no tempo hint, so documents published before this feature still load.
  @spec tablatures(map()) :: [map()]
  def tablatures(%{"tablatures" => list}) when is_list(list), do: list

  def tablatures(exercise) do
    [
      %{
        "label" => nil,
        "signature" => exercise["tab_signature"],
        "measures" => exercise["tab_measures"],
        "tempo_hint" => nil,
        "notes" => exercise["tab_notes"] || []
      }
    ]
  end

  defp tab_variation_struct(variation) do
    %TabVariation{
      label: variation["label"],
      signature: variation["signature"],
      measures: variation["measures"],
      tempo_hint: variation["tempo_hint"],
      notes: Enum.map(variation["notes"], &tab_note_struct/1)
    }
  end

  defp tab_note_struct(note) do
    %TabNote{
      string: note["string"],
      position: note["position"],
      fret: note["fret"],
      muted: note["muted"],
      technique: note["technique"]
    }
  end

  defp clip_struct({clip, index}) do
    %VideoClip{
      id: "clip-#{index}",
      position: index,
      video_id: clip["video_id"],
      start_seconds: clip["start_seconds"],
      end_seconds: clip["end_seconds"],
      name: clip["name"],
      loop: clip["loop"]
    }
  end

  defp audio_struct({item, index}) do
    %AudioItem{
      id: "audio-#{index}",
      position: index,
      url: item["url"],
      start_seconds: item["start_seconds"],
      end_seconds: item["end_seconds"],
      name: item["name"],
      kind: if(item["kind"] == "reference", do: :reference, else: :backing),
      loop: item["loop"]
    }
  end

  defp detail_exercise(exercise) do
    %{
      key: exercise["ref"],
      name: exercise["name"],
      category: category(exercise["category"]),
      instructions: exercise["instructions"],
      material: %{
        clips: length(exercise["clips"]),
        audio: length(exercise["audio"]),
        tablature?: Enum.any?(tablatures(exercise), &(&1["notes"] != [])),
        fretboard?: not is_nil(exercise["fretboard"]),
        chords: length(chords(exercise))
      },
      chord_label_mode: ChordLabelMode.read(exercise["chord_label_mode"])
    }
  end

  # Documents published before chords existed carry no key.
  defp chords(exercise), do: Map.get(exercise, "chords") || []

  defp category(value), do: Enum.find(Category.values(), &(Atom.to_string(&1) == value))

  defp tools(values), do: Tool.publishable(values || [])

  # Positions are renumbered per day from 0 without gaps, whatever the rows held.
  defp dense_positions(blocks) do
    blocks
    |> Enum.chunk_by(& &1.day)
    |> Enum.flat_map(fn day_blocks ->
      Enum.with_index(day_blocks)
    end)
  end

  defp block({block, position}, refs) do
    %{
      "day" => block.day,
      "position" => position,
      "duration_minutes" => block.duration_minutes,
      "start_bpm" => block.start_bpm,
      "target_bpm" => block.target_bpm,
      "tools" => block.tools |> Tool.publishable() |> Enum.map(&Atom.to_string/1),
      "exercise" => Map.fetch!(refs, block.exercise_id)
    }
  end

  defp exercise(exercise, ref) do
    %{
      "ref" => ref,
      "name" => exercise.name,
      "category" => to_string(exercise.category),
      "default_duration_minutes" => exercise.default_duration_minutes,
      "default_start_bpm" => exercise.default_start_bpm,
      "default_target_bpm" => exercise.default_target_bpm,
      "instructions" => exercise.instructions || "",
      "tuning" => to_string(exercise.tuning),
      "fretboard" => exercise.fretboard,
      "clips" => exercise.clips |> Enum.map(&clip/1),
      "audio" => exercise.audio_items |> Enum.map(&audio/1)
    }
    |> put_tablatures(exercise.tablatures)
    |> put_chords(Map.get(exercise, :chords))
    |> put_label_mode(Map.get(exercise, :chord_label_mode))
  end

  # One unlabeled tablature with no tempo hint keeps the legacy keys, so documents of existing
  # publications stay byte-identical and their digests do not change; anything else is a
  # `"tablatures"` list without the legacy keys (contracts/sharing-formats.md § 1).
  defp put_tablatures(document, [%{label: nil, tempo_hint: nil} = tab]) do
    Map.merge(document, %{
      "tab_signature" => tab.signature,
      "tab_measures" => tab.measures,
      "tab_notes" => Enum.map(tab.notes || [], &tab_note/1)
    })
  end

  defp put_tablatures(document, tablatures) do
    Map.put(document, "tablatures", Enum.map(tablatures, &tab_variation/1))
  end

  defp tab_variation(tab) do
    %{
      "label" => tab.label,
      "signature" => tab.signature,
      "measures" => tab.measures,
      "tempo_hint" => tab.tempo_hint,
      "notes" => Enum.map(tab.notes || [], &tab_note/1)
    }
  end

  # Emitted only for `intervals`, so documents of existing publications stay byte-identical.
  defp put_label_mode(document, mode) do
    if ChordLabelMode.read(mode) == "intervals",
      do: Map.put(document, "chord_label_mode", "intervals"),
      else: document
  end

  # Emitted only when non-empty, so publications of exercises without chords stay unchanged.
  defp put_chords(document, chords) when chords in [nil, []], do: document
  defp put_chords(document, chords), do: Map.put(document, "chords", chords)

  defp tab_note(note) do
    %{
      "string" => note.string,
      "position" => note.position,
      "fret" => note.fret,
      "muted" => note.muted,
      "technique" => note.technique
    }
  end

  defp clip(clip) do
    %{
      "video_id" => clip.video_id,
      "start_seconds" => clip.start_seconds,
      "end_seconds" => clip.end_seconds,
      "name" => clip.name,
      "loop" => clip.loop
    }
  end

  defp audio(item) do
    %{
      "url" => item.url,
      "start_seconds" => item.start_seconds,
      "end_seconds" => item.end_seconds,
      "name" => item.name,
      "kind" => to_string(item.kind),
      "loop" => item.loop
    }
  end

  # The exercise editor's rules, applied again: rows saved before today's rules may not pass.
  defp validate_media(exercises) do
    case Enum.find(exercises, &(not valid_media?(&1))) do
      nil -> :ok
      %{name: name} -> {:error, {:invalid_media, name}}
    end
  end

  defp valid_media?(exercise) do
    Enum.all?(
      exercise.clips,
      &(is_binary(&1.video_id) and
          YouTubeLink.video_id(YouTubeLink.watch_url(&1.video_id)) == {:ok, &1.video_id})
    ) and
      Enum.all?(exercise.audio_items, &(AudioLink.validate(&1.url) == {:ok, &1.url}))
  end
end
