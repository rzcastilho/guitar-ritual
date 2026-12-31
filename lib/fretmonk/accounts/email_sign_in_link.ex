defmodule Fretmonk.Accounts.EmailSignInLink do
  @moduledoc """
  The one live sign-in credential of an address (data-model.md § 2).

  A row is written by the request, gets its `token_hash` from the delivery job and is deleted when
  used, replaced or pruned. It is never updated to "used". No field is cast from params: the rows
  are built by `Fretmonk.Accounts.EmailSignIn`.

  `purpose` is `:sign_in` (asked from a device, `device_hash` set) or `:add_method` (asked by the
  signed-in account `user_id`, spec 067, `device_hash` unset).
  """
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}

  @type t :: %__MODULE__{}

  schema "email_sign_in_links" do
    field :email, :string
    field :token_hash, :binary
    field :device_hash, :binary
    field :purpose, Ecto.Enum, values: [:sign_in, :add_method], default: :sign_in
    field :user_id, :binary_id
    field :return_to, :string
    field :locale, :string
    field :inserted_at, :utc_datetime
    field :expires_at, :utc_datetime
  end
end
