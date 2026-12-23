defmodule Fretmonk.Repo.Migrations.AddPlanOrder do
  use Ecto.Migration

  @actions_before "'create','duplicate','rename','delete','activate','copy','publish','update_publication','withdraw_publication','deactivate'"

  def up do
    alter table(:plans) do
      add :order_position, :integer
    end

    alter table(:users) do
      add :custom_plan_order, :boolean, null: false, default: false
    end

    create constraint(:plans, :plans_order_position_inactive_null,
             check: "active OR order_position IS NULL"
           )

    create constraint(:plans, :plans_order_position_positive,
             check: "order_position IS NULL OR order_position >= 1"
           )

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check: "action IS NULL OR action IN (#{@actions_before},'move')"
           )
  end

  def down do
    execute """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM plan_changes WHERE action = 'move') THEN
        RAISE EXCEPTION 'cannot roll back: a move change is recorded';
      END IF;
    END $$
    """

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check: "action IS NULL OR action IN (#{@actions_before})"
           )

    drop constraint(:plans, :plans_order_position_positive)
    drop constraint(:plans, :plans_order_position_inactive_null)

    alter table(:users) do
      remove :custom_plan_order
    end

    alter table(:plans) do
      remove :order_position
    end
  end
end
