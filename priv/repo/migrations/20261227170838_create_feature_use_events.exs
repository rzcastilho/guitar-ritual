defmodule Fretmonk.Repo.Migrations.CreateFeatureUseEvents do
  use Ecto.Migration

  def up do
    # No FK to users, no timestamps, no other column: a row holds only account, feature and
    # date, and keeps existing (under a random id) after the account is removed.
    create table(:feature_use_events, primary_key: false) do
      add :account_id, :binary_id, null: false, primary_key: true
      add :feature, :text, null: false, primary_key: true
      add :date, :date, null: false, primary_key: true
    end

    create index(:feature_use_events, [:date], name: :feature_use_events_date_index)

    # Both tables get the same new id, so one person stays one (anonymous) person.
    execute """
    CREATE OR REPLACE FUNCTION usage_events_anonymize() RETURNS trigger AS $$
    DECLARE
      new_id uuid := gen_random_uuid();
    BEGIN
      UPDATE usage_events SET account_id = new_id WHERE account_id = OLD.id;
      UPDATE feature_use_events SET account_id = new_id WHERE account_id = OLD.id;
      RETURN OLD;
    END;
    $$ LANGUAGE plpgsql
    """
  end

  def down do
    execute """
    CREATE OR REPLACE FUNCTION usage_events_anonymize() RETURNS trigger AS $$
    DECLARE
      new_id uuid := gen_random_uuid();
    BEGIN
      UPDATE usage_events SET account_id = new_id WHERE account_id = OLD.id;
      RETURN OLD;
    END;
    $$ LANGUAGE plpgsql
    """

    drop table(:feature_use_events)
  end
end
