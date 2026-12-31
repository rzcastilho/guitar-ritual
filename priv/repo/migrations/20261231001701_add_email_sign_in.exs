defmodule Fretmonk.Repo.Migrations.AddEmailSignIn do
  use Ecto.Migration

  def change do
    # One live credential per address (data-model.md § 2).
    create table(:email_sign_in_links, primary_key: false) do
      add :id, :uuid, primary_key: true
      add :email, :string, size: 254, null: false
      add :token_hash, :binary
      add :device_hash, :binary, null: false
      add :return_to, :string, size: 2048
      add :locale, :string, size: 16, null: false
      add :inserted_at, :utc_datetime, null: false
      add :expires_at, :utc_datetime, null: false
    end

    create unique_index(:email_sign_in_links, [:email], name: :email_sign_in_links_email_index)

    create unique_index(:email_sign_in_links, [:token_hash],
             name: :email_sign_in_links_token_hash_index,
             where: "token_hash IS NOT NULL"
           )

    create index(:email_sign_in_links, [:expires_at])

    # Counts for the request limits: no address, no IP (data-model.md § 3).
    create table(:email_sign_in_requests) do
      add :kind, :string, size: 8, null: false
      add :key_hash, :binary, null: false
      add :inserted_at, :utc_datetime, null: false
    end

    create constraint(:email_sign_in_requests, :email_sign_in_requests_kind_allowed,
             check: "kind IN ('address', 'place')"
           )

    create index(:email_sign_in_requests, [:key_hash, :inserted_at])

    # FR-021 lookup: a Google account that owns the address (data-model.md § 1).
    create index(:users, ["lower(btrim(email))"],
             name: :users_google_email_lower_index,
             where: "provider = 'google'"
           )
  end
end
