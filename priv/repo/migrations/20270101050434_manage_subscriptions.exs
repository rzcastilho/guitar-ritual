defmodule Fretmonk.Repo.Migrations.ManageSubscriptions do
  use Ecto.Migration

  # Spec 071, data-model.md §§ 1–7. Changes the tables of 070 (`create_billing`) and adds three.
  # Enums stay short strings with check constraints, amounts integer minor units. No column holds
  # a card number, security code, bank data or a raw webhook payload.
  def up do
    # 1. subscriptions
    alter table(:subscriptions) do
      add :card_brand, :string, size: 16
      add :card_last4, :string, size: 4
      add :cancel_requested_at, :utc_datetime
      add :cancel_effective_at, :utc_datetime
      add :ended_at, :utc_datetime
      add :ended_reason, :string, size: 16
      add :provider_schedule_ref, :text
    end

    create constraint(:subscriptions, :subscriptions_card_last4_check,
             check: "card_last4 IS NULL OR card_last4 ~ '^[0-9]{4}$'"
           )

    create constraint(:subscriptions, :subscriptions_ended_reason_check,
             check:
               "ended_reason IS NULL OR ended_reason IN ('cancelled','renewal_failed','account_deleted','duplicate')"
           )

    # 5. payments
    alter table(:payments) do
      add :state, :string, size: 10, null: false, default: "paid"
      add :plan, :string, size: 8
      add :card_brand, :string, size: 16
      add :card_last4, :string, size: 4
    end

    create constraint(:payments, :payments_state_check,
             check: "state IN ('paid','refunded','disputed')"
           )

    create constraint(:payments, :payments_plan_check,
             check: "plan IS NULL OR plan IN ('monthly','yearly')"
           )

    create constraint(:payments, :payments_card_last4_check,
             check: "card_last4 IS NULL OR card_last4 ~ '^[0-9]{4}$'"
           )

    # Every existing payment gets the plan of its purchase, else of its subscription (FR-004)
    execute("""
    UPDATE payments p
    SET plan = COALESCE(
      (SELECT pu.plan FROM purchases pu WHERE pu.id = p.purchase_id),
      (SELECT s.plan FROM subscriptions s WHERE s.id = p.subscription_id)
    )
    WHERE p.plan IS NULL
    """)

    # 6. pro_entitlements
    alter table(:pro_entitlements) do
      add :pro_ended_at, :utc_datetime
      add :pro_ended_reason, :string, size: 16
    end

    create constraint(:pro_entitlements, :pro_entitlements_pro_ended_reason_check,
             check:
               "pro_ended_reason IS NULL OR pro_ended_reason IN ('cancelled','renewal_failed','pix_ended')"
           )

    # 2. plan_switches
    create table(:plan_switches, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :subscription_id, references(:subscriptions, type: :binary_id, on_delete: :delete_all),
        null: false

      add :from_plan, :string, size: 8, null: false
      add :to_plan, :string, size: 8, null: false
      add :currency, :string, size: 3, null: false
      add :amount, :integer, null: false
      add :effective_at, :utc_datetime, null: false
      add :state, :string, size: 12, null: false

      timestamps(type: :utc_datetime)
    end

    create constraint(:plan_switches, :plan_switches_plans_check,
             check: "from_plan IN ('monthly','yearly') AND to_plan IN ('monthly','yearly')"
           )

    create constraint(:plan_switches, :plan_switches_distinct_plans_check,
             check: "from_plan <> to_plan"
           )

    create constraint(:plan_switches, :plan_switches_currency_check,
             check: "currency IN ('usd','brl')"
           )

    create constraint(:plan_switches, :plan_switches_amount_check, check: "amount > 0")

    create constraint(:plan_switches, :plan_switches_state_check,
             check: "state IN ('scheduled','undone','discarded','applied')"
           )

    create index(:plan_switches, [:subscription_id])

    create unique_index(:plan_switches, [:subscription_id],
             where: "state = 'scheduled'",
             name: :plan_switches_one_scheduled_index
           )

    # 3. renewal_graces
    create table(:renewal_graces) do
      add :subscription_id, references(:subscriptions, type: :binary_id, on_delete: :delete_all),
        null: false

      add :due_at, :utc_datetime, null: false
      add :grace_ends_at, :utc_datetime, null: false
      add :attempts, :integer, null: false, default: 1
      add :provider_invoice_ref, :text, null: false
      add :outcome, :string, size: 12
      add :closed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create constraint(:renewal_graces, :renewal_graces_attempts_check, check: "attempts >= 1")

    create constraint(:renewal_graces, :renewal_graces_outcome_check,
             check: "outcome IS NULL OR outcome IN ('fixed','expired','cancelled','deleted')"
           )

    create unique_index(:renewal_graces, [:subscription_id, :due_at],
             name: :renewal_graces_subscription_id_due_at_index
           )

    create index(:renewal_graces, [:grace_ends_at],
             where: "outcome IS NULL",
             name: :renewal_graces_open_grace_ends_at_index
           )

    # 4. subscription_events
    create table(:subscription_events) do
      add :subscription_id, references(:subscriptions, type: :binary_id, on_delete: :nilify_all)
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :kind, :string, size: 24, null: false
      add :dedupe_key, :text, null: false
      add :data, :map, null: false, default: %{}
      add :email_sent_at, :utc_datetime

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create constraint(:subscription_events, :subscription_events_kind_check,
             check:
               "kind IN ('cancelled','cancellation_undone','switch_scheduled','switch_undone','switch_discarded','renewal_failed','renewal_fixed','renewal_not_fixed','ended','card_changed','card_change_failed')"
           )

    create unique_index(:subscription_events, [:subscription_id, :kind, :dedupe_key],
             name: :subscription_events_subscription_id_kind_dedupe_key_index
           )

    create index(:subscription_events, [:user_id])

    # 7. payment_issues: the kind check gains `cancel_pending`
    drop constraint(:payment_issues, :payment_issues_kind_check)

    create constraint(:payment_issues, :payment_issues_kind_check,
             check:
               "kind IN ('forged','unknown_account','mismatch','duplicate_paid','refund','chargeback','cancel_pending')"
           )
  end

  def down do
    # Rows of the new kind cannot satisfy the old check
    execute("DELETE FROM payment_issues WHERE kind = 'cancel_pending'")

    drop constraint(:payment_issues, :payment_issues_kind_check)

    create constraint(:payment_issues, :payment_issues_kind_check,
             check:
               "kind IN ('forged','unknown_account','mismatch','duplicate_paid','refund','chargeback')"
           )

    drop table(:subscription_events)
    drop table(:renewal_graces)
    drop table(:plan_switches)

    drop constraint(:pro_entitlements, :pro_entitlements_pro_ended_reason_check)

    alter table(:pro_entitlements) do
      remove :pro_ended_at
      remove :pro_ended_reason
    end

    drop constraint(:payments, :payments_card_last4_check)
    drop constraint(:payments, :payments_plan_check)
    drop constraint(:payments, :payments_state_check)

    alter table(:payments) do
      remove :state
      remove :plan
      remove :card_brand
      remove :card_last4
    end

    drop constraint(:subscriptions, :subscriptions_ended_reason_check)
    drop constraint(:subscriptions, :subscriptions_card_last4_check)

    alter table(:subscriptions) do
      remove :card_brand
      remove :card_last4
      remove :cancel_requested_at
      remove :cancel_effective_at
      remove :ended_at
      remove :ended_reason
      remove :provider_schedule_ref
    end
  end
end
