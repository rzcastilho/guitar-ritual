defmodule GuitarRitual.Repo.Migrations.SupportMultiplePlans do
  use Ecto.Migration

  def up do
    drop unique_index(:plans, [:user_id], name: :plans_user_id_index)
    create index(:plans, [:user_id], name: :plans_user_id_index)

    alter table(:plans) do
      add :active, :boolean, null: false, default: false
    end

    # FR-013: every existing single plan becomes the active one.
    execute "UPDATE plans SET active = true"

    create unique_index(:plans, [:user_id], where: "active", name: :plans_user_id_active_index)

    alter table(:plan_changes) do
      add :action, :text
      add :result, :map
    end

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate')"
           )
  end

  def down do
    execute """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM plans GROUP BY user_id HAVING count(*) > 1) THEN
        RAISE EXCEPTION 'cannot roll back: a user holds more than one plan';
      END IF;
    END $$
    """

    drop constraint(:plan_changes, :plan_changes_action_valid)

    alter table(:plan_changes) do
      remove :result
      remove :action
    end

    drop unique_index(:plans, [:user_id], name: :plans_user_id_active_index)

    alter table(:plans) do
      remove :active
    end

    drop index(:plans, [:user_id], name: :plans_user_id_index)
    create unique_index(:plans, [:user_id], name: :plans_user_id_index)
  end
end
