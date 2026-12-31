defmodule Fretmonk.Accounts.SignInMethod do
  @moduledoc """
  One way an account signs in (spec 067, data-model.md § 2).

  `identifier` is the Google `sub` or the normalized address of an email method. The row belongs
  to one account (`user_id`, set on the struct, never cast): `(kind, identifier)` is unique
  across accounts and an account has at most one method of each kind.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "user_sign_in_methods" do
    belongs_to :user, User
    field :kind, Ecto.Enum, values: [:google, :email]
    field :identifier, :string
    field :email, :string

    timestamps(type: :utc_datetime)
  end

  @doc """
  The changeset of a new method. `user_id`, `kind`, `identifier` and `email` are set on the
  struct; nothing is cast. A taken `(kind, identifier)` becomes `:taken`, a second method of the
  same kind `:already_connected`.
  """
  def changeset(%__MODULE__{} = method) do
    method
    |> change()
    |> validate_required([:user_id, :kind, :identifier, :email])
    |> validate_length(:identifier, max: 255)
    |> validate_length(:email, max: 320)
    |> unique_constraint(:identifier,
      name: :user_sign_in_methods_kind_identifier_index,
      message: "taken"
    )
    |> unique_constraint(:kind,
      name: :user_sign_in_methods_user_id_kind_index,
      message: "already_connected"
    )
  end

  @doc "The reason of a failed insert: `:taken`, `:already_connected` or `:invalid`."
  @spec error_reason(Ecto.Changeset.t()) :: :taken | :already_connected | :invalid
  def error_reason(%Ecto.Changeset{errors: errors}) do
    cond do
      Keyword.get(errors, :identifier) |> match_message?("taken") -> :taken
      Keyword.get(errors, :kind) |> match_message?("already_connected") -> :already_connected
      true -> :invalid
    end
  end

  defp match_message?({message, _opts}, expected), do: message == expected
  defp match_message?(_, _), do: false
end
