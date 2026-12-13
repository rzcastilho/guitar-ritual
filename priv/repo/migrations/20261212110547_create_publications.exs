defmodule Fretmonk.Repo.Migrations.CreatePublications do
  use Ecto.Migration

  @topics "'technique','scales','chords','rhythm','improvisation','music-theory','ear-training','repertoire'"

  def up do
    create table(:publications, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :source_plan_id, references(:plans, type: :binary_id, on_delete: :nilify_all)
      add :title, :text, null: false
      add :title_key, :text, null: false
      add :description, :text, null: false
      add :level, :text, null: false
      add :topics, {:array, :text}, null: false
      add :search_text, :text, null: false
      add :study_days, :smallint, null: false
      add :weekly_minutes, :integer, null: false
      add :content, :map, null: false
      add :content_digest, :binary, null: false
      add :published_at, :utc_datetime_usec, null: false

      timestamps(type: :utc_datetime_usec)
    end

    execute(
      """
      ALTER TABLE publications
      ADD COLUMN search_document tsvector
      GENERATED ALWAYS AS (to_tsvector('simple', search_text)) STORED
      """,
      "ALTER TABLE publications DROP COLUMN search_document"
    )

    create constraint(:publications, :publications_title_length,
             check: "char_length(title) BETWEEN 1 AND 100"
           )

    create constraint(:publications, :publications_description_length,
             check: "char_length(description) BETWEEN 1 AND 2000"
           )

    create constraint(:publications, :publications_level_valid,
             check: "level IN ('beginner','intermediate','advanced')"
           )

    create constraint(:publications, :publications_topics_valid,
             check: "cardinality(topics) BETWEEN 1 AND 8 AND topics <@ ARRAY[#{@topics}]::text[]"
           )

    create constraint(:publications, :publications_study_days_range,
             check: "study_days BETWEEN 1 AND 7"
           )

    create constraint(:publications, :publications_weekly_minutes_range,
             check: "weekly_minutes BETWEEN 5 AND 25200"
           )

    create unique_index(:publications, [:source_plan_id],
             where: "source_plan_id IS NOT NULL",
             name: :publications_source_plan_id_index
           )

    create index(:publications, ["published_at DESC", :title_key, :id],
             name: :publications_list_order_index
           )

    execute(
      "CREATE INDEX publications_search_index ON publications USING GIN (search_document)",
      "DROP INDEX publications_search_index"
    )

    execute(
      "CREATE INDEX publications_topics_index ON publications USING GIN (topics)",
      "DROP INDEX publications_topics_index"
    )

    create index(:publications, [:user_id], name: :publications_user_id_index)

    drop constraint(:plans, :plans_origin_valid)

    create constraint(:plans, :plans_origin_valid,
             check: "origin IN ('own','gallery','community')"
           )

    drop constraint(:plans, :plans_source_consistent)

    create constraint(:plans, :plans_source_consistent,
             check: """
             (origin = 'own' AND source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
             OR (origin = 'gallery' AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')
             OR (origin = 'community' AND source_key IS NOT NULL AND source_title IS NOT NULL AND char_length(source_author) BETWEEN 1 AND 200)
             """
           )

    drop constraint(:exercises, :exercises_source_consistent)

    create constraint(:exercises, :exercises_source_consistent,
             check: """
             (source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
             OR (user_id IS NOT NULL AND source_key IS NOT NULL AND source_title IS NOT NULL AND char_length(source_author) BETWEEN 1 AND 200)
             """
           )

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate','copy','publish')"
           )
  end

  def down do
    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate','copy')"
           )

    drop constraint(:exercises, :exercises_source_consistent)

    create constraint(:exercises, :exercises_source_consistent,
             check: """
             (source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
             OR (user_id IS NOT NULL AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')
             """
           )

    drop constraint(:plans, :plans_source_consistent)

    create constraint(:plans, :plans_source_consistent,
             check: """
             (origin = 'own' AND source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
             OR (origin = 'gallery' AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')
             """
           )

    drop constraint(:plans, :plans_origin_valid)
    create constraint(:plans, :plans_origin_valid, check: "origin IN ('own','gallery')")

    drop table(:publications)
  end
end
