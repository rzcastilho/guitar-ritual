defmodule Fretmonk.Repo.Migrations.AllowMultipleActivePlans do
  use Ecto.Migration

  @actions_before "'create','duplicate','rename','delete','activate','copy','publish','update_publication','withdraw_publication'"

  def up do
    drop unique_index(:plans, [:user_id], name: :plans_user_id_active_index)
    create index(:plans, [:user_id], where: "active", name: :plans_user_id_active_index)

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check: "action IS NULL OR action IN (#{@actions_before},'deactivate')"
           )

    drop constraint(:practice_sessions, :practice_sessions_block_count_range)

    create constraint(:practice_sessions, :practice_sessions_block_count_range,
             check: "block_count BETWEEN 1 AND 90"
           )

    drop constraint(:practice_sessions, :practice_sessions_minutes_range)

    create constraint(:practice_sessions, :practice_sessions_minutes_range,
             check: "minutes BETWEEN 5 AND 10800"
           )
  end

  def down do
    execute """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM plans WHERE active GROUP BY user_id HAVING count(*) > 1) THEN
        RAISE EXCEPTION 'cannot roll back: a user holds more than one active plan';
      END IF;

      IF EXISTS (SELECT 1 FROM plan_changes WHERE action = 'deactivate') THEN
        RAISE EXCEPTION 'cannot roll back: a deactivate change is recorded';
      END IF;

      IF EXISTS (SELECT 1 FROM practice_sessions WHERE block_count > 30 OR minutes > 3600) THEN
        RAISE EXCEPTION 'cannot roll back: a practice session exceeds the old limits';
      END IF;
    END $$
    """

    drop constraint(:practice_sessions, :practice_sessions_minutes_range)

    create constraint(:practice_sessions, :practice_sessions_minutes_range,
             check: "minutes BETWEEN 5 AND 3600"
           )

    drop constraint(:practice_sessions, :practice_sessions_block_count_range)

    create constraint(:practice_sessions, :practice_sessions_block_count_range,
             check: "block_count BETWEEN 1 AND 30"
           )

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check: "action IS NULL OR action IN (#{@actions_before})"
           )

    drop index(:plans, [:user_id], name: :plans_user_id_active_index)
    create unique_index(:plans, [:user_id], where: "active", name: :plans_user_id_active_index)
  end
end
