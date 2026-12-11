defmodule Fretmonk.Repo.Migrations.AddTemplateIdToExercises do
  use Ecto.Migration

  # Records the team template an own exercise was copied from (customized in the editor or copied
  # with a ready-made plan), so the exercise list can say "customized from a template" and mark
  # the template "you have your own version" (#64). Only owned rows may point at a template.
  def change do
    alter table(:exercises) do
      add :template_id, references(:exercises, type: :binary_id, on_delete: :nilify_all)
    end

    create constraint(:exercises, :exercises_template_id_owned,
             check: "template_id IS NULL OR user_id IS NOT NULL"
           )

    create index(:exercises, [:template_id, :user_id],
             where: "template_id IS NOT NULL",
             name: :exercises_template_id_user_id_index
           )
  end
end
