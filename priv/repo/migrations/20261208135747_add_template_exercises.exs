defmodule GuitarRitual.Repo.Migrations.AddTemplateExercises do
  use Ecto.Migration

  def up do
    alter table(:exercises) do
      modify :user_id, :binary_id, null: true, from: {:binary_id, null: false}
      add :team_key, :text
      add :listed, :boolean, null: false, default: false
    end

    create constraint(:exercises, :exercises_owner_xor_team_key,
             check: "(user_id IS NULL) = (team_key IS NOT NULL)"
           )

    create constraint(:exercises, :exercises_team_key_format,
             check: "team_key IS NULL OR team_key ~ '^[a-z0-9][a-z0-9-]{0,63}$'"
           )

    create unique_index(:exercises, [:team_key],
             name: :exercises_team_key_index,
             where: "team_key IS NOT NULL"
           )

    create index(:exercises, [:name_key, :inserted_at],
             name: :exercises_templates_listed_name_key_index,
             where: "user_id IS NULL AND listed"
           )

    create table(:exercise_template_texts, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :exercise_id, references(:exercises, type: :binary_id, on_delete: :delete_all),
        null: false

      add :language, :string, size: 5, null: false
      add :name, :text, null: false
      add :instructions, :text, null: false, default: ""

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:exercise_template_texts, [:exercise_id, :language])

    create constraint(:exercise_template_texts, :exercise_template_texts_language_valid,
             check: "language IN ('pt','en')"
           )

    create constraint(:exercise_template_texts, :exercise_template_texts_name_length,
             check: "char_length(name) BETWEEN 1 AND 100"
           )

    create constraint(:exercise_template_texts, :exercise_template_texts_instructions_length,
             check: "char_length(instructions) <= 10000"
           )

    create table(:team_identities, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :label, :text, null: false
      add :token_hash, :binary, null: false
      add :expires_at, :utc_datetime_usec, null: false
      add :revoked_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:team_identities, [:token_hash])

    create constraint(:team_identities, :team_identities_label_length,
             check: "char_length(label) BETWEEN 1 AND 100"
           )

    create table(:template_changes, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :team_identity_id, references(:team_identities, type: :binary_id, on_delete: :restrict),
        null: false

      add :identity_label, :text, null: false
      add :action, :string, size: 10, null: false
      add :template_key, :text, null: false
      add :inserted_at, :utc_datetime_usec, null: false
    end

    create index(:template_changes, [:template_key, "inserted_at DESC"])

    create constraint(:template_changes, :template_changes_action_valid,
             check: "action IN ('load','update')"
           )

    execute(
      """
      CREATE FUNCTION template_changes_refuse_change() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'template_changes is append-only';
      END;
      $$ LANGUAGE plpgsql
      """,
      "DROP FUNCTION template_changes_refuse_change()"
    )

    execute(
      """
      CREATE TRIGGER template_changes_append_only
      BEFORE UPDATE OR DELETE ON template_changes
      FOR EACH ROW EXECUTE FUNCTION template_changes_refuse_change()
      """,
      "DROP TRIGGER template_changes_append_only ON template_changes"
    )
  end

  def down do
    execute "DROP TRIGGER template_changes_append_only ON template_changes"
    execute "DROP FUNCTION template_changes_refuse_change()"
    drop table(:template_changes)
    drop table(:team_identities)
    drop table(:exercise_template_texts)

    drop index(:exercises, [:name_key, :inserted_at],
           name: :exercises_templates_listed_name_key_index
         )

    drop index(:exercises, [:team_key], name: :exercises_team_key_index)
    drop constraint(:exercises, :exercises_team_key_format)
    drop constraint(:exercises, :exercises_owner_xor_team_key)

    alter table(:exercises) do
      remove :listed
      remove :team_key
      modify :user_id, :binary_id, null: false, from: {:binary_id, null: true}
    end
  end
end
