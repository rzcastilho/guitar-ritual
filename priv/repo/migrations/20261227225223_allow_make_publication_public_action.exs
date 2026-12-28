defmodule Fretmonk.Repo.Migrations.AllowMakePublicationPublicAction do
  use Ecto.Migration

  @actions_before "'create','duplicate','rename','delete','activate','copy','publish','update_publication','withdraw_publication','deactivate','move'"

  def up do
    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check: "action IS NULL OR action IN (#{@actions_before},'make_publication_public')"
           )
  end

  def down do
    execute """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM plan_changes WHERE action = 'make_publication_public') THEN
        RAISE EXCEPTION 'cannot roll back: a make_publication_public change is recorded';
      END IF;
    END $$
    """

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check: "action IS NULL OR action IN (#{@actions_before})"
           )
  end
end
