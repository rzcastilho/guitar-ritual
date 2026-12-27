defmodule Fretmonk.Repo.Migrations.AddTierToUsers do
  use Ecto.Migration

  # data-model.md `users.tier`: a constant default fills every existing row with 'pro' in the
  # same statement, so no backfill is needed (FR-002).
  def up do
    alter table(:users) do
      add :tier, :string, size: 8, null: false, default: "pro"
    end

    create constraint(:users, :users_tier_check, check: "tier IN ('free','pro')")
  end

  def down do
    drop constraint(:users, :users_tier_check)

    alter table(:users) do
      remove :tier
    end
  end
end
