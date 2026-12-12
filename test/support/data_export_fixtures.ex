defmodule Fretmonk.DataExportFixtures do
  @moduledoc """
  Test helpers that seed one user with every kind of data the account export covers:
  exercises with clips, audio items, tablature and a fretboard; plans with blocks; tempo
  entries (one soft-deleted); completed sessions (one whose plan was deleted).
  """

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Exercises
  alias Fretmonk.ExercisesFixtures
  alias Fretmonk.Plans
  alias Fretmonk.PlansFixtures
  alias Fretmonk.PracticeFixtures

  @doc "Creates an exercise carrying `attrs` (string keys) and returns it."
  def exercise_with_attrs_fixture(%Scope{} = scope, attrs) do
    {:ok, exercise, _warnings} = Exercises.create_exercise(scope, attrs)
    exercise
  end

  @doc """
  Creates the four exercises with material for `scope`: clips, audio items, a tablature with
  tuning, and a fretboard. Returns `%{clips: e, audio: e, tablature: e, fretboard: e}`.
  """
  def exercises_with_material_fixture(%Scope{} = scope) do
    named = fn kind -> %{name: "#{kind} #{System.unique_integer([:positive])}"} end

    notes = [[3, 1, 12, nil], [1, 17, 7, "h"]]

    %{
      clips:
        exercise_with_attrs_fixture(
          scope,
          ExercisesFixtures.exercise_attrs_with_clips(2, named.("Clips"))
        ),
      audio:
        exercise_with_attrs_fixture(
          scope,
          ExercisesFixtures.exercise_attrs_with_audio(2, named.("Audio"))
        ),
      tablature:
        exercise_with_attrs_fixture(
          scope,
          ExercisesFixtures.exercise_attrs_with_tablature(
            [notes: notes, tuning: "drop_d"],
            named.("Tablature")
          )
        ),
      fretboard:
        exercise_with_attrs_fixture(
          scope,
          ExercisesFixtures.exercise_attrs_with_fretboard(
            %{"region" => ExercisesFixtures.default_region()},
            [],
            named.("Fretboard")
          )
        )
    }
  end

  @doc """
  Seeds `scope`'s user with material exercises, `plans` plans with blocks, tempo entries
  (including a soft-deleted one) and completed sessions (including one whose plan was deleted).
  Returns `%{exercises: map, plans: [plan], tempo_entries: [entry], deleted_tempo_entry: entry,
  sessions: [session], orphan_session: session}`.
  """
  def full_account_fixture(%Scope{} = scope, opts \\ []) do
    plan_count = Keyword.get(opts, :plans, 3)
    exercises = exercises_with_material_fixture(scope)
    first_exercise = exercises.clips

    plans =
      for n <- 1..plan_count//1 do
        plan = PlansFixtures.plan_fixture(scope, name: "Export plan #{n}", active: n == 1)
        PlansFixtures.blocks_with_tools_and_notes_fixture(scope, plan, n, 2)
        plan
      end

    today = Date.utc_today()

    tempo_entries =
      for n <- 1..3 do
        PracticeFixtures.tempo_entry_row_fixture(scope,
          exercise: first_exercise,
          bpm: 70 + n,
          logged_at: DateTime.add(DateTime.utc_now(), -n * 3600)
        )
      end

    deleted_tempo_entry =
      PracticeFixtures.tempo_entry_row_fixture(scope,
        exercise: first_exercise,
        bpm: 99,
        deleted_at: DateTime.utc_now()
      )

    sessions =
      for n <- 1..2 do
        PracticeFixtures.completed_session_fixture(scope, Date.add(today, -n), 20 + n,
          plan_id: hd(plans).id,
          block_count: 2
        )
      end

    # A session whose plan is later deleted keeps its row with no plan reference.
    doomed = PlansFixtures.plan_fixture(scope, name: "Doomed plan", active: false)

    orphan_session =
      PracticeFixtures.completed_session_fixture(scope, Date.add(today, -3), 15,
        plan_id: doomed.id
      )

    {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), doomed.id)

    %{
      exercises: exercises,
      plans: plans,
      tempo_entries: tempo_entries,
      deleted_tempo_entry: deleted_tempo_entry,
      sessions: sessions,
      orphan_session: orphan_session
    }
  end
end
