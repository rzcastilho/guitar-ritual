defmodule Fretmonk.Plans.MigrationDownTest do
  # The `down` of `allow_multiple_active_plans` refuses to lose data. DDL is transactional, so
  # running it inside the sandbox leaves the database untouched.
  use Fretmonk.DataCase, async: false

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.PlansFixtures, only: [plan_fixture: 2]

  @migration "priv/repo/migrations/20261223125507_allow_multiple_active_plans.exs"
  @order_migration "priv/repo/migrations/20261223211306_add_plan_order.exs"

  setup_all do
    [{module, _}] = Code.compile_file(@migration)
    [{order_module, _}] = Code.compile_file(@order_migration)
    {:ok, migration: module, order_migration: order_module}
  end

  defp run_down(module) do
    Ecto.Migration.Runner.run(
      Repo,
      Repo.config(),
      20_261_223_125_507,
      module,
      :forward,
      :down,
      :down,
      log: false
    )
  end

  test "refuses while a user holds two active plans", %{migration: module} do
    scope = scope_fixture()
    plan_fixture(scope, name: "One", active: true)
    plan_fixture(scope, name: "Two", active: true)

    assert_raise Postgrex.Error, ~r/more than one active plan/, fn -> run_down(module) end
  end

  test "restores the unique index and the old limits when nothing would be lost", %{
    migration: module
  } do
    scope = scope_fixture()
    plan_fixture(scope, name: "One", active: true)

    run_down(module)

    assert %{rows: [[definition]]} =
             Repo.query!(
               "SELECT indexdef FROM pg_indexes WHERE indexname = 'plans_user_id_active_index'"
             )

    assert definition =~ "UNIQUE"

    assert_raise Postgrex.Error, ~r/practice_sessions_block_count_range/, fn ->
      Repo.query!("""
      INSERT INTO practice_sessions (id, user_id, date, weekday, minutes, block_count, inserted_at)
      VALUES (gen_random_uuid(), '#{scope.user.id}', '2026-06-01', 1, 60, 31, now())
      """)
    end
  end

  describe "add_plan_order down (054)" do
    defp run_order_down(module) do
      Ecto.Migration.Runner.run(
        Repo,
        Repo.config(),
        20_261_223_211_306,
        module,
        :forward,
        :down,
        :down,
        log: false
      )
    end

    defp insert_change(user_id, action) do
      Repo.query!(
        "INSERT INTO plan_changes (id, user_id, action, inserted_at) VALUES ($1, $2, $3, now())",
        [Ecto.UUID.bingenerate(), Ecto.UUID.dump!(user_id), action]
      )
    end

    test "refuses while a move change is recorded", %{order_migration: module} do
      scope = scope_fixture()
      insert_change(scope.user.id, "move")

      assert_raise Postgrex.Error, ~r/a move change is recorded/, fn -> run_order_down(module) end
    end

    test "drops the columns and restores the old action list", %{order_migration: module} do
      scope = scope_fixture()
      insert_change(scope.user.id, "deactivate")

      run_order_down(module)

      assert %{rows: []} =
               Repo.query!("""
               SELECT 1 FROM information_schema.columns
               WHERE (table_name = 'plans' AND column_name = 'order_position')
                  OR (table_name = 'users' AND column_name = 'custom_plan_order')
               """)

      assert_raise Postgrex.Error, ~r/plan_changes_action_valid/, fn ->
        insert_change(scope.user.id, "move")
      end

      assert %{num_rows: 1} = insert_change(scope.user.id, "activate")
    end
  end
end
