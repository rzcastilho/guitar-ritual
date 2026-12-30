defmodule Fretmonk.Repo.Migrations.CreateReminders do
  use Ecto.Migration

  def change do
    create table(:reminder_settings, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :enabled, :boolean, null: false, default: false
      add :time_of_day, :time, null: false, default: "19:00:00"
      add :time_zone, :string, size: 64, null: false
      add :armed_at, :utc_datetime, null: false
      add :stopped_reason, :string
      add :rejection_count, :integer, null: false, default: 0
      add :unsubscribe_token, :binary, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:reminder_settings, [:user_id], name: :reminder_settings_user_id_index)

    create unique_index(:reminder_settings, [:unsubscribe_token],
             name: :reminder_settings_unsubscribe_token_index
           )

    create index(:reminder_settings, [:user_id],
             where: "enabled",
             name: :reminder_settings_enabled_index
           )

    create constraint(:reminder_settings, :reminder_settings_time_step,
             check:
               "extract(second from time_of_day) = 0 and extract(minute from time_of_day)::int % 15 = 0"
           )

    create constraint(:reminder_settings, :reminder_settings_rejection_count_not_negative,
             check: "rejection_count >= 0"
           )

    create table(:reminder_days, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :date, :date, null: false
      add :status, :string, null: false
      add :due_at, :utc_datetime, null: false
      add :attempt_ref, :bigint
      add :handover_at, :utc_datetime
      add :provider_message_id, :string, size: 128
      add :rejected_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:reminder_days, [:user_id, :date],
             name: :reminder_days_user_id_date_index
           )

    create index(:reminder_days, [:date], name: :reminder_days_date_index)

    create index(:reminder_days, [:provider_message_id],
             name: :reminder_days_provider_message_id_index
           )
  end
end
