defmodule GuitarRitual.Repo.Migrations.CreateExercises do
  use Ecto.Migration

  def change do
    create table(:exercises, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :text, null: false
      add :name_key, :text, null: false
      add :category, :string, size: 20, null: false
      add :default_duration_minutes, :smallint, null: false
      add :default_start_bpm, :smallint, null: false
      add :default_target_bpm, :smallint, null: false
      add :instructions, :text, null: false, default: ""
      add :lock_version, :integer, null: false, default: 1

      timestamps(type: :utc_datetime_usec)
    end

    create index(:exercises, [:user_id, :name_key, :inserted_at],
             name: :exercises_user_id_name_key_inserted_at_index
           )

    create constraint(:exercises, :exercises_name_length,
             check: "char_length(name) BETWEEN 1 AND 100"
           )

    create constraint(:exercises, :exercises_category_valid,
             check:
               "category IN ('warm_up','technique','theory','repertoire','improvisation','ear_training')"
           )

    create constraint(:exercises, :exercises_duration_valid,
             check:
               "default_duration_minutes BETWEEN 5 AND 120 AND default_duration_minutes % 5 = 0"
           )

    create constraint(:exercises, :exercises_start_bpm_valid,
             check: "default_start_bpm BETWEEN 40 AND 240"
           )

    create constraint(:exercises, :exercises_target_bpm_valid,
             check: "default_target_bpm BETWEEN 40 AND 240"
           )

    create constraint(:exercises, :exercises_instructions_length,
             check: "char_length(instructions) <= 10000"
           )
  end
end
