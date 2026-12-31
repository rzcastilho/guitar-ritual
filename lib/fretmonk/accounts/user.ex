defmodule Fretmonk.Accounts.User do
  @moduledoc """
  A person identified by their sign-in provider account (data-model.md § 1).

  Identity lives in `Fretmonk.Accounts.SignInMethod` (`user_sign_in_methods`, spec 067): an account
  has one or two methods. `provider` records what the account was **created with** and never
  changes; `email` is the **own address**, a copy of the email of the oldest method, kept by
  `Fretmonk.Accounts.SignInMethods.refresh_own_address!/1`. The email is private data, never a key.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.SignInMethod
  alias Fretmonk.Languages

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "users" do
    field :provider, Ecto.Enum, values: [:google, :email]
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

    has_many :sign_in_methods, SignInMethod

    timestamps(type: :utc_datetime)
  end

  @doc """
  The only changeset: casts the normalised identity (`name`, `email`, `photo_url`).

  `provider`, `locale` and `last_access_at` are set on the struct.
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
    |> check_constraint(:photo_url, name: :users_photo_url_https)
  end

  @doc """
  Changeset for a new email account (data-model.md § 1): casts nothing.

  `provider`, `email`, `locale` and `last_access_at` are set on the struct; the name stays `nil`
  until the display name step. `address` is the normalized address.
  """
  def email_account_changeset(%__MODULE__{} = user, %{address: address, locale: locale, now: now}) do
    user
    |> change(
      provider: :email,
      email: address,
      locale: locale,
      last_access_at: now
    )
    |> validate_length(:email, max: 320)
    |> validate_inclusion(:locale, Languages.codes())
  end

  @doc """
  Changeset for the display name step (data-model.md `users.name`): casts only `:name`.

  The name is trimmed, required, 1 to 60 graphemes and must not look like an email address.
  It is plain text everywhere it is shown.
  """
  def display_name_changeset(%__MODULE__{} = user, attrs) do
    user
    |> cast(attrs, [:name])
    |> update_change(:name, &String.trim/1)
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 60, count: :graphemes)
    # The column is `varchar(200)`, which counts code points: a name of 60 many-part graphemes
    # (emoji sequences) must not reach the database as a failed insert.
    |> validate_length(:name, max: 200, count: :codepoints)
    |> validate_change(:name, fn :name, name ->
      if String.match?(name, ~r/@[^@]*\./u),
        do: [name: "looks like an email address"],
        else: []
    end)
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
