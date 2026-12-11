defmodule Fretmonk.Repo.Migrations.CreateAudioItems do
  use Ecto.Migration

  def change do
    create table(:audio_items, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :exercise_id, references(:exercises, type: :binary_id, on_delete: :delete_all),
        null: false

      add :position, :integer, null: false
      add :url, :text, null: false
      add :start_seconds, :integer
      add :end_seconds, :integer
      add :name, :text
      add :kind, :text, null: false, default: "backing"

      timestamps(type: :utc_datetime_usec)
    end

    # Deferrable so a whole list can be replaced inside one save transaction.
    execute(
      """
      ALTER TABLE audio_items
        ADD CONSTRAINT audio_items_exercise_position_index
        UNIQUE (exercise_id, position) DEFERRABLE INITIALLY DEFERRED
      """,
      "ALTER TABLE audio_items DROP CONSTRAINT audio_items_exercise_position_index"
    )

    create constraint(:audio_items, :audio_items_position_range,
             check: "position BETWEEN 0 AND 19"
           )

    create constraint(:audio_items, :audio_items_url_format,
             check:
               "char_length(url) BETWEEN 9 AND 2048 AND url ~* '^https://[^/?#@[:space:]]+' AND url !~ '[[:space:]]'"
           )

    create constraint(:audio_items, :audio_items_start_range,
             check: "start_seconds IS NULL OR start_seconds BETWEEN 0 AND 43200"
           )

    create constraint(:audio_items, :audio_items_end_range,
             check:
               "end_seconds IS NULL OR (end_seconds > COALESCE(start_seconds, 0) AND end_seconds <= 43200)"
           )

    create constraint(:audio_items, :audio_items_name_length,
             check: "name IS NULL OR (char_length(name) BETWEEN 1 AND 100 AND name = btrim(name))"
           )

    create constraint(:audio_items, :audio_items_kind_valid,
             check: "kind IN ('backing', 'reference')"
           )
  end
end
