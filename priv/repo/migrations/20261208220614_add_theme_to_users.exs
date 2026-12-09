defmodule GuitarRitual.Repo.Migrations.AddThemeToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :theme, :text, null: false, default: "system"
    end

    create constraint(:users, :users_theme_allowed, check: "theme IN ('system', 'dark', 'light')")
  end
end
