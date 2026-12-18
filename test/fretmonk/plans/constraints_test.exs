defmodule Fretmonk.Plans.ConstraintsTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures

  @valid %{
    day: 1,
    position: 0,
    duration_minutes: 15,
    start_bpm: 60,
    target_bpm: 120,
    tools: [],
    notes: ""
  }

  setup do
    scope = scope_fixture()
    plan = plan_fixture(scope)
    {:ok, scope: scope, plan: plan, exercise: exercise_fixture(scope)}
  end

  defp insert_block(plan, exercise, overrides) do
    attrs = Map.merge(@valid, Map.new(overrides))
    now = DateTime.utc_now()

    Repo.query!(
      """
      INSERT INTO plan_blocks (id, plan_id, exercise_id, day, position, duration_minutes,
        start_bpm, target_bpm, tools, notes, inserted_at, updated_at)
      VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $11)
      """,
      [
        Ecto.UUID.bingenerate(),
        Ecto.UUID.dump!(plan.id),
        Ecto.UUID.dump!(exercise.id),
        attrs.day,
        attrs.position,
        attrs.duration_minutes,
        attrs.start_bpm,
        attrs.target_bpm,
        attrs.tools,
        attrs.notes,
        now
      ]
    )
  end

  # CHECK constraints are evaluated before the foreign-key triggers, so a random gallery plan id
  # is enough to reach `gallery_plan_blocks_tools_valid`.
  defp insert_gallery_block(_plan, exercise, tools) do
    now = DateTime.utc_now()

    Repo.query!(
      """
      INSERT INTO gallery_plan_blocks (id, gallery_plan_id, exercise_id, day, position,
        duration_minutes, start_bpm, target_bpm, tools, inserted_at, updated_at)
      VALUES ($1, $2, $3, 1, 1, 15, 60, 120, $4, $5, $5)
      """,
      [Ecto.UUID.bingenerate(), Ecto.UUID.bingenerate(), Ecto.UUID.dump!(exercise.id), tools, now]
    )
  end

  defp assert_constraint(name, fun) do
    error = assert_raise Postgrex.Error, fn -> fun.() end
    assert error.postgres.constraint == name
  end

  test "a valid row is accepted", %{plan: plan, exercise: exercise} do
    assert %{num_rows: 1} = insert_block(plan, exercise, %{})
  end

  test "plan_blocks_tools_valid accepts every storable tool, including note_reader", %{
    plan: plan,
    exercise: exercise
  } do
    tools = ["metronome", "tuner", "fretboard_scales", "recorder", "note_reader"]
    assert %{num_rows: 1} = insert_block(plan, exercise, %{tools: tools})
  end

  test "plan_blocks_tools_valid still rejects an unknown value beside note_reader", %{
    plan: plan,
    exercise: exercise
  } do
    assert_constraint("plan_blocks_tools_valid", fn ->
      insert_block(plan, exercise, %{tools: ["note_reader", "laser"]})
    end)
  end

  test "the team gallery constraint still rejects note_reader", %{plan: plan, exercise: exercise} do
    assert_constraint("gallery_plan_blocks_tools_valid", fn ->
      insert_gallery_block(plan, exercise, ["note_reader"])
    end)
  end

  for {{name, overrides}, index} <-
        Enum.with_index(
          plan_blocks_day_range: %{day: 0},
          plan_blocks_day_range: %{day: 8},
          plan_blocks_position_range: %{position: -1},
          plan_blocks_position_range: %{position: 30},
          plan_blocks_duration_valid: %{duration_minutes: 0},
          plan_blocks_duration_valid: %{duration_minutes: 17},
          plan_blocks_duration_valid: %{duration_minutes: 125},
          plan_blocks_start_bpm_valid: %{start_bpm: 39},
          plan_blocks_start_bpm_valid: %{start_bpm: 241},
          plan_blocks_target_bpm_valid: %{target_bpm: 39},
          plan_blocks_target_bpm_valid: %{target_bpm: 241},
          plan_blocks_tools_valid: %{tools: ["laser"]},
          plan_blocks_notes_length: %{notes: String.duplicate("a", 2001)}
        ) do
    test "#{name} rejects case #{index}", %{plan: plan, exercise: exercise} do
      assert_constraint(unquote(Atom.to_string(name)), fn ->
        insert_block(plan, exercise, unquote(Macro.escape(overrides)))
      end)
    end
  end

  test "two blocks cannot share a position of a day at commit", %{plan: plan, exercise: exercise} do
    insert_block(plan, exercise, %{day: 2, position: 0})

    assert_constraint("plan_blocks_plan_day_position_index", fn ->
      insert_block(plan, exercise, %{day: 2, position: 0})
      Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")
    end)
  end

  test "plan name and origin are checked", %{scope: scope} do
    other = scope_fixture()

    assert_constraint("plans_name_length", fn -> insert_plan(other.user.id, "", "own") end)

    assert_constraint("plans_name_length", fn ->
      insert_plan(other.user.id, String.duplicate("n", 101), "own")
    end)

    assert_constraint("plans_origin_valid", fn -> insert_plan(other.user.id, "ok", "copied") end)

    # Several plans per user are allowed (010); only one of them may be active.
    assert %{num_rows: 1} = insert_plan(scope.user.id, "again", "own")
  end

  defp insert_plan(user_id, name, origin) do
    now = DateTime.utc_now()

    Repo.query!(
      "INSERT INTO plans (id, user_id, name, origin, inserted_at, updated_at) VALUES ($1, $2, $3, $4, $5, $5)",
      [Ecto.UUID.bingenerate(), Ecto.UUID.dump!(user_id), name, origin, now]
    )
  end
end
