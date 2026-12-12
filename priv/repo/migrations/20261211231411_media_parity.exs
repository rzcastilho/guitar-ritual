defmodule Fretmonk.Repo.Migrations.MediaParity do
  @moduledoc """
  Videos and audios follow the same rules (issue #70): a video clip's start, end and name
  become optional like an audio item's, and an audio item gains the loop flag of a clip.

  Down cannot invent a lost end: it refuses while any clip has no end, and gives a missing
  start the old default of 0 and a missing name the old default of "Clip".
  """
  use Ecto.Migration

  def up do
    alter table(:video_clips) do
      modify :start_seconds, :integer, null: true, default: nil
      modify :end_seconds, :integer, null: true
      modify :name, :text, null: true
    end

    drop constraint(:video_clips, :video_clips_start_range)
    drop constraint(:video_clips, :video_clips_end_range)
    drop constraint(:video_clips, :video_clips_name_length)

    create constraint(:video_clips, :video_clips_start_range,
             check: "start_seconds IS NULL OR start_seconds BETWEEN 0 AND 43200"
           )

    create constraint(:video_clips, :video_clips_end_range,
             check:
               "end_seconds IS NULL OR (end_seconds > COALESCE(start_seconds, 0) AND end_seconds <= 43200)"
           )

    create constraint(:video_clips, :video_clips_name_length,
             check: "name IS NULL OR (char_length(name) BETWEEN 1 AND 100 AND name = btrim(name))"
           )

    alter table(:audio_items) do
      add :loop, :boolean, null: false, default: false
    end
  end

  def down do
    alter table(:audio_items) do
      remove :loop
    end

    execute("""
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM video_clips WHERE end_seconds IS NULL) THEN
        RAISE EXCEPTION 'video_clips has clips without an end; they cannot be rolled back';
      END IF;
    END $$;
    """)

    execute("UPDATE video_clips SET start_seconds = 0 WHERE start_seconds IS NULL")
    execute("UPDATE video_clips SET name = 'Clip' WHERE name IS NULL")

    drop constraint(:video_clips, :video_clips_start_range)
    drop constraint(:video_clips, :video_clips_end_range)
    drop constraint(:video_clips, :video_clips_name_length)

    create constraint(:video_clips, :video_clips_start_range,
             check: "start_seconds BETWEEN 0 AND 43200"
           )

    create constraint(:video_clips, :video_clips_end_range,
             check: "end_seconds > start_seconds AND end_seconds <= 43200"
           )

    create constraint(:video_clips, :video_clips_name_length,
             check: "char_length(name) BETWEEN 1 AND 100 AND name = btrim(name)"
           )

    alter table(:video_clips) do
      modify :start_seconds, :integer, null: false, default: 0
      modify :end_seconds, :integer, null: false
      modify :name, :text, null: false
    end
  end
end
