defmodule Fretmonk.Repo.Migrations.ReplaceTabColumnsWithTablatures do
  use Ecto.Migration

  @default ~s([{"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[]}])

  def up do
    execute "ALTER TABLE exercises ADD COLUMN tablatures jsonb"

    execute """
    UPDATE exercises SET tablatures = jsonb_build_array(
      jsonb_build_object(
        'label', NULL,
        'signature', tab_signature,
        'measures', tab_measures,
        'tempo_hint', NULL,
        'notes', tab_notes
      )
    )
    """

    execute "ALTER TABLE exercises ALTER COLUMN tablatures SET NOT NULL"
    execute "ALTER TABLE exercises ALTER COLUMN tablatures SET DEFAULT '#{@default}'::jsonb"

    create constraint(:exercises, :exercises_tablatures_shape,
             check: """
             jsonb_typeof(tablatures) = 'array'
             AND jsonb_array_length(tablatures) BETWEEN 1 AND 8
             AND NOT jsonb_path_exists(tablatures, '$[*] ? (@.notes.size() > 1536)')
             """
           )

    drop constraint(:exercises, :exercises_tab_notes_shape)
    drop constraint(:exercises, :exercises_tab_measures_range)
    drop constraint(:exercises, :exercises_tab_signature_valid)

    alter table(:exercises) do
      remove :tab_notes
      remove :tab_measures
      remove :tab_signature
    end
  end

  def down do
    alter table(:exercises) do
      add :tab_signature, :text, null: false, default: "4/4"
      add :tab_measures, :integer, null: false, default: 2
      add :tab_notes, :jsonb, null: false, default: fragment("'[]'::jsonb")
    end

    execute """
    UPDATE exercises SET
      tab_signature = tablatures->0->>'signature',
      tab_measures = (tablatures->0->>'measures')::integer,
      tab_notes = COALESCE(tablatures->0->'notes', '[]'::jsonb)
    """

    create constraint(:exercises, :exercises_tab_signature_valid,
             check: "tab_signature IN ('4/4','3/4','6/8')"
           )

    create constraint(:exercises, :exercises_tab_measures_range,
             check: "tab_measures BETWEEN 1 AND 16"
           )

    create constraint(:exercises, :exercises_tab_notes_shape,
             check: "jsonb_typeof(tab_notes) = 'array' AND jsonb_array_length(tab_notes) <= 1536"
           )

    drop constraint(:exercises, :exercises_tablatures_shape)

    alter table(:exercises) do
      remove :tablatures
    end
  end
end
