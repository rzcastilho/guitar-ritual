defmodule Fretmonk.Accounts.EmailSignInRequest do
  @moduledoc """
  One accepted link request, counted for the limits only (data-model.md § 3).

  Holds no address and no network address: `key_hash` is an HMAC of the key, not reversible
  without the server secret. No field is cast from params.
  """
  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "email_sign_in_requests" do
    field :kind, Ecto.Enum, values: [:address, :place]
    field :key_hash, :binary
    field :inserted_at, :utc_datetime
  end
end
