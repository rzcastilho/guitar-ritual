defmodule GuitarRitual.Repo.Migrations.AddPlanCopyOrigin do
  use Ecto.Migration

  def up do
    alter table(:plans) do
      add :source_key, :text
      add :source_title, :text
      add :source_author, :text
    end

    alter table(:exercises) do
      add :source_key, :text
      add :source_title, :text
      add :source_author, :text
    end

    drop constraint(:plans, :plans_origin_valid)
    create constraint(:plans, :plans_origin_valid, check: "origin IN ('own','gallery')")

    create constraint(:plans, :plans_source_consistent,
             check: """
             (origin = 'own' AND source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
             OR (origin = 'gallery' AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')
             """
           )

    create constraint(:plans, :plans_source_title_length,
             check: "source_title IS NULL OR char_length(source_title) BETWEEN 1 AND 100"
           )

    create constraint(:exercises, :exercises_source_consistent,
             check: """
             (source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
             OR (user_id IS NOT NULL AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')
             """
           )

    create index(:plans, [:user_id, :source_key],
             where: "source_key IS NOT NULL",
             name: :plans_user_id_source_key_index
           )

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate','copy')"
           )

    create index(:plan_changes, [:user_id, :action, :inserted_at],
             name: :plan_changes_user_id_action_inserted_at_index
           )
  end

  def down do
    drop index(:plan_changes, [:user_id, :action, :inserted_at],
           name: :plan_changes_user_id_action_inserted_at_index
         )

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate')"
           )

    drop index(:plans, [:user_id, :source_key], name: :plans_user_id_source_key_index)
    drop constraint(:exercises, :exercises_source_consistent)
    drop constraint(:plans, :plans_source_title_length)
    drop constraint(:plans, :plans_source_consistent)
    drop constraint(:plans, :plans_origin_valid)
    create constraint(:plans, :plans_origin_valid, check: "origin IN ('own')")

    alter table(:exercises) do
      remove :source_author
      remove :source_title
      remove :source_key
    end

    alter table(:plans) do
      remove :source_author
      remove :source_title
      remove :source_key
    end
  end
end
