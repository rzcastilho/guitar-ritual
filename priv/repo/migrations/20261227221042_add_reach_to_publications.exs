defmodule Fretmonk.Repo.Migrations.AddReachToPublications do
  use Ecto.Migration

  def up do
    execute("""
    ALTER TABLE publications
    ADD COLUMN reach text NOT NULL DEFAULT 'signed_in',
    ADD COLUMN made_public_at timestamptz(6)
    """)

    create constraint(:publications, :publications_reach_valid,
             check: "reach IN ('signed_in','public')"
           )

    create constraint(:publications, :publications_reach_agreement_coherent,
             check: "(reach = 'public') = (made_public_at IS NOT NULL)"
           )
  end

  def down do
    drop constraint(:publications, :publications_reach_agreement_coherent)
    drop constraint(:publications, :publications_reach_valid)

    execute("ALTER TABLE publications DROP COLUMN made_public_at, DROP COLUMN reach")
  end
end
