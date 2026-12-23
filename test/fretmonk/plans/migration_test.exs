defmodule Fretmonk.Plans.MigrationTest do
  # Mirrors the `support_multiple_plans` migration: what its data step does to an existing
  # single plan and what its indexes allow afterwards.
  use Fretmonk.DataCase, async: true

  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures

  alias Fretmonk.Plans.Plan

  defp assert_constraint(name, fun) do
    error = assert_raise Postgrex.Error, fn -> fun.() end
    assert error.postgres.constraint == name
  end

  defp insert_plan(user_id, name, active) do
    now = DateTime.utc_now()

    Repo.query!(
      "INSERT INTO plans (id, user_id, name, origin, active, inserted_at, updated_at) VALUES ($1, $2, $3, 'own', $4, $5, $5)",
      [Ecto.UUID.bingenerate(), Ecto.UUID.dump!(user_id), name, active, now]
    )
  end

  test "an existing single plan becomes active with its name and blocks unchanged" do
    scope = scope_fixture()
    plan = plan_fixture(scope, name: "Legacy", active: false)
    block = block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

    # The migration's data step.
    Repo.query!("UPDATE plans SET active = true WHERE user_id = $1", [
      Ecto.UUID.dump!(scope.user.id)
    ])

    assert %Plan{name: "Legacy", active: true} = Repo.get!(Plan, plan.id)
    assert [%{id: id}] = Fretmonk.Plans.snapshot(scope, plan.id).blocks
    assert id == block.id
  end

  test "the partial active index is no longer unique and accepts several active plans" do
    assert %{rows: [[definition]]} =
             Repo.query!(
               "SELECT indexdef FROM pg_indexes WHERE indexname = 'plans_user_id_active_index'"
             )

    refute definition =~ "UNIQUE"
    assert definition =~ "WHERE active"

    scope = scope_fixture()

    for name <- ~w(One Two Three),
        do: assert(%{num_rows: 1} = insert_plan(scope.user.id, name, true))
  end

  test "two plans per user are accepted, one active and one not" do
    scope = scope_fixture()
    assert %{num_rows: 1} = insert_plan(scope.user.id, "One", true)
    assert %{num_rows: 1} = insert_plan(scope.user.id, "Two", false)
    assert %{num_rows: 1} = insert_plan(scope.user.id, "Three", false)
  end

  test "the plans user_id index is no longer unique" do
    assert %{rows: [[definition]]} =
             Repo.query!(
               "SELECT indexdef FROM pg_indexes WHERE indexname = 'plans_user_id_index'"
             )

    refute definition =~ "UNIQUE"
  end

  test "plan_changes.action is limited to the known actions" do
    scope = scope_fixture()

    insert = fn action ->
      Repo.query!(
        "INSERT INTO plan_changes (id, user_id, action, inserted_at) VALUES ($1, $2, $3, now())",
        [Ecto.UUID.bingenerate(), Ecto.UUID.dump!(scope.user.id), action]
      )
    end

    for action <- [nil, "create", "duplicate", "rename", "delete", "activate", "deactivate"],
        do: assert(%{num_rows: 1} = insert.(action))

    assert_constraint("plan_changes_action_valid", fn -> insert.("explode") end)
  end

  test "practice_sessions accepts 90 blocks and 10,800 minutes and rejects more" do
    scope = scope_fixture()

    insert = fn minutes, block_count ->
      Repo.query!(
        """
        INSERT INTO practice_sessions (id, user_id, date, weekday, minutes, block_count, inserted_at)
        VALUES ($1, $2, '2026-06-01', 1, $3, $4, now())
        """,
        [Ecto.UUID.bingenerate(), Ecto.UUID.dump!(scope.user.id), minutes, block_count]
      )
    end

    assert %{num_rows: 1} = insert.(10_800, 90)

    assert_constraint("practice_sessions_minutes_range", fn -> insert.(10_801, 90) end)
    assert_constraint("practice_sessions_block_count_range", fn -> insert.(10_800, 91) end)
  end

  describe "plan order columns (054)" do
    test "the columns have the documented defaults" do
      scope = scope_fixture()
      plan = plan_fixture(scope, name: "Fresh", active: true)

      assert Repo.get!(Plan, plan.id).order_position == nil
      refute Fretmonk.Plans.custom_plan_order?(scope)

      assert %{rows: [["NO", "false"]]} =
               Repo.query!("""
               SELECT is_nullable, column_default FROM information_schema.columns
               WHERE table_name = 'users' AND column_name = 'custom_plan_order'
               """)
    end

    test "an active plan accepts a position, an inactive plan accepts NULL" do
      scope = scope_fixture()
      active = plan_fixture(scope, name: "On", active: true)
      inactive = plan_fixture(scope, name: "Off", active: false)

      assert {1, _} =
               Repo.update_all(from(p in Plan, where: p.id == ^active.id),
                 set: [order_position: 2]
               )

      assert Repo.get!(Plan, active.id).order_position == 2
      assert Repo.get!(Plan, inactive.id).order_position == nil
    end

    test "an inactive plan with a position is rejected" do
      scope = scope_fixture()
      inactive = plan_fixture(scope, name: "Off", active: false)

      assert_constraint("plans_order_position_inactive_null", fn ->
        Repo.query!("UPDATE plans SET order_position = 1 WHERE id = $1", [
          Ecto.UUID.dump!(inactive.id)
        ])
      end)
    end

    test "a position below 1 is rejected" do
      scope = scope_fixture()
      active = plan_fixture(scope, name: "On", active: true)

      for value <- [0, -1] do
        assert_constraint("plans_order_position_positive", fn ->
          Repo.query!("UPDATE plans SET order_position = $2 WHERE id = $1", [
            Ecto.UUID.dump!(active.id),
            value
          ])
        end)
      end
    end

    test "plan_changes_action_valid accepts 'move'" do
      scope = scope_fixture()

      assert %{num_rows: 1} =
               Repo.query!(
                 "INSERT INTO plan_changes (id, user_id, action, inserted_at) VALUES ($1, $2, 'move', now())",
                 [Ecto.UUID.bingenerate(), Ecto.UUID.dump!(scope.user.id)]
               )
    end
  end
end
