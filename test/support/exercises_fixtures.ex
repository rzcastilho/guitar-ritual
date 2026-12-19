defmodule Fretmonk.ExercisesFixtures do
  @moduledoc "Test helpers for creating exercises."

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Exercises

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]

  @doc "A scope for a freshly created user."
  def scope_fixture(user \\ user_fixture()),
    do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  def valid_exercise_attrs(attrs \\ %{}) do
    Enum.into(attrs, %{
      name: "Exercise #{System.unique_integer([:positive])}",
      category: :technique,
      default_duration_minutes: 15,
      default_start_bpm: 60,
      default_target_bpm: 120,
      instructions: ""
    })
  end

  def exercise_fixture(%Scope{} = scope, attrs \\ %{}) do
    {:ok, exercise, _warnings} = Exercises.create_exercise(scope, valid_exercise_attrs(attrs))
    exercise
  end

  @doc "Creates `count` exercises named `<prefix> 001`, `<prefix> 002`, …"
  def exercise_fixtures(%Scope{} = scope, count, prefix \\ "Exercise") do
    for n <- 1..count//1 do
      number = n |> Integer.to_string() |> String.pad_leading(3, "0")
      exercise_fixture(scope, %{name: "#{prefix} #{number}"})
    end
  end

  @doc """
  Params for `count` clips (string keys, index → clip map as a form would send),
  with deterministic video ids `vid00000001`, `vid00000002`, …
  """
  def clip_attrs(count, overrides \\ %{}) when is_integer(count) and count >= 0 do
    for n <- 1..count//1, into: %{} do
      clip =
        Map.merge(
          %{
            "video_id" => "vid" <> String.pad_leading(Integer.to_string(n), 8, "0"),
            "start_seconds" => 0,
            "end_seconds" => 60,
            "name" => "Clip #{n}",
            "loop" => false
          },
          overrides
        )

      {Integer.to_string(n - 1), clip}
    end
  end

  @doc """
  Params for `count` audio items (string keys, index → item map as a form would send),
  with deterministic links `https://audio.fretmonk.test/track-1.mp3`, …
  """
  def audio_attrs(count, overrides \\ %{}) when is_integer(count) and count >= 0 do
    for n <- 1..count//1, into: %{} do
      item =
        Map.merge(
          %{
            "url" => "https://audio.fretmonk.test/track-#{n}.mp3",
            "start_seconds" => 0,
            "end_seconds" => 60,
            "name" => "Audio #{n}",
            "kind" => "backing"
          },
          overrides
        )

      {Integer.to_string(n - 1), item}
    end
  end

  @doc "Exercise attrs (string keys) carrying `count` audio items."
  def exercise_attrs_with_audio(count, attrs \\ %{}) do
    attrs
    |> valid_exercise_attrs()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.put("audio_items", audio_attrs(count))
  end

  @doc "Exercise attrs (string keys) carrying `count` clips."
  def exercise_attrs_with_clips(count, attrs \\ %{}) do
    attrs
    |> valid_exercise_attrs()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.put("clips", clip_attrs(count))
  end

  @doc """
  A tablature of the editor's list value (string keys: `label`, `signature`, `measures`,
  `tempo_hint`, `notes`). `overrides` replace any key; a blank unlabeled 4/4 tablature of two
  measures by default.
  """
  def tablature_variation(overrides \\ %{}) do
    Map.merge(
      %{
        "label" => nil,
        "signature" => "4/4",
        "measures" => 2,
        "tempo_hint" => nil,
        "notes" => []
      },
      Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
    )
  end

  @doc """
  Exercise attrs (string keys) carrying tablatures and optional tuning.

  Options: `:tablatures` (a list of `tablature_variation/1` maps or override maps; when given it
  replaces the single-tablature options below), else one unlabeled tablature built from
  `:signature` (default `"4/4"`), `:measures` (default `2`) and `:notes` (compact
  `[string, position, fret | "x", technique | nil]` rows, default none); `:tuning` (omitted
  when not given) and `:form` (`true` gives the compact JSON string the editor sends, `false`
  the equivalent list).
  """
  def exercise_attrs_with_tablature(opts \\ [], attrs \\ %{}) do
    tablatures =
      case Keyword.fetch(opts, :tablatures) do
        {:ok, list} ->
          Enum.map(list, &tablature_variation/1)

        :error ->
          [
            tablature_variation(%{
              "signature" => Keyword.get(opts, :signature, "4/4"),
              "measures" => Keyword.get(opts, :measures, 2),
              "notes" => Keyword.get(opts, :notes, [])
            })
          ]
      end

    tablatures =
      if Keyword.get(opts, :form, true), do: Jason.encode!(tablatures), else: tablatures

    base =
      attrs
      |> valid_exercise_attrs()
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put("tablatures", tablatures)

    case Keyword.fetch(opts, :tuning) do
      {:ok, tuning} -> Map.put(base, "tuning", tuning)
      :error -> base
    end
  end

  @doc "The default fretboard region (string keys, every sub-key present); `overrides` replace sub-keys."
  def default_region(overrides \\ %{}) do
    Map.merge(
      %{"kind" => "whole", "from" => 0, "to" => 17, "shape" => "E", "position" => 1},
      Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
    )
  end

  @doc """
  A fretboard configuration (string keys); `overrides` replace keys. It carries no `region` until
  the server requires one; pass `%{"region" => default_region(...)}` to include it. `marks` and
  `name` default to `[]` and `""`; override them like any other key.
  """
  def fretboard_config(overrides \\ %{}) do
    Map.merge(
      %{
        "mode" => "scale",
        "root" => 0,
        "scale" => "major",
        "chord" => "major",
        "chord_root" => 0,
        "extras" => [],
        "highlights" => [0],
        "strings" => List.duplicate(true, 6),
        "label" => "interval",
        "mirrored" => false,
        "marks" => [],
        "name" => ""
      },
      Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
    )
  end

  @doc """
  Exercise attrs (string keys) carrying a fretboard diagram. `overrides` replace config keys;
  options: `:form` (`true` gives the compact JSON string the editor sends, `false` the map),
  `:value` (a raw value such as `"blank"` used instead of the config) and `:tuning`.
  """
  def exercise_attrs_with_fretboard(overrides \\ %{}, opts \\ [], attrs \\ %{}) do
    value =
      case Keyword.fetch(opts, :value) do
        {:ok, raw} ->
          raw

        :error ->
          config = fretboard_config(overrides)
          if Keyword.get(opts, :form, true), do: Jason.encode!(config), else: config
      end

    base =
      attrs
      |> valid_exercise_attrs()
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put("fretboard", value)

    case Keyword.fetch(opts, :tuning) do
      {:ok, tuning} -> Map.put(base, "tuning", tuning)
      :error -> base
    end
  end

  @doc "A valid fretted chord (Am); `overrides` replace top-level keys (string keys)."
  def chord_fixture(overrides \\ %{}) do
    Map.merge(
      %{
        "name" => "Am",
        "starting_fret" => 1,
        "strings" => [
          %{"state" => "muted"},
          %{"state" => "open"},
          %{"state" => "fretted", "row" => 2, "finger" => 2},
          %{"state" => "fretted", "row" => 2, "finger" => 3},
          %{"state" => "fretted", "row" => 1, "finger" => 1},
          %{"state" => "open"}
        ],
        "barre" => nil
      },
      Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
    )
  end

  @doc "A valid barre chord (F, barre on row 1 from the 6th string)."
  def barre_chord_fixture(overrides \\ %{}) do
    chord_fixture(
      Map.merge(
        %{
          "name" => "F",
          "strings" => [
            %{"state" => "fretted", "row" => 1, "finger" => 1},
            %{"state" => "fretted", "row" => 3, "finger" => 3},
            %{"state" => "fretted", "row" => 3, "finger" => 4},
            %{"state" => "fretted", "row" => 2, "finger" => 2},
            %{"state" => "fretted", "row" => 1, "finger" => 1},
            %{"state" => "fretted", "row" => 1, "finger" => 1}
          ],
          "barre" => %{"row" => 1, "from" => 6}
        },
        Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
      )
    )
  end

  @doc "A valid chord starting above the first fret (Bm at fret 2, barre from the 5th string)."
  def above_first_fret_chord_fixture(overrides \\ %{}) do
    chord_fixture(
      Map.merge(
        %{
          "name" => "Bm",
          "starting_fret" => 2,
          "strings" => [
            %{"state" => "muted"},
            %{"state" => "fretted", "row" => 1, "finger" => 1},
            %{"state" => "fretted", "row" => 3, "finger" => 3},
            %{"state" => "fretted", "row" => 3, "finger" => 4},
            %{"state" => "fretted", "row" => 2, "finger" => 2},
            %{"state" => "fretted", "row" => 1, "finger" => 1}
          ],
          "barre" => %{"row" => 1, "from" => 5}
        },
        Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
      )
    )
  end

  @doc "A valid chord that carries its root and variation (Am7 with a thumb on the 6th string)."
  def rooted_chord_fixture(overrides \\ %{}) do
    chord_fixture(
      Map.merge(
        %{
          "name" => "Am7",
          "root" => "A",
          "variation" => "m7",
          "strings" => [
            %{"state" => "fretted", "row" => 2, "finger" => "T"},
            %{"state" => "open"},
            %{"state" => "fretted", "row" => 2, "finger" => 2},
            %{"state" => "open"},
            %{"state" => "fretted", "row" => 1, "finger" => 1},
            %{"state" => "open"}
          ]
        },
        Map.new(overrides, fn {key, value} -> {to_string(key), value} end)
      )
    )
  end

  @doc "Exercise attrs (string keys) carrying `chords` as the compact JSON string the editor sends."
  def exercise_attrs_with_chords(chords \\ [chord_fixture()], attrs \\ %{}) do
    attrs
    |> valid_exercise_attrs()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.put("chords", Jason.encode!(chords))
  end
end
