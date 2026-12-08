defmodule GuitarRitual.Repo.Migrations.CreatePractice do
  use Ecto.Migration

  def change do
    create table(:practice_day_states, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :plan_id, references(:plans, type: :binary_id, on_delete: :nilify_all)
      add :date, :date, null: false
      add :weekday, :smallint, null: false
      add :blocks, :map, null: false, default: %{}
      # Not a foreign key: the block may be removed from the plan later.
      add :focus_block_id, :binary_id
      add :counted_block_ids, {:array, :binary_id}, null: false, default: []
      add :saved_at, :utc_datetime_usec, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:practice_day_states, [:user_id, :date, :weekday],
             name: :practice_day_states_user_date_weekday_index
           )

    create index(:practice_day_states, [:date], name: :practice_day_states_date_index)

    create constraint(:practice_day_states, :practice_day_states_weekday_range,
             check: "weekday BETWEEN 1 AND 7"
           )

    create constraint(:practice_day_states, :practice_day_states_date_floor,
             check: "date >= '2026-01-01'"
           )

    create constraint(:practice_day_states, :practice_day_states_blocks_object,
             check: "jsonb_typeof(blocks) = 'object'"
           )

    create table(:practice_sessions, primary_key: false) do
      # The client-generated `session_id` of the fact: the idempotency key.
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :plan_id, references(:plans, type: :binary_id, on_delete: :nilify_all)
      add :date, :date, null: false
      add :weekday, :smallint, null: false
      add :minutes, :integer, null: false
      add :block_count, :smallint, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:practice_sessions, [:user_id, :date],
             name: :practice_sessions_user_id_date_index
           )

    create constraint(:practice_sessions, :practice_sessions_weekday_range,
             check: "weekday BETWEEN 1 AND 7"
           )

    create constraint(:practice_sessions, :practice_sessions_minutes_range,
             check: "minutes BETWEEN 5 AND 3600"
           )

    create constraint(:practice_sessions, :practice_sessions_block_count_range,
             check: "block_count BETWEEN 1 AND 30"
           )
  end
end
