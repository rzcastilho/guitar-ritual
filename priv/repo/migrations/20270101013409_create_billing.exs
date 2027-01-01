defmodule Fretmonk.Repo.Migrations.CreateBilling do
  use Ecto.Migration

  # Spec 070, data-model.md §§ 1–7. Enums are stored as short strings with check constraints, like
  # `users.tier`; amounts are integer minor units.
  def change do
    # 1. sales_state: the singleton, inserted closed.
    create table(:sales_state, primary_key: false) do
      add :id, :integer, primary_key: true
      add :open, :boolean, null: false, default: false
      add :changed_at, :utc_datetime
      add :changed_by, :text
    end

    create constraint(:sales_state, :sales_state_singleton, check: "id = 1")

    execute(
      "INSERT INTO sales_state (id, open) VALUES (1, false)",
      "DELETE FROM sales_state WHERE id = 1"
    )

    # 2. purchases
    create table(:purchases, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :plan, :string, size: 8, null: false
      add :method, :string, size: 8, null: false
      add :currency, :string, size: 3, null: false
      add :amount, :integer, null: false
      add :state, :string, size: 16, null: false
      add :age_confirmed_at, :utc_datetime, null: false
      add :starts_at, :utc_datetime
      add :provider, :text, null: false
      add :provider_session_ref, :text
      add :provider_payment_ref, :text
      add :provider_subscription_ref, :text
      add :pix_code, :text
      add :pix_qr_url, :text
      add :expires_at, :utc_datetime
      add :pix_reminder_opt_in, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create constraint(:purchases, :purchases_plan_check, check: "plan IN ('monthly','yearly')")
    create constraint(:purchases, :purchases_method_check, check: "method IN ('card','pix')")
    create constraint(:purchases, :purchases_currency_check, check: "currency IN ('usd','brl')")

    create constraint(:purchases, :purchases_pix_brl_check,
             check: "method <> 'pix' OR currency = 'brl'"
           )

    create constraint(:purchases, :purchases_amount_check, check: "amount > 0")

    create constraint(:purchases, :purchases_state_check,
             check:
               "state IN ('started','awaiting_payment','paid','refused','cancelled','expired','voided')"
           )

    create index(:purchases, [:user_id, :state])

    create unique_index(:purchases, [:provider, :provider_payment_ref],
             where: "provider_payment_ref IS NOT NULL",
             name: :purchases_provider_payment_ref_index
           )

    # 3. subscriptions
    create table(:subscriptions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :purchase_id, references(:purchases, type: :binary_id, on_delete: :nilify_all)
      add :plan, :string, size: 8, null: false
      add :currency, :string, size: 3, null: false
      add :amount, :integer, null: false
      add :provider_subscription_ref, :text, null: false
      add :state, :string, size: 16, null: false
      add :current_period_end, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create constraint(:subscriptions, :subscriptions_plan_check,
             check: "plan IN ('monthly','yearly')"
           )

    create constraint(:subscriptions, :subscriptions_currency_check,
             check: "currency IN ('usd','brl')"
           )

    create constraint(:subscriptions, :subscriptions_state_check,
             check: "state IN ('incomplete','active','past_due','ended')"
           )

    create unique_index(:subscriptions, [:provider_subscription_ref])

    create unique_index(:subscriptions, [:user_id],
             where: "state IN ('active','past_due')",
             name: :subscriptions_one_live_per_user_index
           )

    # 4. payments
    create table(:payments, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :purchase_id, references(:purchases, type: :binary_id, on_delete: :nilify_all)
      add :subscription_id, references(:subscriptions, type: :binary_id, on_delete: :nilify_all)
      add :provider, :text, null: false
      add :provider_ref, :text, null: false
      add :method, :string, size: 8, null: false
      add :amount, :integer, null: false
      add :currency, :string, size: 3, null: false
      add :paid_at, :utc_datetime, null: false
      add :covers_from, :utc_datetime, null: false
      add :covers_until, :utc_datetime, null: false
      add :confirmation_email_sent_at, :utc_datetime

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create constraint(:payments, :payments_method_check, check: "method IN ('card','pix')")
    create constraint(:payments, :payments_currency_check, check: "currency IN ('usd','brl')")
    create unique_index(:payments, [:provider, :provider_ref], name: :payments_provider_ref_index)
    create index(:payments, [:user_id])
    create index(:payments, [:purchase_id])

    # 5. pro_entitlements
    create table(:pro_entitlements, primary_key: false) do
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all),
        primary_key: true

      add :paid_until, :utc_datetime, null: false
      add :source, :string, size: 8, null: false
      add :pix_reminder_for, :utc_datetime
      add :pix_reminders_on_at, :utc_datetime
      add :pix_reminders_off_at, :utc_datetime
      add :reminder_off_token_hash, :binary

      timestamps(type: :utc_datetime)
    end

    create constraint(:pro_entitlements, :pro_entitlements_source_check,
             check: "source IN ('card','pix')"
           )

    create unique_index(:pro_entitlements, [:reminder_off_token_hash],
             where: "reminder_off_token_hash IS NOT NULL",
             name: :pro_entitlements_reminder_off_token_hash_index
           )

    create index(:pro_entitlements, [:paid_until])

    # 6. payment_events: the dedupe ledger.
    create table(:payment_events) do
      add :provider, :text, null: false
      add :event_id, :text, null: false
      add :type, :text, null: false
      add :received_at, :utc_datetime, null: false
      add :processed_at, :utc_datetime
    end

    create unique_index(:payment_events, [:provider, :event_id],
             name: :payment_events_provider_event_id_index
           )

    # 7. payment_issues
    create table(:payment_issues) do
      add :kind, :string, size: 16, null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :provider_ref, :text
      add :amount, :integer
      add :currency, :string, size: 3

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create constraint(:payment_issues, :payment_issues_kind_check,
             check:
               "kind IN ('forged','unknown_account','mismatch','duplicate_paid','refund','chargeback')"
           )

    create index(:payment_issues, [:inserted_at])
  end
end
