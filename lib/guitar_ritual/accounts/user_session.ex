defmodule GuitarRitual.Accounts.UserSession do
  @moduledoc """
  One signed-in browser (data-model.md § 2). Only the SHA-256 of the session
  token is stored; there is no `updated_at`.
  """
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "user_sessions" do
    field :token_hash, :binary
    field :last_active_at, :utc_datetime

    belongs_to :user, GuitarRitual.Accounts.User

    timestamps(type: :utc_datetime, updated_at: false)
  end
end
