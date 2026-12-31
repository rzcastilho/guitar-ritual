defmodule Fretmonk.Accounts.SignInMethodNotice do
  @moduledoc """
  One pending change notice to one recipient (spec 067, data-model.md § 6). The delivery job
  holds only the row id. No field is cast from params.
  """
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "sign_in_method_notices" do
    field :user_id, :binary_id
    field :recipient, :string
    field :event, Ecto.Enum, values: [:added, :removed]
    field :method_kind, Ecto.Enum, values: [:google, :email]
    field :method_email, :string
    field :locale, :string
    field :occurred_at, :utc_datetime
  end
end
