defmodule Fretmonk.AccountsFixtures do
  @moduledoc "Test helpers for creating accounts and sessions."

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.{SignInMethod, User}
  alias Fretmonk.{Clock, Repo}

  def unique_provider_uid, do: "sub-#{System.unique_integer([:positive])}"

  def valid_identity(attrs \\ %{}) do
    Enum.into(attrs, %{
      sub: unique_provider_uid(),
      email: "person#{System.unique_integer([:positive])}@example.com",
      name: "Test Person",
      picture: "https://example.com/photo.jpg"
    })
  end

  @doc """
  Creates a user. Accepts `:theme` (default `:system`) and `:locale` (default `"pt-BR"`, so
  existing tests keep asserting Portuguese) options alongside identity attrs.
  """
  def user_fixture(attrs \\ %{}) do
    {theme, attrs} = attrs |> Enum.into(%{}) |> Map.pop(:theme, :system)
    {locale, attrs} = Map.pop(attrs, :locale, "pt-BR")
    {:ok, user} = attrs |> valid_identity() |> Accounts.sign_in_with_identity(locale)

    case theme do
      :system -> user
      theme -> user |> Ecto.Changeset.change(theme: theme) |> Fretmonk.Repo.update!()
    end
  end

  @doc "Creates a session for `user`; returns the raw cookie token."
  def session_token_fixture(user) do
    {:ok, token, _session} = Accounts.create_session(user)
    token
  end

  @doc "Creates an email account for `address` (already normalized); `name` defaults to a valid one."
  def email_user_fixture(address \\ nil, attrs \\ []) do
    address = address || "person#{System.unique_integer([:positive])}@example.com"
    now = Clock.utc_now()

    user =
      %User{}
      |> User.email_account_changeset(%{
        address: address,
        locale: Keyword.get(attrs, :locale, "en-US"),
        now: now
      })
      |> Ecto.Changeset.change(name: Keyword.get(attrs, :name, "Ana"))
      |> Repo.insert!()

    Repo.insert!(%SignInMethod{
      user_id: user.id,
      kind: :email,
      identifier: address,
      email: address,
      inserted_at: now,
      updated_at: now
    })

    user
  end

  @doc """
  Creates an account with the given connected methods (spec 067): `:google`, `:email` or `:both`.

  Options:

    * `:sub` and `:google_email` of the Google method (default: generated)
    * `:email` the address of the email method (default: generated)
    * `:created_with` `:google` or `:email`: `users.provider` and the method that is the oldest
      (default `:email` for `:email`, otherwise `:google`)
    * `:created_at` the date of the account and of its first method (default one day ago);
      `:added_at` the date of the second method (default one hour after `:created_at`)
    * `:locale` (default `"en-US"`), `:name` (default by `:created_with`)

  `users.email` is the address of the oldest method, as the app keeps it.
  """
  def user_with_methods(kind, opts \\ []) when kind in [:google, :email, :both] do
    sub = Keyword.get_lazy(opts, :sub, &unique_provider_uid/0)
    n = System.unique_integer([:positive])
    google_email = Keyword.get(opts, :google_email, "google#{n}@example.com")
    address = Keyword.get(opts, :email, "email#{n}@example.com")
    created_with = Keyword.get(opts, :created_with, if(kind == :email, do: :email, else: :google))

    created_at =
      Keyword.get_lazy(opts, :created_at, fn -> DateTime.add(Clock.utc_now(), -86_400) end)

    added_at = Keyword.get_lazy(opts, :added_at, fn -> DateTime.add(created_at, 3_600) end)

    methods =
      [{:google, sub, google_email}, {:email, address, address}]
      |> Enum.filter(fn {k, _, _} -> kind == :both or kind == k end)
      |> Enum.map(fn {k, identifier, email} ->
        at = if k == created_with or kind != :both, do: created_at, else: added_at
        %{kind: k, identifier: identifier, email: email, at: at}
      end)

    own = Enum.min_by(methods, &DateTime.to_unix(&1.at))

    user =
      Repo.insert!(%User{
        provider: created_with,
        email: own.email,
        name:
          Keyword.get(opts, :name, if(created_with == :google, do: "Test Person", else: "Ana")),
        locale: Keyword.get(opts, :locale, "en-US"),
        last_access_at: created_at,
        inserted_at: created_at,
        updated_at: created_at
      })

    for m <- methods do
      Repo.insert!(%SignInMethod{
        user_id: user.id,
        kind: m.kind,
        identifier: m.identifier,
        email: m.email,
        inserted_at: m.at,
        updated_at: m.at
      })
    end

    user
  end

  @doc "The user whose method of `kind` has `identifier` (the Google `sub` or the address), or nil."
  def user_by_method(kind, identifier) do
    import Ecto.Query

    Repo.one(
      from u in User,
        join: m in SignInMethod,
        on: m.user_id == u.id and m.kind == ^kind and m.identifier == ^identifier,
        select: u
    )
  end

  @doc "Like `user_by_method/2`, raising when there is none."
  def user_by_method!(kind, identifier),
    do: user_by_method(kind, identifier) || raise("no #{kind} method #{inspect(identifier)}")

  @doc "The `user_sign_in_methods` row of `user` of `kind`, or nil."
  def method_of(user, kind), do: Repo.get_by(SignInMethod, user_id: user.id, kind: kind)

  @doc "Creates one more session for `user`; returns `{raw_token, session}`."
  def second_session_fixture(user) do
    {:ok, token, session} = Accounts.create_session(user)
    {token, session}
  end

  @doc """
  Moves every limit record of the sign-in links `seconds` back, so the next request is judged as
  if that time had passed (the 60-second rule, the hourly windows).
  """
  def age_sign_in_requests(seconds) do
    Fretmonk.Repo.query!(
      "UPDATE email_sign_in_requests SET inserted_at = inserted_at - $1::integer * interval '1 second'",
      [seconds]
    )

    :ok
  end
end
