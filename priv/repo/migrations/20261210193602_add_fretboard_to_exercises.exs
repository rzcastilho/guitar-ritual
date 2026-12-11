defmodule Fretmonk.Repo.Migrations.AddFretboardToExercises do
  use Ecto.Migration

  def up do
    alter table(:exercises) do
      add :fretboard, :jsonb, null: true, default: nil
    end

    create constraint(:exercises, :exercises_fretboard_shape,
             check: "fretboard IS NULL OR jsonb_typeof(fretboard) = 'object'"
           )
  end

  def down do
    drop constraint(:exercises, :exercises_fretboard_shape)

    alter table(:exercises) do
      remove :fretboard
    end
  end
end
