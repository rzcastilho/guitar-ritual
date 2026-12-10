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

  @doc "Exercise attrs (string keys) carrying `count` clips."
  def exercise_attrs_with_clips(count, attrs \\ %{}) do
    attrs
    |> valid_exercise_attrs()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.put("clips", clip_attrs(count))
  end

  @doc """
  Exercise attrs (string keys) carrying a tablature and optional tuning.

  Options: `:signature` (default `"4/4"`), `:measures` (default `2`), `:notes`
  (compact `[string, position, fret | "x", technique | nil]` rows, default none),
  `:tuning` (omitted when not given) and `:form` (`true` gives the compact JSON string the
  editor sends, `false` the equivalent map).
  """
  def exercise_attrs_with_tablature(opts \\ [], attrs \\ %{}) do
    tablature = %{
      "signature" => Keyword.get(opts, :signature, "4/4"),
      "measures" => Keyword.get(opts, :measures, 2),
      "notes" => Keyword.get(opts, :notes, [])
    }

    tablature = if Keyword.get(opts, :form, true), do: Jason.encode!(tablature), else: tablature

    base =
      attrs
      |> valid_exercise_attrs()
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put("tablature", tablature)

    case Keyword.fetch(opts, :tuning) do
      {:ok, tuning} -> Map.put(base, "tuning", tuning)
      :error -> base
    end
  end
end
