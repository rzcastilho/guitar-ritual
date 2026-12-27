defmodule Fretmonk.Accounts.User do
  @moduledoc """
  A person identified by their sign-in provider account (data-model.md § 1).

  Identity is `(provider, provider_uid)`; the email is private data, never a key.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Languages

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "users" do
    field :provider, Ecto.Enum, values: [:google]
    field :provider_uid, :string
    field :name, :string
    field :email, :string
    field :photo_url, :string
    field :locale, :string, default: "pt-BR"
    field :theme, Ecto.Enum, values: [:system, :dark, :light], default: :system
    field :last_access_at, :utc_datetime
    field :welcomed_at, :utc_datetime
    field :animate_session_end, :boolean, default: true
    field :custom_plan_order, :boolean, default: false
    # Never cast and never replaced on sign-in (data-model.md `users.tier`); read through
    # `Fretmonk.Entitlements`.
    field :tier, Ecto.Enum, values: [:free, :pro], default: :pro

    timestamps(type: :utc_datetime)
  end

  @doc """
  The only changeset: casts the normalised identity (`name`, `email`, `photo_url`).

  `provider`, `provider_uid`, `locale` and `last_access_at` are set on the struct.
  """
  def identity_changeset(%__MODULE__{} = user, attrs) do
    user
    |> cast(attrs, [:name, :email, :photo_url])
    |> validate_required([:email])
    |> validate_length(:email, max: 320)
    |> validate_length(:name, max: 200)
    |> validate_length(:photo_url, max: 2048)
    |> validate_format(:photo_url, ~r/^https:\/\//)
    |> validate_inclusion(:locale, Languages.codes())
    |> unique_constraint([:provider, :provider_uid], name: :users_provider_provider_uid_index)
    |> check_constraint(:photo_url, name: :users_photo_url_https)
  end

  @doc """
  Changeset for the interface language (data-model.md `users.locale`): casts only `:locale`.
  """
  def locale_changeset(%__MODULE__{} = user, attrs) do
    user
    |> cast(attrs, [:locale])
    |> validate_required([:locale])
    |> validate_inclusion(:locale, Languages.codes())
  end

  @doc """
  Changeset for the theme preference (data-model.md § 1): casts only `:theme`.
  """
  def theme_changeset(%__MODULE__{} = user, attrs) do
    user
    |> cast(attrs, [:theme])
    |> validate_required([:theme])
    |> validate_inclusion(:theme, [:system, :dark, :light])
    |> check_constraint(:theme, name: :users_theme_allowed)
  end

  @doc """
  Changeset for the session-end animation preference (026): casts only `:animate_session_end`.
  """
  def session_end_animation_changeset(%__MODULE__{} = user, attrs) do
    user
    |> cast(attrs, [:animate_session_end])
    |> validate_required([:animate_session_end])
  end
end
