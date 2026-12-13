defmodule Fretmonk.Repo.Migrations.AddChordsToExercises do
  use Ecto.Migration

  def up do
    alter table(:exercises) do
      add :chords, :jsonb, null: false, default: fragment("'[]'::jsonb")
    end

    create constraint(:exercises, :exercises_chords_valid,
             check: "jsonb_typeof(chords) = 'array' AND jsonb_array_length(chords) <= 12"
           )
  end

  def down do
    drop constraint(:exercises, :exercises_chords_valid)

    alter table(:exercises) do
      remove :chords
    end
  end
end
