defmodule Fretmonk.Repo.Migrations.AddTablatureToExercises do
  use Ecto.Migration

  def up do
    alter table(:exercises) do
      add :tuning, :text, null: false, default: "standard"
      add :tab_signature, :text, null: false, default: "4/4"
      add :tab_measures, :integer, null: false, default: 2
      add :tab_notes, :jsonb, null: false, default: fragment("'[]'::jsonb")
    end

    create constraint(:exercises, :exercises_tuning_valid,
             check: "tuning IN ('standard','drop_d','half_step_down')"
           )

    create constraint(:exercises, :exercises_tab_signature_valid,
             check: "tab_signature IN ('4/4','3/4','6/8')"
           )

    create constraint(:exercises, :exercises_tab_measures_range,
             check: "tab_measures BETWEEN 1 AND 16"
           )

    create constraint(:exercises, :exercises_tab_notes_shape,
             check: "jsonb_typeof(tab_notes) = 'array' AND jsonb_array_length(tab_notes) <= 1536"
           )
  end

  def down do
    drop constraint(:exercises, :exercises_tab_notes_shape)
    drop constraint(:exercises, :exercises_tab_measures_range)
    drop constraint(:exercises, :exercises_tab_signature_valid)
    drop constraint(:exercises, :exercises_tuning_valid)

    alter table(:exercises) do
      remove :tab_notes
      remove :tab_measures
      remove :tab_signature
      remove :tuning
    end
  end
end
