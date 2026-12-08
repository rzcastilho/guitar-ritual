defmodule GuitarRitual.Repo.Migrations.CreateVideoClips do
  use Ecto.Migration

  def change do
    create table(:video_clips, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :exercise_id, references(:exercises, type: :binary_id, on_delete: :delete_all),
        null: false

      add :position, :integer, null: false
      add :video_id, :text, null: false
      add :start_seconds, :integer, null: false, default: 0
      add :end_seconds, :integer, null: false
      add :name, :text, null: false
      add :loop, :boolean, null: false, default: false

      timestamps(type: :utc_datetime_usec)
    end

    # A deferrable unique constraint (backed by an index of the same name) so rows can be
    # replaced inside one save transaction without a transient position clash.
    execute(
      """
      ALTER TABLE video_clips
        ADD CONSTRAINT video_clips_exercise_position_index
        UNIQUE (exercise_id, position) DEFERRABLE INITIALLY DEFERRED
      """,
      "ALTER TABLE video_clips DROP CONSTRAINT video_clips_exercise_position_index"
    )

    create constraint(:video_clips, :video_clips_position_range,
             check: "position BETWEEN 0 AND 19"
           )

    create constraint(:video_clips, :video_clips_video_id_format,
             check: "video_id ~ '^[A-Za-z0-9_-]{11}$'"
           )

    create constraint(:video_clips, :video_clips_start_range,
             check: "start_seconds BETWEEN 0 AND 43200"
           )

    create constraint(:video_clips, :video_clips_end_range,
             check: "end_seconds > start_seconds AND end_seconds <= 43200"
           )

    create constraint(:video_clips, :video_clips_name_length,
             check: "char_length(name) BETWEEN 1 AND 100 AND name = btrim(name)"
           )
  end
end
