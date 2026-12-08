defmodule GuitarRitual.Repo.Migrations.CreatePlans do
  use Ecto.Migration

  def change do
    create table(:plans, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :text, null: false
      add :origin, :string, size: 20, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:plans, [:user_id], name: :plans_user_id_index)

    create constraint(:plans, :plans_name_length, check: "char_length(name) BETWEEN 1 AND 100")
    create constraint(:plans, :plans_origin_valid, check: "origin IN ('own')")

    create table(:plan_blocks, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :plan_id, references(:plans, type: :binary_id, on_delete: :delete_all), null: false

      add :exercise_id, references(:exercises, type: :binary_id, on_delete: :delete_all),
        null: false

      add :day, :smallint, null: false
      add :position, :smallint, null: false
      add :duration_minutes, :smallint, null: false
      add :start_bpm, :smallint, null: false
      add :target_bpm, :smallint, null: false
      add :tools, {:array, :text}, null: false, default: []
      add :notes, :text, null: false, default: ""

      timestamps(type: :utc_datetime_usec)
    end

    # Deferrable so a day can be renumbered inside one transaction (same pattern as video_clips).
    execute(
      """
      ALTER TABLE plan_blocks
        ADD CONSTRAINT plan_blocks_plan_day_position_index
        UNIQUE (plan_id, day, position) DEFERRABLE INITIALLY DEFERRED
      """,
      "ALTER TABLE plan_blocks DROP CONSTRAINT plan_blocks_plan_day_position_index"
    )

    create index(:plan_blocks, [:exercise_id], name: :plan_blocks_exercise_id_index)

    create constraint(:plan_blocks, :plan_blocks_day_range, check: "day BETWEEN 1 AND 7")

    create constraint(:plan_blocks, :plan_blocks_position_range,
             check: "position BETWEEN 0 AND 29"
           )

    create constraint(:plan_blocks, :plan_blocks_duration_valid,
             check: "duration_minutes BETWEEN 5 AND 120 AND duration_minutes % 5 = 0"
           )

    create constraint(:plan_blocks, :plan_blocks_start_bpm_valid,
             check: "start_bpm BETWEEN 40 AND 240"
           )

    create constraint(:plan_blocks, :plan_blocks_target_bpm_valid,
             check: "target_bpm BETWEEN 40 AND 240"
           )

    create constraint(:plan_blocks, :plan_blocks_tools_valid,
             check: "tools <@ ARRAY['metronome','tuner','fretboard_scales','recorder']::text[]"
           )

    create constraint(:plan_blocks, :plan_blocks_notes_length,
             check: "char_length(notes) <= 2000"
           )

    create table(:plan_changes, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :inserted_at, :utc_datetime_usec, null: false
    end

    create index(:plan_changes, [:inserted_at], name: :plan_changes_inserted_at_index)
  end
end
