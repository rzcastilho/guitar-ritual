defmodule Fretmonk.Accounts do
  @moduledoc """
  Accounts and browser sessions: identity normalisation, the sign-in upsert
  and the server-side session lifecycle (data-model.md, R-05 … R-07).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Ecto.Query

  require Logger

  alias Fretmonk.Accounts.{EmailSignIn, Scope, SignInMethod, SignInMethods, User, UserSession}
  alias Fretmonk.Billing.Trials
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.{Billing, Clock, Languages, Metrics, Moderation, Publications, Reports, Repo}

  @max_name 200
  @max_photo_url 2048

  @doc """
  Signs a provider identity in: normalises it (R-06) and resolves the account through its Google
  method, `(google, sub)` in `user_sign_in_methods` (spec 067, R-03).

  A returning identity refreshes the method's email, the photo and the last access; the name is
  refreshed only for an account created with Google (FR-010, FR-044), then the own address is
  rewritten from the methods. An unknown identity creates the account and its Google method in one
  transaction; a racing first sign-in of the same `sub` yields one account.

  A missing `sub` or email, or any database error, yields
  `{:error, :account_error}` and writes nothing.

  `locale` is the detected interface language. It is stored on insert only: an existing
  account keeps its language (research R-04). An unsupported code falls back to the default.
  """
  def sign_in_with_identity(identity, locale \\ nil) when is_map(identity) do
    locale = if Languages.supported?(locale), do: locale, else: Languages.default()
    now = Clock.utc_now()

    with sub when is_binary(sub) <- clean(identity[:sub]),
         email when is_binary(email) <- clean(identity[:email]),
         attrs = identity_attrs(identity, email),
         true <- User.identity_changeset(%User{locale: locale}, attrs).valid?,
         {:ok, user, outcome} <- resolve_google(sub, attrs, locale, now) do
      # Measured outside any transaction, once, by the call that inserted the account (feature 029).
      if outcome == :created, do: Metrics.record(user.id, :account_created, DateTime.to_date(now))

      {:ok, user}
    else
      _ -> {:error, :account_error}
    end
  end

  defp identity_attrs(identity, email) do
    %{
      name: identity[:name] |> clean() |> truncate(@max_name),
      email: email,
      photo_url: normalise_photo(identity[:picture])
    }
  end

  defp resolve_google(sub, attrs, locale, now) do
    case find_google_user(sub) do
      %User{} = user ->
        refresh_google_user(user.id, sub, attrs, now)

      nil ->
        case create_google_user(sub, attrs, locale, now) do
          {:error, :lost_race} -> refresh_after_race(sub, attrs, now)
          other -> other
        end
    end
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :db_error}
  end

  defp find_google_user(sub) do
    Repo.one(
      from u in User,
        join: m in SignInMethod,
        on: m.user_id == u.id and m.kind == :google and m.identifier == ^sub,
        select: u
    )
  end

  defp refresh_after_race(sub, attrs, now) do
    case find_google_user(sub) do
      %User{} = user -> refresh_google_user(user.id, sub, attrs, now)
      nil -> {:error, :account_error}
    end
  end

  # A returning identity. The row is locked so a concurrent removal or sign-in sees the result.
  defp refresh_google_user(user_id, sub, attrs, now) do
    Repo.transaction(fn ->
      user = Repo.one!(from u in User, where: u.id == ^user_id, lock: "FOR UPDATE")

      Repo.update_all(
        from(m in SignInMethod,
          where: m.user_id == ^user_id and m.kind == :google and m.identifier == ^sub
        ),
        set: [email: attrs.email, updated_at: now]
      )

      changes = [photo_url: attrs.photo_url, last_access_at: now]
      changes = if user.provider == :google, do: [{:name, attrs.name} | changes], else: changes

      user = user |> Ecto.Changeset.change(changes) |> Repo.update!()
      %{user | email: SignInMethods.refresh_own_address!(user_id)}
    end)
    |> case do
      {:ok, user} -> {:ok, user, :existing}
      {:error, _} -> {:error, :account_error}
    end
  end

  # `on_conflict: :nothing` makes a racing first sign-in of the same `sub` yield one account: the
  # method row is re-read by its identity and the transaction is undone when it is not ours.
  defp create_google_user(sub, attrs, locale, now) do
    id = Ecto.UUID.generate()

    changeset =
      User.identity_changeset(
        %User{
          id: id,
          provider: :google,
          locale: locale,
          last_access_at: now,
          inserted_at: now
        },
        attrs
      )

    Repo.transaction(fn ->
      with {:ok, user} <- Repo.insert(changeset),
           {:ok, method} <- insert_google_method(user, sub, attrs.email, now) do
        if method.user_id == user.id do
          # In the creation transaction: the account never exists without its trial (FR-010).
          Trials.grant_at_sign_up!(user, now)
          user
        else
          Repo.rollback(:lost_race)
        end
      else
        {:error, _changeset} -> Repo.rollback(:account_error)
      end
    end)
    |> case do
      {:ok, user} -> {:ok, user, :created}
      {:error, :lost_race} -> {:error, :lost_race}
      {:error, _} -> {:error, :account_error}
    end
  end

  defp insert_google_method(user, sub, email, now) do
    result =
      Repo.insert(
        %SignInMethod{
          user_id: user.id,
          kind: :google,
          identifier: sub,
          email: email,
          inserted_at: now,
          updated_at: now
        },
        on_conflict: :nothing,
        conflict_target: [:kind, :identifier]
      )

    with {:ok, _method} <- result do
      {:ok, Repo.get_by!(SignInMethod, kind: :google, identifier: sub)}
    end
  end

  defp clean(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp clean(_), do: nil

  defp truncate(nil, _max), do: nil
  defp truncate(value, max), do: String.slice(value, 0, max)

  @doc false
  # The photo URL to store: `https`, bounded, or `nil`. Shared with `SignInMethods.add_google/3`.
  def normalise_photo(value) do
    with url when is_binary(url) <- clean(value),
         true <- byte_size(url) <= @max_photo_url,
         {:ok, %URI{scheme: "https", host: host}} when is_binary(host) and host != "" <-
           URI.new(url) do
      url
    else
      _ -> nil
    end
  end

  @doc """
  Deletes `user`. The `usage_events_anonymize` database trigger replaces the account id of
  their usage events with one shared random id in the same transaction (feature 029, R-07).

  No UI yet; entry point for the future account-deletion flow.
  """
  @spec delete_account(User.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def delete_account(%User{} = user) do
    Repo.transaction(fn ->
      Moderation.clear_reasons_for_user!(user.id)
      Publications.erase_for_user!(user.id)
      Reports.detach_reporter!(user.id)
      erase_sign_in_links(user.id)

      case Repo.delete(user) do
        {:ok, deleted} -> deleted
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  @doc """
  Erases the scope's own account and everything it owns, all or nothing (feature 036, R-03).

  The id comes from the scope only. The user row is locked first, so two concurrent calls are
  serialised and the second finds no row. FK cascades remove the owned rows and the
  `usage_events_anonymize` trigger re-keys the usage events. The `:account_delete` fault seam
  runs *after* the delete, so an injected failure proves the rollback.

  Returns `{:ok, %{locale: locale, socket_ids: ids}}` (the LiveView socket ids of every
  session, for the caller to disconnect after commit), `{:error, :not_found}` (already
  deleted, nothing written) or `{:error, :failed}` (rolled back).
  """
  @spec delete_own_account(Scope.t()) ::
          {:ok, %{locale: String.t(), socket_ids: [String.t()]}}
          | {:error, :not_found | :failed}
  def delete_own_account(%Scope{user: %User{id: id}}) do
    # The user's publications are erased *before* the `users` delete below, in the same
    # transaction. Copies made by others are separate rows and stay untouched; nothing here
    # touches other users or Team content.
    Repo.transaction(fn ->
      case Repo.one(
             from u in User,
               where: u.id == ^id,
               select: u.locale,
               lock: "FOR UPDATE"
           ) do
        nil ->
          Repo.rollback(:not_found)

        locale ->
          hashes = Repo.all(from s in UserSession, where: s.user_id == ^id, select: s.token_hash)
          Moderation.clear_reasons_for_user!(id)
          Publications.erase_for_user!(id)
          Reports.detach_reporter!(id)
          erase_sign_in_links(id)
          Billing.end_for_deleted_account!(id)
          Repo.delete_all(from u in User, where: u.id == ^id)
          FaultInjection.maybe_fail!(:account_delete, id)
          FaultInjection.maybe_delay!(:account_delete, id)

          %{
            locale: locale,
            socket_ids: Enum.map(hashes, &("user_sessions:" <> Base.url_encode64(&1)))
          }
      end
    end)
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :failed}
  end

  # Every email method's address leaves the sign-in link tables with the account (spec 066,
  # FR-029; spec 067, FR-035). The methods themselves, the add links, proofs and notices go by FK
  # cascade with the user row.
  defp erase_sign_in_links(user_id) do
    from(m in SignInMethod,
      where: m.user_id == ^user_id and m.kind == :email,
      select: m.identifier
    )
    |> Repo.all()
    |> Enum.each(&EmailSignIn.erase_for_address/1)
  end

  @doc """
  The name to show for `user`: the provider name, or the catalog default
  when the provider gave none. The email is never a fallback (R-06).
  """
  def display_name(%User{name: name}) when is_binary(name) and name != "", do: name
  def display_name(%User{}), do: gettext("account.default_name")

  @doc """
  Whether `user` still has to choose a display name: an email account is created with none
  (spec 066, FR-019). Every other account came with a name or has the catalog default.
  """
  @spec display_name_pending?(User.t()) :: boolean()
  def display_name_pending?(%User{provider: :email, name: name}), do: blank?(name)
  def display_name_pending?(%User{}), do: false

  @doc "The changeset of the display name step, for `to_form/2`."
  @spec change_display_name(User.t(), map()) :: Ecto.Changeset.t()
  def change_display_name(%User{} = user, attrs \\ %{}),
    do: User.display_name_changeset(user, attrs)

  @doc """
  Saves the display name of the scope's own user (the owner is never taken from input).
  """
  @spec save_display_name(Scope.t(), map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def save_display_name(%Scope{user: %User{} = user}, attrs) do
    user
    |> User.display_name_changeset(attrs)
    |> Repo.update()
  end

  defp blank?(value), do: not is_binary(value) or String.trim(value) == ""

  ## Theme preference

  @themes ~w(system dark light)

  @doc "The theme preference of `user`: `:system`, `:dark` or `:light`; anything else is `:system`."
  def theme(%User{theme: theme}) when theme in [:system, :dark, :light], do: theme
  def theme(_), do: :system

  @doc "Parses a theme string without creating atoms: `{:ok, atom}` or `:error`."
  def parse_theme(value) when value in @themes, do: {:ok, String.to_existing_atom(value)}
  def parse_theme(_), do: :error

  @doc """
  Stores the theme preference of the scope's own user (the owner is never taken
  from input). Returns `{:ok, user}`, `{:error, :invalid}` (no write) or
  `{:error, :db_error}`.
  """
  def update_theme(%Scope{user: %User{} = user}, value) do
    with {:ok, theme} <- parse_theme_value(value) do
      FaultInjection.maybe_fail!(:theme_save, user.id)

      user
      |> User.theme_changeset(%{theme: theme})
      |> Repo.update()
      |> case do
        {:ok, updated} -> {:ok, updated}
        {:error, _} -> {:error, :invalid}
      end
    end
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :db_error}
  end

  @doc """
  Stores the interface language of the scope's own user (FR-003). `code` must be a supported
  language code. Returns `{:ok, user}`, `{:error, :invalid}` (no write) or `{:error, :db_error}`.
  """
  def update_locale(%Scope{user: %User{} = user}, code) do
    if Languages.supported?(code) do
      FaultInjection.maybe_fail!(:locale_save, user.id)

      user
      |> User.locale_changeset(%{locale: code})
      |> Repo.update()
      |> case do
        {:ok, updated} -> {:ok, updated}
        {:error, _} -> {:error, :invalid}
      end
    else
      {:error, :invalid}
    end
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :db_error}
  end

  @doc """
  Records that the scope's own user has been shown the first-sign-in welcome (026). Idempotent:
  only an unset `welcomed_at` is written. Returns `:ok` or `{:error, :db_error}`.
  """
  def mark_welcomed(%Scope{user: %User{id: id}}) do
    now = DateTime.utc_now(:second)

    from(u in User, where: u.id == ^id and is_nil(u.welcomed_at))
    |> Repo.update_all(set: [welcomed_at: now])

    :ok
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :db_error}
  end

  @doc """
  Stores the session-end animation preference of the scope's own user (026). Accepts booleans
  only. Returns `{:ok, user}`, `{:error, :invalid}` (no write) or `{:error, :db_error}`.
  """
  def update_session_end_animation(%Scope{user: %User{} = user}, value) when is_boolean(value) do
    user
    |> User.session_end_animation_changeset(%{animate_session_end: value})
    |> Repo.update()
    |> case do
      {:ok, updated} -> {:ok, updated}
      {:error, _} -> {:error, :invalid}
    end
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :db_error}
  end

  def update_session_end_animation(%Scope{}, _value), do: {:error, :invalid}

  defp parse_theme_value(value) when value in [:system, :dark, :light], do: {:ok, value}

  defp parse_theme_value(value) do
    case parse_theme(value) do
      {:ok, theme} -> {:ok, theme}
      :error -> {:error, :invalid}
    end
  end

  ## Sessions

  @doc """
  Creates a session row for `user` and returns the raw token to keep in the
  cookie. Only the SHA-256 of the token is stored (R-07).
  """
  def create_session(%User{id: user_id}) do
    token = :crypto.strong_rand_bytes(32)

    row = %UserSession{
      user_id: user_id,
      token_hash: hash_token(token),
      last_active_at: Clock.utc_now()
    }

    case Repo.insert(row) do
      {:ok, session} -> {:ok, token, session}
      {:error, _} -> {:error, :account_error}
    end
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, :account_error}
  end

  @doc """
  Resolves a cookie token to a `Scope`, or `nil` when the session is unknown,
  revoked or idle past the inactivity limit (the expired row is deleted).

  A valid session is renewed when its last activity is at least
  `:session_renew_after` old, so renewal costs at most one write per hour.
  """
  def fetch_scope_by_token(token) when is_binary(token) do
    now = Clock.utc_now()

    query =
      from s in UserSession,
        where: s.token_hash == ^hash_token(token),
        join: u in assoc(s, :user),
        preload: [user: u]

    case Repo.one(query) do
      nil ->
        nil

      %UserSession{} = session ->
        cond do
          expired?(session, now) ->
            Logger.info("session_expired", event: "session_expired", user_id: session.user_id)
            Repo.delete_all(from s in UserSession, where: s.id == ^session.id)
            nil

          renew?(session, now) ->
            session |> renew(now) |> Scope.for_session()

          true ->
            Scope.for_session(session)
        end
    end
  end

  def fetch_scope_by_token(_), do: nil

  defp expired?(session, now),
    do:
      DateTime.compare(session.last_active_at, DateTime.add(now, -seconds(:session_inactivity))) !=
        :gt

  defp renew?(session, now),
    do: DateTime.diff(now, session.last_active_at) >= seconds(:session_renew_after)

  defp renew(session, now) do
    {:ok, session} =
      Repo.transaction(fn ->
        Repo.update_all(from(s in UserSession, where: s.id == ^session.id),
          set: [last_active_at: now]
        )

        Repo.update_all(from(u in User, where: u.id == ^session.user_id),
          set: [last_access_at: now]
        )

        %{session | last_active_at: now, user: %{session.user | last_access_at: now}}
      end)

    session
  end

  @doc "Deletes every session idle past the inactivity limit; returns how many were removed."
  def prune_expired_sessions do
    cutoff = DateTime.add(Clock.utc_now(), -seconds(:session_inactivity))
    {count, _} = Repo.delete_all(from s in UserSession, where: s.last_active_at <= ^cutoff)
    count
  end

  @doc "Deletes the session of `token` (sign-out). Idempotent."
  def delete_session(token) when is_binary(token) do
    Repo.delete_all(from s in UserSession, where: s.token_hash == ^hash_token(token))
    :ok
  end

  def delete_session(_), do: :ok

  @doc "How long, in seconds, a started sign-in attempt stays valid."
  def attempt_ttl_seconds, do: seconds(:attempt_ttl)

  @doc "The LiveView socket id that groups every socket of the session of `token`."
  def live_socket_id(token) when is_binary(token),
    do: "user_sessions:" <> Base.url_encode64(hash_token(token))

  defp hash_token(token), do: :crypto.hash(:sha256, token)

  defp seconds(key) do
    {amount, unit} = :fretmonk |> Application.fetch_env!(__MODULE__) |> Keyword.fetch!(key)
    amount * unit_seconds(unit)
  end

  defp unit_seconds(:minute), do: 60
  defp unit_seconds(:hour), do: 3_600
  defp unit_seconds(:day), do: 86_400
end
