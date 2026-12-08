defmodule GuitarRitual.Repo.Migrations.CreatePracticeTempoEntries do
  use Ecto.Migration

  def change do
    create table(:practice_tempo_entries, primary_key: false) do
      # The client-generated entry id: the idempotency key.
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false

      add :exercise_id, references(:exercises, type: :binary_id, on_delete: :nilify_all)
      add :exercise_name, :text, null: false
      add :bpm, :smallint, null: false
      add :logged_at, :utc_datetime_usec, null: false
      add :deleted_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create constraint(:practice_tempo_entries, :practice_tempo_entries_bpm_range,
             check: "bpm BETWEEN 40 AND 240"
           )

    create constraint(:practice_tempo_entries, :practice_tempo_entries_logged_at_floor,
             check: "logged_at >= '2026-01-01T00:00:00Z'"
           )

    create constraint(:practice_tempo_entries, :practice_tempo_entries_name_length,
             check: "char_length(exercise_name) BETWEEN 1 AND 100"
           )

    create index(:practice_tempo_entries, [:user_id, :exercise_id, :logged_at],
             name: :practice_tempo_entries_user_exercise_logged_index
           )

    create index(:practice_tempo_entries, [:user_id, :logged_at],
             name: :practice_tempo_entries_user_logged_index
           )
  end
end
