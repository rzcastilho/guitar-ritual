defmodule Fretmonk.Repo.Migrations.AddChordLabelModeToExercises do
  use Ecto.Migration

  def up do
    alter table(:exercises) do
      add :chord_label_mode, :text, null: false, default: "notes"
    end

    create constraint(:exercises, :exercises_chord_label_mode_valid,
             check: "chord_label_mode IN ('notes', 'intervals')"
           )
  end

  def down do
    drop constraint(:exercises, :exercises_chord_label_mode_valid)

    alter table(:exercises) do
      remove :chord_label_mode
    end
  end
end
