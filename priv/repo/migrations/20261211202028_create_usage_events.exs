defmodule Fretmonk.Repo.Migrations.CreateUsageEvents do
  use Ecto.Migration

  def up do
    # No FK to users and no timestamps: an event holds only identifier, type and date, and
    # keeps existing (under a random id) after the account is removed.
    create table(:usage_events, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :account_id, :binary_id, null: false
      add :type, :text, null: false
      add :date, :date, null: false
    end

    create constraint(:usage_events, :usage_events_type_valid,
             check: "type IN ('account_created','session_completed','tempo_logged','plan_copied')"
           )

    create unique_index(:usage_events, [:account_id],
             where: "type = 'account_created'",
             name: :usage_events_account_created_index
           )

    create index(:usage_events, [:type, :date], name: :usage_events_type_date_index)
    create index(:usage_events, [:account_id], name: :usage_events_account_id_index)

    execute """
    CREATE FUNCTION usage_events_anonymize() RETURNS trigger AS $$
    DECLARE
      new_id uuid := gen_random_uuid();
    BEGIN
      UPDATE usage_events SET account_id = new_id WHERE account_id = OLD.id;
      RETURN OLD;
    END;
    $$ LANGUAGE plpgsql
    """

    execute """
    CREATE TRIGGER usage_events_anonymize
    BEFORE DELETE ON users
    FOR EACH ROW EXECUTE FUNCTION usage_events_anonymize()
    """

    # Backfill (R-08). Timestamps are stored as UTC without zone, so `::date` is the UTC date.
    execute """
    INSERT INTO usage_events (id, account_id, type, date)
    SELECT gen_random_uuid(), id, 'account_created', inserted_at::date FROM users
    """

    execute """
    INSERT INTO usage_events (id, account_id, type, date)
    SELECT gen_random_uuid(), user_id, 'session_completed', date FROM practice_sessions
    """

    execute """
    INSERT INTO usage_events (id, account_id, type, date)
    SELECT gen_random_uuid(), user_id, 'tempo_logged', logged_at::date
    FROM practice_tempo_entries
    WHERE deleted_at IS NULL OR deleted_at <> inserted_at
    """

    execute """
    INSERT INTO usage_events (id, account_id, type, date)
    SELECT gen_random_uuid(), user_id, 'plan_copied', inserted_at::date
    FROM plans
    WHERE origin = 'gallery'
    """
  end

  def down do
    execute "DROP TRIGGER usage_events_anonymize ON users"
    execute "DROP FUNCTION usage_events_anonymize()"
    drop table(:usage_events)
  end
end
