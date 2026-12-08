defmodule GuitarRitual.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :provider, :string, null: false
      add :provider_uid, :string, size: 255, null: false
      add :name, :string, size: 200
      add :email, :string, size: 320, null: false
      add :photo_url, :string, size: 2048
      add :locale, :string, size: 10, null: false, default: "pt-BR"
      add :last_access_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:provider, :provider_uid],
             name: :users_provider_provider_uid_index
           )

    create constraint(:users, :users_photo_url_https,
             check: "photo_url IS NULL OR photo_url LIKE 'https://%'"
           )
  end
end
