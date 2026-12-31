defmodule Fretmonk.Repo.Migrations.AddLinkedSignInMethods do
  use Ecto.Migration

  # Spec 067, data-model.md § 1–§6: the identity moves from `users.provider_uid` to
  # `user_sign_in_methods`; the add-address link, the proofs and the change notices get their tables.

  def up do
    # § 2 — one row per connected method, one or two per account.
    create table(:user_sign_in_methods, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :kind, :string, size: 8, null: false
      add :identifier, :string, size: 255, null: false
      add :email, :string, size: 320, null: false

      timestamps(type: :utc_datetime)
    end

    create constraint(:user_sign_in_methods, :user_sign_in_methods_kind_allowed,
             check: "kind IN ('google', 'email')"
           )

    create unique_index(:user_sign_in_methods, [:kind, :identifier],
             name: :user_sign_in_methods_kind_identifier_index
           )

    create unique_index(:user_sign_in_methods, [:user_id, :kind],
             name: :user_sign_in_methods_user_id_kind_index
           )

    create index(:user_sign_in_methods, ["lower(btrim(email))"],
             name: :user_sign_in_methods_google_email_lower_index,
             where: "kind = 'google'"
           )

    # FR-005: the original method is dated by the creation of the account.
    execute """
    INSERT INTO user_sign_in_methods (id, user_id, kind, identifier, email, inserted_at, updated_at)
    SELECT gen_random_uuid(), id, provider, provider_uid, email, inserted_at, inserted_at FROM users
    """

    drop index(:users, [:provider, :provider_uid], name: :users_provider_provider_uid_index)
    drop index(:users, ["lower(btrim(email))"], name: :users_google_email_lower_index)

    alter table(:users) do
      remove :provider_uid
    end

    # § 3 — the add-address link shares the table and the limits of the sign-in link.
    alter table(:email_sign_in_links) do
      add :purpose, :string, size: 12, null: false, default: "sign_in"
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all)
      modify :device_hash, :binary, null: true, from: {:binary, null: false}
    end

    create constraint(:email_sign_in_links, :email_sign_in_links_purpose_allowed,
             check: "purpose IN ('sign_in', 'add_method')"
           )

    create constraint(:email_sign_in_links, :email_sign_in_links_purpose_fields,
             check:
               "(purpose = 'sign_in' AND device_hash IS NOT NULL) OR " <>
                 "(purpose = 'add_method' AND user_id IS NOT NULL)"
           )

    # § 5 — the single-use step held between two requests.
    create table(:sign_in_method_proofs, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :kind, :string, size: 16, null: false
      add :token_hash, :binary, null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :session_id, references(:user_sessions, type: :binary_id, on_delete: :delete_all)
      add :email, :string, size: 320
      add :expires_at, :utc_datetime, null: false
      add :inserted_at, :utc_datetime, null: false
    end

    create constraint(:sign_in_method_proofs, :sign_in_method_proofs_kind_allowed,
             check: "kind IN ('add_google', 'connect_email')"
           )

    create constraint(:sign_in_method_proofs, :sign_in_method_proofs_kind_fields,
             check:
               "(kind = 'add_google' AND session_id IS NOT NULL) OR " <>
                 "(kind = 'connect_email' AND email IS NOT NULL)"
           )

    create unique_index(:sign_in_method_proofs, [:token_hash],
             name: :sign_in_method_proofs_token_hash_index
           )

    create index(:sign_in_method_proofs, [:expires_at])
    create index(:sign_in_method_proofs, [:user_id])
    create index(:sign_in_method_proofs, [:session_id])

    # § 6 — one pending change notice to one recipient.
    create table(:sign_in_method_notices, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :recipient, :string, size: 320, null: false
      add :event, :string, size: 8, null: false
      add :method_kind, :string, size: 8, null: false
      add :method_email, :string, size: 320, null: false
      add :locale, :string, size: 16, null: false
      add :occurred_at, :utc_datetime, null: false
    end

    create constraint(:sign_in_method_notices, :sign_in_method_notices_event_allowed,
             check: "event IN ('added', 'removed')"
           )

    create constraint(:sign_in_method_notices, :sign_in_method_notices_kind_allowed,
             check: "method_kind IN ('google', 'email')"
           )

    create index(:sign_in_method_notices, [:user_id])
    create index(:sign_in_method_notices, [:occurred_at])

    create index(:email_sign_in_links, [:user_id])
  end

  def down do
    drop table(:sign_in_method_notices)
    drop table(:sign_in_method_proofs)

    # Add-address links have no device; they cannot exist in the 066 shape.
    execute "DELETE FROM email_sign_in_links WHERE purpose <> 'sign_in'"

    drop constraint(:email_sign_in_links, :email_sign_in_links_purpose_fields)
    drop constraint(:email_sign_in_links, :email_sign_in_links_purpose_allowed)
    drop index(:email_sign_in_links, [:user_id])

    alter table(:email_sign_in_links) do
      remove :user_id
      remove :purpose
      modify :device_hash, :binary, null: false, from: {:binary, null: true}
    end

    alter table(:users) do
      add :provider_uid, :string, size: 255
    end

    execute """
    UPDATE users u
    SET provider_uid = m.identifier
    FROM user_sign_in_methods m
    WHERE m.user_id = u.id AND m.kind = u.provider
    """

    execute "ALTER TABLE users ALTER COLUMN provider_uid SET NOT NULL"

    create unique_index(:users, [:provider, :provider_uid],
             name: :users_provider_provider_uid_index
           )

    create index(:users, ["lower(btrim(email))"],
             name: :users_google_email_lower_index,
             where: "provider = 'google'"
           )

    drop table(:user_sign_in_methods)
  end
end
