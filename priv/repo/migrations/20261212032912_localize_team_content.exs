defmodule Fretmonk.Repo.Migrations.LocalizeTeamContent do
  use Ecto.Migration

  alias Fretmonk.Exercises.NameKey

  def up do
    alter table(:exercise_template_texts) do
      add :name_key, :string, size: 100
    end

    alter table(:gallery_plan_texts) do
      add :search_text, :text
    end

    flush()

    # The team dataset is small; the keys are computed with the same function the push uses.
    backfill(
      "exercise_template_texts",
      "name_key",
      "SELECT id, name FROM exercise_template_texts"
    )

    backfill(
      "gallery_plan_texts",
      "search_text",
      "SELECT id, title || ' ' || description FROM gallery_plan_texts"
    )

    alter table(:exercise_template_texts) do
      modify :name_key, :string, size: 100, null: false
    end

    alter table(:gallery_plan_texts) do
      modify :search_text, :text, null: false
    end

    execute(
      """
      ALTER TABLE gallery_plan_texts
      ADD COLUMN search_document tsvector
      GENERATED ALWAYS AS (to_tsvector('simple', search_text)) STORED
      """,
      "ALTER TABLE gallery_plan_texts DROP COLUMN search_document"
    )

    create index(:gallery_plan_texts, [:search_document],
             using: :gin,
             name: :gallery_plan_texts_search_index
           )
  end

  def down do
    drop index(:gallery_plan_texts, [:search_document], name: :gallery_plan_texts_search_index)

    execute("ALTER TABLE gallery_plan_texts DROP COLUMN search_document")

    alter table(:gallery_plan_texts) do
      remove :search_text
    end

    alter table(:exercise_template_texts) do
      remove :name_key
    end
  end

  defp backfill(table, column, select) do
    %{rows: rows} = repo().query!(select)

    for [id, text] <- rows do
      repo().query!("UPDATE #{table} SET #{column} = $1 WHERE id = $2", [
        NameKey.normalize(text),
        id
      ])
    end
  end
end
