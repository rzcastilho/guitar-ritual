defmodule Fretmonk.Accounts.SignInMethods do
  @moduledoc """
  The sign-in methods of an account (spec 067, contracts/contexts.md).

  An account has one or two methods, one of each kind (`:google`, `:email`), in
  `user_sign_in_methods`. This module holds the pieces every change shares: the list shown to the
  person, the own address (`users.email`, a copy of the email of the oldest method), the change
  notices and the failure wrapper. Every function takes the owner from a `Scope` or a row, never
  from input.

  Logs carry only `event=sign_in_method`, `outcome` and `user_id` (FR-038): never an address, a
  token or a `sub`.
  """
  import Ecto.Query

  require Logger

  alias Fretmonk.Accounts

  alias Fretmonk.Accounts.{
    EmailSignIn,
    EmailSignInLink,
    Scope,
    SignInMethod,
    SignInMethodNotice,
    SignInMethodProof,
    User,
    UserSession
  }

  alias Fretmonk.Accounts.Workers.DeliverMethodNotice
  alias Fretmonk.{Clock, Repo}

  @type kind :: :google | :email
  @type method_row :: %{kind: kind, email: String.t(), added_at: DateTime.t()}

  @kind_order %{google: 0, email: 1}

  @doc """
  The connected methods of the scope's account, in the fixed order Google, Email.
  """
  @spec list(Scope.t()) :: [method_row]
  def list(%Scope{user: %User{id: user_id}}) do
    from(m in SignInMethod, where: m.user_id == ^user_id)
    |> Repo.all()
    |> Enum.sort_by(&Map.fetch!(@kind_order, &1.kind))
    |> Enum.map(&%{kind: &1.kind, email: &1.email, added_at: &1.inserted_at})
  end

  @doc """
  The own address: the `email` of the method with the smallest `(inserted_at, id)` (R-02).
  """
  @spec own_address([SignInMethod.t()]) :: String.t()
  def own_address([_ | _] = methods) do
    methods
    |> Enum.min_by(&{DateTime.to_unix(&1.inserted_at), &1.id})
    |> Map.fetch!(:email)
  end

  @doc """
  Rewrites `users.email` from the methods of `user_id` and returns the address. Runs inside the
  transaction of the change, so the copy never differs from the methods (FR-006).
  """
  @spec refresh_own_address!(Ecto.UUID.t()) :: String.t()
  def refresh_own_address!(user_id) do
    address =
      from(m in SignInMethod, where: m.user_id == ^user_id)
      |> Repo.all()
      |> own_address()

    from(u in User, where: u.id == ^user_id and u.email != ^address)
    |> Repo.update_all(set: [email: address, updated_at: Clock.utc_now()])

    address
  end

  @doc """
  The addresses to tell about a change (FR-029, data-model.md § 6): the distinct, trimmed and
  lower-cased emails of the methods held `before` the change, minus the `added` address.
  For a removal `before` includes the removed method and `added` is `nil`. Pure.
  """
  @spec notice_recipients([SignInMethod.t()], String.t() | nil) :: [String.t()]
  def notice_recipients(before, added) when is_list(before) do
    excluded = if is_binary(added), do: normalize(added)

    before
    |> sort_oldest_first()
    |> Enum.map(&normalize(&1.email))
    |> Enum.uniq()
    |> Enum.reject(&(&1 == excluded))
  end

  defp sort_oldest_first(methods),
    do: Enum.sort_by(methods, &{DateTime.to_unix(&1.inserted_at), &1.id})

  defp normalize(address), do: address |> String.trim() |> String.downcase()

  @doc """
  Inserts one `sign_in_method_notices` row per recipient and queues its delivery job. Call it
  inside the transaction of the change: the notices exist exactly when the change does. Nothing is
  written for an empty set. Returns the notices.
  """
  @spec record_notices(
          User.t() | map(),
          :added | :removed,
          %{kind: kind, email: String.t()},
          [String.t()],
          DateTime.t()
        ) :: [SignInMethodNotice.t()]
  def record_notices(_user, _event, _method, [], _occurred_at), do: []

  def record_notices(%{id: user_id, locale: locale}, event, method, recipients, occurred_at) do
    Enum.map(recipients, fn recipient ->
      notice =
        Repo.insert!(
          %SignInMethodNotice{
            user_id: user_id,
            recipient: recipient,
            event: event,
            method_kind: method.kind,
            method_email: method.email,
            locale: locale,
            occurred_at: occurred_at
          },
          log: false
        )

      Oban.insert!(DeliverMethodNotice.new(%{"notice_id" => notice.id}))
      notice
    end)
  end

  @doc """
  Adds the email method for `address` to the account (FR-011, FR-015 to FR-018).

  Call it inside the transaction of `EmailSignIn.consume_addition/2`. It locks the user row and the
  address, refuses with `:already_connected` (the account has an email method), `:taken` (another
  account holds that email method) or `:taken_google` (another account's Google method has that
  email); the account's own Google email never blocks (FR-017). On success it inserts the method,
  rewrites `users.email` and records the notices (FR-029). The name, language, tier, content and
  other sessions are not touched (FR-018).
  """
  @spec add_email(Scope.t() | Ecto.UUID.t(), String.t()) ::
          {:ok, SignInMethod.t()}
          | {:error, :already_connected | :taken | :taken_google | :failed}
  def add_email(%Scope{user: %User{id: user_id}}, address), do: add_email(user_id, address)

  def add_email(user_id, address) when is_binary(user_id) and is_binary(address) do
    guard(fn ->
      user = Repo.one!(from(u in User, where: u.id == ^user_id, lock: "FOR UPDATE"))
      EmailSignIn.lock_address(address)
      before = Repo.all(from(m in SignInMethod, where: m.user_id == ^user_id))

      with :ok <- check_not_connected(before),
           :ok <- check_address_free(user_id, address),
           {:ok, method} <- insert_email_method(user_id, address) do
        refresh_own_address!(user_id)

        record_notices(
          user,
          :added,
          %{kind: :email, email: address},
          notice_recipients(before, address),
          method.inserted_at
        )

        log(:added, user_id)
        {:ok, method}
      else
        {:error, reason} when reason in [:taken, :taken_google] ->
          log(:refused_taken, user_id)
          {:error, reason}

        {:error, reason} ->
          {:error, reason}
      end
    end)
  end

  defp check_not_connected(methods) do
    if Enum.any?(methods, &(&1.kind == :email)), do: {:error, :already_connected}, else: :ok
  end

  defp check_address_free(user_id, address) do
    cond do
      Repo.exists?(
        from(m in SignInMethod,
          where: m.kind == :email and m.identifier == ^address and m.user_id != ^user_id
        )
      ) ->
        {:error, :taken}

      Repo.exists?(
        from(m in SignInMethod,
          where:
            m.kind == :google and m.user_id != ^user_id and
                fragment("lower(btrim(?))", m.email) == ^address
        )
      ) ->
        {:error, :taken_google}

      true ->
        :ok
    end
  end

  # Under a savepoint: a unique violation of `(kind, identifier)` or `(user_id, kind)` is the final
  # guard of R-10 and must leave the caller's transaction usable (the link stays used up).
  defp insert_email_method(user_id, address) do
    now = Clock.utc_now()

    %SignInMethod{
      user_id: user_id,
      kind: :email,
      identifier: address,
      email: address,
      inserted_at: now,
      updated_at: now
    }
    |> SignInMethod.changeset()
    |> Repo.insert(mode: :savepoint)
    |> case do
      {:ok, method} -> {:ok, method}
      {:error, changeset} -> {:error, insert_error(SignInMethod.error_reason(changeset))}
    end
  end

  defp insert_error(:invalid), do: :taken
  defp insert_error(reason), do: reason

  @doc """
  Starts the addition of Google to the scope's account (R-07): a single-use proof bound to the
  browser's session, valid for `proof_ttl`. Only the SHA-256 of the token is stored; the raw token
  goes into the attempt in the encrypted session cookie. An older pending proof of the account is
  replaced.
  """
  @spec create_proof(:add_google, Scope.t()) :: {:ok, String.t()} | {:error, :failed}
  def create_proof(:add_google, %Scope{user: %User{id: user_id}, session_id: session_id}) do
    guard(fn ->
      token = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
      now = Clock.utc_now()

      {:ok, :ok} =
        Repo.transaction(fn ->
          Repo.delete_all(
            from(p in SignInMethodProof, where: p.user_id == ^user_id and p.kind == :add_google),
            log: false
          )

          Repo.insert!(
            %SignInMethodProof{
              kind: :add_google,
              token_hash: hash_token(token),
              user_id: user_id,
              session_id: session_id,
              expires_at: DateTime.add(now, proof_ttl_seconds(), :second),
              inserted_at: now
            },
            log: false
          )

          :ok
        end)

      {:ok, token}
    end)
  end

  @doc """
  Starts the connection of the address `address` to the Google account `holder_id` (R-12): a
  single-use proof, valid for `proof_ttl`, carrying the address and no session. It is made by the
  page that offers "Connect this address to that account", after the link is used up. Only the
  SHA-256 of the token is stored. An older pending connect proof of the account is replaced.
  """
  @spec create_proof(:connect_email, Ecto.UUID.t(), String.t()) ::
          {:ok, String.t()} | {:error, :failed}
  def create_proof(:connect_email, holder_id, address)
      when is_binary(holder_id) and is_binary(address) do
    guard(fn ->
      token = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
      now = Clock.utc_now()

      {:ok, :ok} =
        Repo.transaction(fn ->
          Repo.delete_all(
            from(p in SignInMethodProof,
              where: p.user_id == ^holder_id and p.kind == :connect_email
            ),
            log: false
          )

          Repo.insert!(
            %SignInMethodProof{
              kind: :connect_email,
              token_hash: hash_token(token),
              user_id: holder_id,
              email: address,
              expires_at: DateTime.add(now, proof_ttl_seconds(), :second),
              inserted_at: now
            },
            log: false
          )

          :ok
        end)

      {:ok, token}
    end)
  end

  @doc "Deletes the proof of `token`, if any (the popup was cancelled or failed)."
  @spec discard_proof(String.t() | nil) :: :ok
  def discard_proof(token) when is_binary(token) do
    Repo.delete_all(from(p in SignInMethodProof, where: p.token_hash == ^hash_token(token)),
      log: false
    )

    :ok
  rescue
    _ in [Postgrex.Error, DBConnection.ConnectionError] -> :ok
  end

  def discard_proof(_token), do: :ok

  @doc """
  Adds the Google method of `identity` to the account that holds the proof (FR-007 to FR-010).

  The proof is consumed first, atomically: unknown, used, expired or (with `session_id:`) bound to
  another session gives `{:error, :invalid_proof}` and the caller runs the usual sign-in (FR-009).
  Then `{:error, :already_connected}` when the account has Google, `{:error, :taken}` when any
  account has `(google, sub)` (FR-008); both leave everything unchanged. On success it inserts the
  method with the Google email, stores the photo, rewrites `users.email` and records the notices
  (FR-029). The name, language, tier, content and sessions are not touched (FR-010).
  """
  @spec add_google(String.t() | nil, map(), keyword()) ::
          {:ok, SignInMethod.t()}
          | {:error, :invalid_proof | :already_connected | :taken | :failed}
  def add_google(proof_token, identity, opts \\ [])

  def add_google(proof_token, identity, opts) when is_binary(proof_token) and is_map(identity) do
    with {:ok, sub, email} <- google_identity(identity) do
      guard(fn ->
        Repo.transaction(fn ->
          case consume_proof(proof_token, opts[:session_id]) do
            nil -> {:error, :invalid_proof}
            proof -> insert_google(proof.user_id, sub, email, identity[:picture])
          end
        end)
        |> case do
          {:ok, result} -> result
          {:error, _} -> {:error, :failed}
        end
      end)
    end
  end

  def add_google(_proof_token, _identity, _opts), do: {:error, :invalid_proof}

  @doc """
  Adds the email method of the proof's address to `user`, the account Google just signed in
  (FR-026, FR-027, data-model.md § 10).

  The proof is consumed first and atomically (`{:error, :expired}` when unknown, used or past its
  expiry). The method is added only when the signed-in account is the proof's account
  (`:other_account`), its Google email is the proof's address (`:other_account`), it has no email
  method (`:has_email`) and no other account holds the address (`:taken`). The user row and the
  address are locked, so the check and the insert are one step. The address is the account's own
  Google email, so nobody is told (FR-029).
  """
  @spec connect_email(String.t() | nil, User.t()) ::
          {:ok, SignInMethod.t()}
          | {:error, :expired | :other_account | :has_email | :taken | :failed}
  def connect_email(proof_token, %User{id: user_id}) when is_binary(proof_token) do
    guard(fn ->
      Repo.transaction(fn ->
        case consume_connect_proof(proof_token) do
          nil -> {:error, :expired}
          proof -> connect_locked(proof, user_id)
        end
      end)
      |> case do
        {:ok, result} -> result
        {:error, _} -> {:error, :failed}
      end
    end)
  end

  def connect_email(_proof_token, _user), do: {:error, :expired}

  defp consume_connect_proof(token) do
    now = Clock.utc_now()
    hash = hash_token(token)

    query =
      from(p in SignInMethodProof,
        where: p.token_hash == ^hash and p.kind == :connect_email and p.expires_at > ^now,
        select: p
      )

    case Repo.delete_all(query, log: false) do
      {1, [proof]} -> proof
      _ -> nil
    end
  end

  defp connect_locked(proof, user_id) do
    if proof.user_id != user_id do
      log(:refused_other_account, user_id)
      {:error, :other_account}
    else
      user = Repo.one!(from(u in User, where: u.id == ^user_id, lock: "FOR UPDATE"))
      EmailSignIn.lock_address(proof.email)
      before = Repo.all(from(m in SignInMethod, where: m.user_id == ^user_id))

      with :ok <- check_google_holds(before, proof.email),
           :ok <- check_no_email(before),
           :ok <- check_connect_address_free(user_id, proof.email),
           {:ok, method} <- insert_email_method(user_id, proof.email) do
        refresh_own_address!(user_id)

        record_notices(
          user,
          :added,
          %{kind: :email, email: proof.email},
          notice_recipients(before, proof.email),
          method.inserted_at
        )

        log(:connected, user_id)
        {:ok, method}
      else
        {:error, reason} = error when reason in [:other_account, :has_email, :taken] ->
          log(:"refused_#{reason}", user_id)
          error

        error ->
          error
      end
    end
  end

  defp check_google_holds(methods, address) do
    case Enum.find(methods, &(&1.kind == :google)) do
      %SignInMethod{email: email} -> if normalize(email) == address, do: :ok, else: other()
      nil -> other()
    end
  end

  defp other, do: {:error, :other_account}

  defp check_no_email(methods) do
    if Enum.any?(methods, &(&1.kind == :email)), do: {:error, :has_email}, else: :ok
  end

  defp check_connect_address_free(user_id, address) do
    case check_address_free(user_id, address) do
      :ok -> :ok
      {:error, _taken} -> {:error, :taken}
    end
  end

  defp google_identity(identity) do
    sub = trimmed(identity[:sub])
    email = trimmed(identity[:email])

    if sub && email, do: {:ok, sub, email}, else: {:error, :failed}
  end

  defp trimmed(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      value -> value
    end
  end

  defp trimmed(_), do: nil

  defp consume_proof(token, session_id) do
    now = Clock.utc_now()
    hash = hash_token(token)

    query =
      from(p in SignInMethodProof,
        where: p.token_hash == ^hash and p.kind == :add_google and p.expires_at > ^now,
        select: p
      )

    query = if session_id, do: where(query, [p], p.session_id == ^session_id), else: query

    case Repo.delete_all(query, log: false) do
      {1, [proof]} -> proof
      _ -> nil
    end
  end

  defp insert_google(user_id, sub, email, picture) do
    user = Repo.one!(from(u in User, where: u.id == ^user_id, lock: "FOR UPDATE"))
    before = Repo.all(from(m in SignInMethod, where: m.user_id == ^user_id))

    with :ok <- check_google_absent(before),
         :ok <- check_sub_free(sub),
         {:ok, method} <- insert_google_method(user_id, sub, email) do
      user
      |> Ecto.Changeset.change(photo_url: Accounts.normalise_photo(picture))
      |> Repo.update!()

      refresh_own_address!(user_id)

      record_notices(
        user,
        :added,
        %{kind: :google, email: email},
        notice_recipients(before, email),
        method.inserted_at
      )

      log(:added, user_id)
      {:ok, method}
    else
      {:error, :taken} = error ->
        log(:refused_taken, user_id)
        error

      error ->
        error
    end
  end

  defp check_google_absent(methods) do
    if Enum.any?(methods, &(&1.kind == :google)), do: {:error, :already_connected}, else: :ok
  end

  # Checked before the insert; the insert runs under a savepoint (R-10), so the unique index is the
  # final guard: of two racing additions of one `sub` the loser gets `:taken` and its proof is
  # still used up.
  defp check_sub_free(sub) do
    if Repo.exists?(from(m in SignInMethod, where: m.kind == :google and m.identifier == ^sub)),
      do: {:error, :taken},
      else: :ok
  end

  defp insert_google_method(user_id, sub, email) do
    now = Clock.utc_now()

    %SignInMethod{
      user_id: user_id,
      kind: :google,
      identifier: sub,
      email: email,
      inserted_at: now,
      updated_at: now
    }
    |> SignInMethod.changeset()
    |> Repo.insert(mode: :savepoint)
    |> case do
      {:ok, method} -> {:ok, method}
      {:error, changeset} -> {:error, google_insert_error(SignInMethod.error_reason(changeset))}
    end
  end

  defp google_insert_error(:invalid), do: :failed
  defp google_insert_error(reason), do: reason

  @doc """
  Removes the method of `kind` from the scope's account (FR-019 to FR-022, R-09).

  One transaction under `FOR UPDATE` on the user row, so two removals of one account are
  serialised: with fewer than two methods it answers `{:error, :last_method}`; a method the
  account no longer has gives `{:error, :not_connected}`. Otherwise it deletes the method, every
  other session of the account, the removed address's sign-in links (the shared limit records stay),
  the account's pending proofs and, for Google, the stored photo; rewrites `users.email` and
  records the notices, the removed address included. The name, language, tier and content are not
  touched. Returns the LiveView socket ids of the deleted sessions: the caller broadcasts
  `"disconnect"` on each after the commit.
  """
  @spec remove(Scope.t(), kind) ::
          {:ok, %{socket_ids: [String.t()]}}
          | {:error, :last_method | :not_connected | :failed}
  def remove(%Scope{user: %User{id: user_id}, session_id: session_id}, kind)
      when kind in [:google, :email] do
    guard(fn ->
      Repo.transaction(fn -> remove_locked(user_id, session_id, kind) end)
      |> case do
        {:ok, result} -> {:ok, result}
        {:error, reason} -> {:error, reason}
      end
    end)
  end

  defp remove_locked(user_id, session_id, kind) do
    user = Repo.one!(from(u in User, where: u.id == ^user_id, lock: "FOR UPDATE"))
    before = Repo.all(from(m in SignInMethod, where: m.user_id == ^user_id))
    removed = Enum.find(before, &(&1.kind == kind))

    cond do
      is_nil(removed) ->
        Repo.rollback(:not_connected)

      length(before) < 2 ->
        log(:refused_last, user_id)
        Repo.rollback(:last_method)

      true ->
        Repo.delete!(removed)
        socket_ids = delete_other_sessions(user_id, session_id)
        erase_links_of(removed)
        Repo.delete_all(from(p in SignInMethodProof, where: p.user_id == ^user_id), log: false)
        if kind == :google, do: erase_photo(user)
        refresh_own_address!(user_id)

        record_notices(
          user,
          :removed,
          %{kind: kind, email: removed.email},
          notice_recipients(before, nil),
          Clock.utc_now()
        )

        log(:removed, user_id)
        %{socket_ids: socket_ids}
    end
  end

  defp delete_other_sessions(user_id, keep_session_id) do
    {_, hashes} =
      Repo.delete_all(
        from(s in UserSession,
          where: s.user_id == ^user_id and s.id != ^keep_session_id,
          select: s.token_hash
        )
      )

    Enum.map(hashes, &("user_sessions:" <> Base.url_encode64(&1)))
  end

  # The link rows only: the per-address limit records are shared and stay (R-09).
  defp erase_links_of(%SignInMethod{kind: :email, identifier: address}) do
    Repo.delete_all(from(l in EmailSignInLink, where: l.email == ^address), log: false)
  end

  defp erase_links_of(%SignInMethod{}), do: :ok

  defp erase_photo(user) do
    user |> Ecto.Changeset.change(photo_url: nil) |> Repo.update!()
  end

  defp hash_token(token), do: :crypto.hash(:sha256, token)

  @doc """
  Runs `fun` and turns a database failure into `{:error, :failed}`. Nothing is written by the
  failed call: `fun` is expected to run its writes in one transaction.
  """
  @spec guard((-> result)) :: result | {:error, :failed} when result: term()
  def guard(fun) when is_function(fun, 0) do
    fun.()
  rescue
    _ in [Postgrex.Error, DBConnection.ConnectionError] -> {:error, :failed}
  end

  @doc "Logs the outcome of a change: `event=sign_in_method outcome=<outcome> user_id=<id>`."
  @spec log(atom(), Ecto.UUID.t() | nil) :: :ok
  def log(outcome, user_id) do
    Logger.info("event=sign_in_method outcome=#{outcome} user_id=#{user_id}")
  end

  @doc "How long, in seconds, a proof stays valid."
  @spec proof_ttl_seconds() :: pos_integer()
  def proof_ttl_seconds, do: seconds(:proof_ttl)

  @doc "How long, in seconds, a change notice may wait for delivery before it is dropped."
  @spec notice_ttl_seconds() :: pos_integer()
  def notice_ttl_seconds, do: seconds(:notice_ttl)

  @doc """
  Deletes the proofs past their `expires_at` and the notices older than the notice lifetime.
  Returns `{proofs, notices}`.
  """
  @spec prune(DateTime.t()) :: {non_neg_integer(), non_neg_integer()}
  def prune(%DateTime{} = now) do
    cutoff = DateTime.add(now, -notice_ttl_seconds(), :second)

    {proofs, _} =
      Repo.delete_all(from(p in SignInMethodProof, where: p.expires_at <= ^now), log: false)

    {notices, _} =
      Repo.delete_all(from(n in SignInMethodNotice, where: n.occurred_at <= ^cutoff), log: false)

    {proofs, notices}
  end

  defp seconds(key) do
    {amount, unit} =
      :fretmonk |> Application.fetch_env!(__MODULE__) |> Keyword.fetch!(key)

    amount * unit_seconds(unit)
  end

  defp unit_seconds(:second), do: 1
  defp unit_seconds(:minute), do: 60
end
