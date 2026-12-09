defmodule GuitarRitual.Plans.MigrationTest do
  # Mirrors the `support_multiple_plans` migration: what its data step does to an existing
  # single plan and what its indexes allow afterwards.
  use GuitarRitual.DataCase, async: true

  import GuitarRitual.ExercisesFixtures
  import GuitarRitual.PlansFixtures

  alias GuitarRitual.Plans.Plan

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
    assert [%{id: id}] = GuitarRitual.Plans.snapshot(scope, plan.id).blocks
    assert id == block.id
  end

  test "the partial index refuses a second active plan for one user" do
    scope = scope_fixture()
    insert_plan(scope.user.id, "One", true)

    assert_constraint("plans_user_id_active_index", fn ->
      insert_plan(scope.user.id, "Two", true)
    end)

    other = scope_fixture()
    assert %{num_rows: 1} = insert_plan(other.user.id, "Other user", true)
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

    for action <- [nil, "create", "duplicate", "rename", "delete", "activate"],
        do: assert(%{num_rows: 1} = insert.(action))

    assert_constraint("plan_changes_action_valid", fn -> insert.("explode") end)
  end
end
