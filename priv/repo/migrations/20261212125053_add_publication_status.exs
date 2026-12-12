defmodule Fretmonk.Repo.Migrations.AddPublicationStatus do
  use Ecto.Migration

  def up do
    execute("""
    ALTER TABLE publications
    ADD COLUMN status text NOT NULL DEFAULT 'published',
    ADD COLUMN withdrawn_at timestamptz(6)
    """)

    execute("""
    UPDATE publications
    SET status = 'withdrawn_by_author', withdrawn_at = now()
    WHERE source_plan_id IS NULL
    """)

    create constraint(:publications, :publications_status_valid,
             check: "status IN ('published','withdrawn_by_author','withdrawn_by_team')"
           )

    create constraint(:publications, :publications_withdrawn_at_coherent,
             check: "(status = 'published') = (withdrawn_at IS NULL)"
           )

    create constraint(:publications, :publications_published_has_source,
             check: "status <> 'published' OR source_plan_id IS NOT NULL"
           )

    drop index(:publications, [], name: :publications_list_order_index)

    create index(:publications, ["published_at DESC", :title_key, :id],
             name: :publications_list_order_index,
             where: "status = 'published'"
           )

    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate','copy','publish','update_publication','withdraw_publication')"
           )
  end

  def down do
    drop constraint(:plan_changes, :plan_changes_action_valid)

    create constraint(:plan_changes, :plan_changes_action_valid,
             check:
               "action IS NULL OR action IN ('create','duplicate','rename','delete','activate','copy','publish')"
           )

    execute("DELETE FROM publications WHERE status <> 'published'")

    drop index(:publications, [], name: :publications_list_order_index)

    create index(:publications, ["published_at DESC", :title_key, :id],
             name: :publications_list_order_index
           )

    drop constraint(:publications, :publications_published_has_source)
    drop constraint(:publications, :publications_withdrawn_at_coherent)
    drop constraint(:publications, :publications_status_valid)

    execute("ALTER TABLE publications DROP COLUMN withdrawn_at, DROP COLUMN status")
  end
end
