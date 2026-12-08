defmodule GuitarRitual.Templates.TeamIdentity do
  @moduledoc """
  A team member's access to the templates API (data-model.md § 3). Only the SHA-256 of the
  token is stored; identities are revoked, never deleted.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "team_identities" do
    field :label, :string
    field :token_hash, :binary, redact: true
    field :expires_at, :utc_datetime_usec
    field :revoked_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for granting an identity; `token_hash` and `expires_at` are set by the caller."
  def changeset(%__MODULE__{} = identity, attrs) do
    identity
    |> cast(attrs, [:label, :token_hash, :expires_at])
    |> update_change(:label, &String.trim/1)
    |> validate_required([:label, :token_hash, :expires_at])
    |> validate_length(:label, min: 1, max: 100, count: :codepoints)
    |> unique_constraint(:token_hash)
  end
end
