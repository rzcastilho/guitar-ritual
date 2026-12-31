defmodule Fretmonk.Accounts.SignInMethodProof do
  @moduledoc """
  A short-lived, single-use step held between two requests of a method change (spec 067,
  data-model.md § 5). Only the SHA-256 of the token is stored. No field is cast from params: the
  owner (`user_id`, `session_id`) and the address are set by `Fretmonk.Accounts.SignInMethods`.
  """
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "sign_in_method_proofs" do
    field :kind, Ecto.Enum, values: [:add_google, :connect_email]
    field :token_hash, :binary
    field :user_id, :binary_id
    field :session_id, :binary_id
    field :email, :string
    field :expires_at, :utc_datetime
    field :inserted_at, :utc_datetime
  end
end
