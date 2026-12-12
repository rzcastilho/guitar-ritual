defmodule Fretmonk.Repo.Migrations.AddTeamModeration do
  use Ecto.Migration

  def up do
    execute("ALTER TABLE publications ADD COLUMN team_prior_status text")

    create constraint(:publications, :publications_team_prior_status_valid,
             check:
               "team_prior_status IS NULL OR team_prior_status IN ('published','withdrawn_by_author')"
           )

    execute("""
    UPDATE publications SET team_prior_status = 'published'
    WHERE status = 'withdrawn_by_team' AND team_prior_status IS NULL
    """)

    create constraint(:publications, :publications_team_prior_status_coherent,
             check: "(status = 'withdrawn_by_team') = (team_prior_status IS NOT NULL)"
           )

    execute("""
    CREATE TABLE moderation_records (
      id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      occurred_at timestamptz(6) NOT NULL,
      team_identity_id uuid REFERENCES team_identities(id) ON DELETE RESTRICT,
      identity_label text,
      action text NOT NULL,
      outcome text NOT NULL,
      refusal text,
      publication_id uuid,
      prior_state text,
      resulting_state text,
      reason text
    )
    """)

    create constraint(:moderation_records, :moderation_records_action_valid,
             check: "action IN ('withdraw','restore','read_reports','read_records')"
           )

    create constraint(:moderation_records, :moderation_records_outcome_valid,
             check: "outcome IN ('changed','no_change','refused')"
           )

    create constraint(:moderation_records, :moderation_records_refusal_coherent,
             check:
               "(outcome = 'refused') = (refusal IS NOT NULL) AND (refusal IS NULL OR refusal IN ('missing_credential','invalid_credential','revoked_credential','publication_not_found','invalid_input'))"
           )

    create constraint(:moderation_records, :moderation_records_identity_coherent,
             check: "(team_identity_id IS NULL) = (identity_label IS NULL)"
           )

    create constraint(:moderation_records, :moderation_records_identity_required,
             check: "outcome = 'refused' OR team_identity_id IS NOT NULL"
           )

    create constraint(:moderation_records, :moderation_records_credential_refusal_anonymous,
             check:
               "refusal IS NULL OR refusal NOT IN ('missing_credential','invalid_credential','revoked_credential') OR team_identity_id IS NULL"
           )

    create constraint(:moderation_records, :moderation_records_states_valid,
             check:
               "(prior_state IS NULL OR prior_state IN ('published','withdrawn_by_author','withdrawn_by_team')) AND (resulting_state IS NULL OR resulting_state IN ('published','withdrawn_by_author','withdrawn_by_team'))"
           )

    create constraint(:moderation_records, :moderation_records_reason_length,
             check: "reason IS NULL OR char_length(reason) BETWEEN 1 AND 500"
           )

    create constraint(:moderation_records, :moderation_records_read_records_unrecorded,
             check: "action <> 'read_records' OR outcome = 'refused'"
           )

    create index(:moderation_records, [:publication_id, "id DESC"],
             name: :moderation_records_publication_id_index
           )

    execute("""
    CREATE FUNCTION moderation_records_no_delete() RETURNS trigger AS $$
    BEGIN
      RAISE EXCEPTION 'moderation records are permanent';
    END;
    $$ LANGUAGE plpgsql
    """)

    execute("""
    CREATE TRIGGER moderation_records_no_delete
    BEFORE DELETE ON moderation_records
    FOR EACH ROW EXECUTE FUNCTION moderation_records_no_delete()
    """)

    execute("""
    CREATE FUNCTION moderation_records_no_update() RETURNS trigger AS $$
    DECLARE
      new_row moderation_records;
      old_row moderation_records;
    BEGIN
      new_row := NEW;
      old_row := OLD;
      new_row.reason := NULL;
      old_row.reason := NULL;

      IF NEW.reason IS NOT NULL OR new_row IS DISTINCT FROM old_row THEN
        RAISE EXCEPTION 'moderation records are permanent';
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql
    """)

    execute("""
    CREATE TRIGGER moderation_records_no_update
    BEFORE UPDATE ON moderation_records
    FOR EACH ROW EXECUTE FUNCTION moderation_records_no_update()
    """)
  end

  def down do
    execute("DROP TRIGGER moderation_records_no_update ON moderation_records")
    execute("DROP TRIGGER moderation_records_no_delete ON moderation_records")
    execute("DROP FUNCTION moderation_records_no_update()")
    execute("DROP FUNCTION moderation_records_no_delete()")
    drop table(:moderation_records)

    execute("""
    UPDATE publications
    SET status = 'withdrawn_by_author', team_prior_status = NULL
    WHERE status = 'withdrawn_by_team'
    """)

    drop constraint(:publications, :publications_team_prior_status_coherent)
    drop constraint(:publications, :publications_team_prior_status_valid)
    execute("ALTER TABLE publications DROP COLUMN team_prior_status")
  end
end
