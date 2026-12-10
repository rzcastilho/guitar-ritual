defmodule GuitarRitual.Repo.Migrations.CreateGalleryPlans do
  use Ecto.Migration

  @topics "'technique','scales','chords','rhythm','improvisation','music-theory','ear-training','repertoire'"

  def up do
    create table(:gallery_plans, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :team_key, :text, null: false
      add :level, :text, null: false
      add :topics, {:array, :text}, null: false
      add :listed, :boolean, null: false, default: false
      add :title, :text, null: false
      add :title_key, :text, null: false
      add :description, :text, null: false, default: ""
      add :search_text, :text, null: false
      add :study_days, :smallint, null: false
      add :weekly_minutes, :integer, null: false
      add :content_digest, :binary, null: false
      add :published_at, :utc_datetime_usec, null: false

      timestamps(type: :utc_datetime_usec)
    end

    execute(
      """
      ALTER TABLE gallery_plans
      ADD COLUMN search_document tsvector
      GENERATED ALWAYS AS (to_tsvector('simple', search_text)) STORED
      """,
      "ALTER TABLE gallery_plans DROP COLUMN search_document"
    )

    create unique_index(:gallery_plans, [:team_key], name: :gallery_plans_team_key_index)

    create constraint(:gallery_plans, :gallery_plans_team_key_format,
             check: "team_key ~ '^[a-z0-9][a-z0-9-]{0,63}$'"
           )

    create constraint(:gallery_plans, :gallery_plans_level_valid,
             check: "level IN ('beginner','intermediate','advanced')"
           )

    create constraint(:gallery_plans, :gallery_plans_topics_valid,
             check: "cardinality(topics) >= 1 AND topics <@ ARRAY[#{@topics}]::text[]"
           )

    create constraint(:gallery_plans, :gallery_plans_study_days_range,
             check: "study_days BETWEEN 1 AND 7"
           )

    create constraint(:gallery_plans, :gallery_plans_weekly_minutes_range,
             check: "weekly_minutes BETWEEN 5 AND 25200"
           )

    create index(:gallery_plans, ["published_at DESC", :title_key, :id],
             name: :gallery_plans_listed_order_index,
             where: "listed"
           )

    execute(
      "CREATE INDEX gallery_plans_search_index ON gallery_plans USING GIN (search_document)",
      "DROP INDEX gallery_plans_search_index"
    )

    execute(
      "CREATE INDEX gallery_plans_topics_index ON gallery_plans USING GIN (topics)",
      "DROP INDEX gallery_plans_topics_index"
    )

    create table(:gallery_plan_texts, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :gallery_plan_id, references(:gallery_plans, type: :binary_id, on_delete: :delete_all),
        null: false

      add :language, :string, size: 5, null: false
      add :title, :text, null: false
      add :description, :text, null: false, default: ""

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:gallery_plan_texts, [:gallery_plan_id, :language])

    create constraint(:gallery_plan_texts, :gallery_plan_texts_language_valid,
             check: "language IN ('pt','en')"
           )

    create constraint(:gallery_plan_texts, :gallery_plan_texts_title_length,
             check: "char_length(title) BETWEEN 1 AND 100"
           )

    create constraint(:gallery_plan_texts, :gallery_plan_texts_description_length,
             check: "char_length(description) <= 10000"
           )

    create table(:gallery_plan_blocks, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :gallery_plan_id, references(:gallery_plans, type: :binary_id, on_delete: :delete_all),
        null: false

      add :exercise_id, references(:exercises, type: :binary_id, on_delete: :restrict),
        null: false

      add :day, :smallint, null: false
      add :position, :smallint, null: false
      add :duration_minutes, :smallint, null: false
      add :start_bpm, :smallint, null: false
      add :target_bpm, :smallint, null: false
      add :tools, {:array, :text}, null: false, default: []

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:gallery_plan_blocks, [:gallery_plan_id, :day, :position])
    create index(:gallery_plan_blocks, [:exercise_id])

    create constraint(:gallery_plan_blocks, :gallery_plan_blocks_day_range,
             check: "day BETWEEN 1 AND 7"
           )

    create constraint(:gallery_plan_blocks, :gallery_plan_blocks_position_range,
             check: "position BETWEEN 1 AND 30"
           )

    create constraint(:gallery_plan_blocks, :gallery_plan_blocks_duration_valid,
             check: "duration_minutes BETWEEN 5 AND 120 AND duration_minutes % 5 = 0"
           )

    create constraint(:gallery_plan_blocks, :gallery_plan_blocks_start_bpm_range,
             check: "start_bpm BETWEEN 40 AND 240"
           )

    create constraint(:gallery_plan_blocks, :gallery_plan_blocks_target_bpm_range,
             check: "target_bpm BETWEEN 40 AND 240"
           )

    create constraint(:gallery_plan_blocks, :gallery_plan_blocks_tools_valid,
             check: "tools <@ ARRAY['metronome']::text[]"
           )

    create table(:gallery_plan_changes, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :team_identity_id, references(:team_identities, type: :binary_id, on_delete: :restrict),
        null: false

      add :identity_label, :text, null: false
      add :action, :string, size: 10, null: false
      add :plan_key, :text, null: false
      add :inserted_at, :utc_datetime_usec, null: false
    end

    create index(:gallery_plan_changes, [:plan_key, "inserted_at DESC"])

    create constraint(:gallery_plan_changes, :gallery_plan_changes_action_valid,
             check: "action IN ('load','update')"
           )

    execute(
      """
      CREATE FUNCTION gallery_plan_changes_refuse_change() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'gallery_plan_changes is append-only';
      END;
      $$ LANGUAGE plpgsql
      """,
      "DROP FUNCTION gallery_plan_changes_refuse_change()"
    )

    execute(
      """
      CREATE TRIGGER gallery_plan_changes_append_only
      BEFORE UPDATE OR DELETE ON gallery_plan_changes
      FOR EACH ROW EXECUTE FUNCTION gallery_plan_changes_refuse_change()
      """,
      "DROP TRIGGER gallery_plan_changes_append_only ON gallery_plan_changes"
    )
  end

  def down do
    execute "DROP TRIGGER gallery_plan_changes_append_only ON gallery_plan_changes"
    execute "DROP FUNCTION gallery_plan_changes_refuse_change()"
    drop table(:gallery_plan_changes)
    drop table(:gallery_plan_blocks)
    drop table(:gallery_plan_texts)
    drop table(:gallery_plans)
  end
end
