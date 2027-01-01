defmodule Fretmonk.Repo.Migrations.TrialsAndLaunch do
  use Ecto.Migration

  # Spec 072, data-model.md §§ 1–3. One altered table (`sales_state` of 070) and two new ones.
  # Enums stay short strings with check constraints, like 070 and 071; no column holds an email
  # address, a name or any identifier beyond the account's own id.
  def change do
    # 1. sales_state: set once by the first successful opening, never cleared
    alter table(:sales_state) do
      add :first_opened_at, :utc_datetime
    end

    # 2. trials: at most one per account, structurally (primary key on the account)
    create table(:trials, primary_key: false) do
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all),
        primary_key: true

      add :origin, :string, size: 10, null: false
      add :starts_at, :utc_datetime, null: false
      add :ends_at, :utc_datetime, null: false
      add :state, :string, size: 9, null: false
      add :remaining_seconds, :integer
      add :converted_at, :utc_datetime
      add :announced_at, :utc_datetime
      add :announcement_email_state, :string, size: 7
      add :notice_dismissed_at, :utc_datetime
      add :ending_email_at, :utc_datetime
      add :ending_email_state, :string, size: 7

      timestamps(type: :utc_datetime)
    end

    create constraint(:trials, :trials_origin_check,
             check: "origin IN ('at_opening','at_sign_up')"
           )

    create constraint(:trials, :trials_state_check,
             check: "state IN ('running','paused','ended','converted')"
           )

    create constraint(:trials, :trials_announcement_email_state_check,
             check:
               "announcement_email_state IS NULL OR announcement_email_state IN ('pending','sent','failed')"
           )

    create constraint(:trials, :trials_ending_email_state_check,
             check:
               "ending_email_state IS NULL OR ending_email_state IN ('pending','sent','failed')"
           )

    create constraint(:trials, :trials_window_check, check: "ends_at > starts_at")

    create constraint(:trials, :trials_remaining_seconds_check,
             check: "(remaining_seconds IS NOT NULL) = (state = 'paused')"
           )

    create constraint(:trials, :trials_converted_at_check,
             check: "(converted_at IS NOT NULL) = (state = 'converted')"
           )

    create index(:trials, [:state, :ends_at])

    # 3. sales_openings: one row per successful state change, read-only for the product
    create table(:sales_openings) do
      add :kind, :string, size: 6, null: false
      add :at, :utc_datetime, null: false
      add :run_by, :string, null: false
      add :terms_published_statement, :boolean, null: false
      add :test_purchase_statement, :boolean, null: false
      add :trials_granted, :integer
      add :trials_resumed, :integer
      add :trials_paused, :integer
      add :announcements_enqueued, :integer
    end

    create constraint(:sales_openings, :sales_openings_kind_check,
             check: "kind IN ('open','reopen','close')"
           )
  end
end
