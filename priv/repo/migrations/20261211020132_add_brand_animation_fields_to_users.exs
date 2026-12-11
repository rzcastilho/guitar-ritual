defmodule Fretmonk.Repo.Migrations.AddBrandAnimationFieldsToUsers do
  use Ecto.Migration

  # 026 logo animation: `welcomed_at` records when the account's first-sign-in welcome was shown
  # (null until then); `animate_session_end` is the preference for the session-end mark.
  def up do
    alter table(:users) do
      add :welcomed_at, :utc_datetime
      add :animate_session_end, :boolean, null: false, default: true
    end

    flush()

    # Accounts that existed before the welcome was built have already signed in: never replay it.
    execute "UPDATE users SET welcomed_at = inserted_at WHERE welcomed_at IS NULL"
  end

  def down do
    alter table(:users) do
      remove :animate_session_end
      remove :welcomed_at
    end
  end
end
