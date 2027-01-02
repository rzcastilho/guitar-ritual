defmodule Fretmonk.Accounts.EmailSignIn do
  @moduledoc """
  Sign-in links sent by email (spec 066; contracts/contexts.md, research R-02, R-03, R-06).

  There is at most one live link per address: a row of `email_sign_in_links`. A request replaces
  the row, so every older token stops matching. The raw token is made by the delivery job and only
  its SHA-256 is stored. Using a link deletes the row in the statement that finds it, so "used",
  "replaced", "expired" and "unknown" are the same answer (no live row).
  """
  import Ecto.Query

  alias Fretmonk.Accounts.{
    EmailAddress,
    EmailSignInLink,
    EmailSignInRequest,
    Scope,
    SignInMethod,
    SignInMethods,
    User
  }

  alias Fretmonk.Accounts.Workers.DeliverSignInLink
  alias Fretmonk.Billing.Trials
  alias Fretmonk.{Clock, Languages, Metrics, Repo}
  alias FretmonkWeb.ReturnTo

  @limiter_salt "email sign-in limits"
  @window_seconds 3600

  @type request_opts :: [
          return_to: String.t() | nil,
          locale: String.t(),
          place: String.t(),
          device_hash: binary(),
          purpose: :sign_in | :add_method,
          user_id: binary()
        ]

  @doc """
  Asks for a link for `address`.

  Writes nothing unless it returns `{:ok, :queued}`: the link row (replacing the address's older
  one), the two request records of the limits and the delivery job go in one transaction. The job
  args hold only the link id. A refused request writes nothing, so a refused person is not locked
  out for longer (research R-07).

  `purpose: :add_method` (spec 067) asks the link for the signed-in account `user_id`; it needs no
  `device_hash`. Both purposes share one row per address and the same limits (FR-012, FR-014).
  """
  @spec request_link(term(), request_opts()) ::
          {:ok, :queued}
          | {:error, :invalid_address}
          | {:error, {:throttled, pos_integer()}}
  def request_link(address, opts) do
    with {:ok, email} <- EmailAddress.normalize(address) do
      now = Clock.utc_now()
      address_key = key_hash(:address, email)
      place_key = key_hash(:place, to_string(opts[:place]))

      purpose = Keyword.get(opts, :purpose, :sign_in)

      row = %EmailSignInLink{
        id: Ecto.UUID.generate(),
        email: email,
        token_hash: nil,
        purpose: purpose,
        user_id: link_user_id(purpose, opts),
        device_hash: link_device_hash(purpose, opts),
        return_to: ReturnTo.sanitize(opts[:return_to]),
        locale: locale(opts[:locale]),
        inserted_at: now,
        expires_at: DateTime.add(now, ttl_seconds(), :second)
      }

      result =
        Repo.transaction(fn ->
          # Fixed order (address, then place) so two requests never wait on each other in a cycle.
          lock(address_key)
          lock(place_key)

          case wait_seconds(address_key, place_key, now) do
            nil -> queue(row, address_key, place_key, now)
            wait -> Repo.rollback({:throttled, wait})
          end
        end)

      case result do
        {:ok, :queued} -> {:ok, :queued}
        {:error, {:throttled, _wait} = refusal} -> {:error, refusal}
      end
    else
      :error -> {:error, :invalid_address}
    end
  end

  defp link_user_id(:add_method, opts), do: Keyword.fetch!(opts, :user_id)
  defp link_user_id(:sign_in, _opts), do: nil

  defp link_device_hash(:sign_in, opts), do: Keyword.fetch!(opts, :device_hash)
  defp link_device_hash(:add_method, _opts), do: nil

  defp queue(row, address_key, place_key, now) do
    link =
      Repo.insert!(row,
        on_conflict:
          {:replace,
           [
             :id,
             :token_hash,
             :device_hash,
             :purpose,
             :user_id,
             :return_to,
             :locale,
             :inserted_at,
             :expires_at
           ]},
        conflict_target: [:email],
        returning: true,
        log: false
      )

    Repo.insert_all(
      EmailSignInRequest,
      [
        %{kind: :address, key_hash: address_key, inserted_at: now},
        %{kind: :place, key_hash: place_key, inserted_at: now}
      ],
      log: false
    )

    Oban.insert!(DeliverSignInLink.new(%{"link_id" => link.id}))
    :queued
  end

  @doc """
  Takes the per-address advisory lock until the end of the caller's transaction, the one that
  `consume/2` takes before creating an account (research R-10). `address` is already normalized.
  """
  @spec lock_address(String.t()) :: :ok
  def lock_address(address) when is_binary(address) do
    lock(key_hash(:address, address))
    :ok
  end

  # Held to the end of the transaction: the count and the insert of one key are one step.
  defp lock(key_hash) do
    <<id::signed-64, _rest::binary>> = key_hash
    Repo.query!("SELECT pg_advisory_xact_lock($1)", [id], log: false)
  end

  # The longest wait of the three rules, in whole seconds (at least 1), or `nil` when none applies.
  defp wait_seconds(address_key, place_key, now) do
    config = config()
    window_start = DateTime.add(now, -@window_seconds, :second)
    resend_after = resend_after_seconds()

    [
      window_wait(address_key, Keyword.get(config, :per_address_per_hour, 5), window_start, now),
      window_wait(place_key, Keyword.get(config, :per_place_per_hour, 20), window_start, now),
      resend_wait(address_key, resend_after, now)
    ]
    |> Enum.reject(&is_nil/1)
    |> case do
      [] -> nil
      waits -> max(Enum.max(waits), 1)
    end
  end

  # With `limit` accepted requests in the last hour, the next one waits for the oldest of them to
  # age out.
  defp window_wait(key_hash, limit, window_start, now) do
    recent =
      Repo.all(
        from(r in EmailSignInRequest,
          where: r.key_hash == ^key_hash and r.inserted_at > ^window_start,
          order_by: [desc: r.inserted_at],
          limit: ^limit,
          select: r.inserted_at
        ),
        log: false
      )

    if length(recent) >= limit do
      recent |> List.last() |> DateTime.add(@window_seconds, :second) |> DateTime.diff(now)
    end
  end

  defp resend_wait(key_hash, resend_after, now) do
    latest =
      Repo.one(
        from(r in EmailSignInRequest,
          where: r.key_hash == ^key_hash and r.kind == :address,
          select: max(r.inserted_at)
        ),
        log: false
      )

    with %DateTime{} <- latest,
         wait when wait > 0 <- DateTime.diff(DateTime.add(latest, resend_after, :second), now) do
      wait
    else
      _ -> nil
    end
  end

  @doc """
  The wait of a refusal as the unit and count the message shows: seconds when under a minute,
  otherwise minutes rounded up (never 0).
  """
  @spec wait_text_parts(pos_integer()) :: {:minutes | :seconds, pos_integer()}
  def wait_text_parts(seconds) when is_integer(seconds) and seconds < 60,
    do: {:seconds, max(seconds, 1)}

  def wait_text_parts(seconds) when is_integer(seconds), do: {:minutes, ceil_div(seconds, 60)}

  defp ceil_div(a, b), do: div(a + b - 1, b)

  @doc """
  Deletes request records older than one hour and links past `expires_at`; returns the counts.
  """
  @spec prune(DateTime.t()) :: {non_neg_integer(), non_neg_integer()}
  def prune(%DateTime{} = now) do
    window_start = DateTime.add(now, -@window_seconds, :second)

    {links, _} =
      Repo.delete_all(from(l in EmailSignInLink, where: l.expires_at <= ^now), log: false)

    {requests, _} =
      Repo.delete_all(from(r in EmailSignInRequest, where: r.inserted_at <= ^window_start),
        log: false
      )

    {links, requests}
  end

  @doc """
  Erases what the sign-in links keep about `address`: its link row and its `address` limit records
  (FR-029). `address` is normalized first; an invalid one erases nothing. Place records hold no
  address and expire by themselves. Run inside the transaction of the account deletion.
  """
  @spec erase_for_address(term()) :: :ok
  def erase_for_address(address) do
    with {:ok, email} <- EmailAddress.normalize(address) do
      key = key_hash(:address, email)
      Repo.delete_all(from(l in EmailSignInLink, where: l.email == ^email), log: false)

      Repo.delete_all(
        from(r in EmailSignInRequest, where: r.kind == :address and r.key_hash == ^key),
        log: false
      )
    end

    :ok
  end

  # The stored key of a limit: `HMAC-SHA256(limiter_key, kind <> ":" <> value)`, where `limiter_key`
  # is derived from `secret_key_base`. Reversing it needs the server secret, yet the same call finds
  # the rows of one address again (erasure on account deletion, FR-029). Not part of the web API.
  @doc false
  @spec key_hash(:address | :place, String.t()) :: binary()
  def key_hash(kind, value) when kind in [:address, :place] and is_binary(value) do
    :crypto.mac(:hmac, :sha256, limiter_key(), Atom.to_string(kind) <> ":" <> value)
  end

  defp limiter_key do
    FretmonkWeb.Endpoint.config(:secret_key_base)
    |> Plug.Crypto.KeyGenerator.generate(@limiter_salt, length: 32)
  end

  defp config, do: Application.get_env(:fretmonk, __MODULE__, [])

  @doc """
  Reads a live link without using it: its purpose, its address, the account an add link was asked
  by, its saved destination and the device it was asked from.
  """
  @spec peek(term()) ::
          {:ok,
           %{
             purpose: :sign_in | :add_method,
             email: String.t(),
             user_id: binary() | nil,
             return_to: String.t() | nil,
             device_hash: binary() | nil
           }}
          | :error
  def peek(token) when is_binary(token) do
    hash = hash_token(token)
    now = Clock.utc_now()

    query =
      from l in EmailSignInLink,
        where: l.token_hash == ^hash and l.expires_at > ^now,
        select: %{
          purpose: l.purpose,
          email: l.email,
          user_id: l.user_id,
          return_to: l.return_to,
          device_hash: l.device_hash
        }

    case Repo.one(query, log: false) do
      nil -> :error
      link -> {:ok, %{link | return_to: ReturnTo.sanitize(link.return_to)}}
    end
  end

  def peek(_token), do: :error

  @doc """
  Uses a link: deletes its row and resolves the account of its address (research R-06).

  Only `:sign_in` links are used here: the token of an `:add_method` link answers `:expired`.
  Two uses of one token at once yield one non-`:expired` answer.
  """
  @spec consume(term(), String.t() | nil) ::
          {:signed_in, User.t(), String.t() | nil}
          | {:created, User.t(), String.t() | nil}
          | {:google_account, String.t() | nil, Ecto.UUID.t()}
          | :expired
          | {:error, :account_error}
  def consume(token, locale) when is_binary(token) do
    hash = hash_token(token)
    now = Clock.utc_now()

    result =
      Repo.transaction(fn ->
        query =
          from l in EmailSignInLink,
            where: l.token_hash == ^hash and l.expires_at > ^now and l.purpose == :sign_in

        case Repo.delete_all(select(query, [l], l), log: false) do
          {1, [link]} -> resolve(link, locale, now)
          {0, _} -> :expired
        end
      end)

    case result do
      {:ok, {:created, user, _return_to} = answer} ->
        # Counted outside the transaction, once, by the call that inserted the account (029).
        Metrics.record(user.id, :account_created, DateTime.to_date(now))
        answer

      {:ok, answer} ->
        answer

      {:error, _reason} ->
        {:error, :account_error}
    end
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error, Ecto.ConstraintError] ->
      {:error, :account_error}
  end

  def consume(_token, _locale), do: :expired

  @doc """
  Uses an `:add_method` link for the signed-in account (spec 067, research R-06).

  The row is deleted only when the token, its expiry, its purpose and `user_id = scope.user.id` all
  match; the method is added in the same transaction. A live link of another account (or of a
  `:sign_in` purpose) answers `:wrong_account` and is left as it was. The link is used up by every
  answer of `add_email/2`, refusals included.
  """
  @spec consume_addition(term(), Scope.t()) ::
          {:ok, SignInMethod.t()}
          | {:error, :already_connected | :taken | :taken_google | :failed}
          | :expired
          | :wrong_account
  def consume_addition(token, %Scope{user: %User{id: user_id}}) when is_binary(token) do
    hash = hash_token(token)
    now = Clock.utc_now()

    SignInMethods.guard(fn ->
      result =
        Repo.transaction(fn ->
          query =
            from l in EmailSignInLink,
              where:
                l.token_hash == ^hash and l.expires_at > ^now and l.purpose == :add_method and
                  l.user_id == ^user_id

          case Repo.delete_all(select(query, [l], l), log: false) do
            {1, [link]} -> add_or_refuse(link, user_id)
            {0, _} -> live_link_answer(hash, now)
          end
        end)

      case result do
        {:ok, answer} -> answer
        {:error, _reason} -> {:error, :failed}
      end
    end)
  end

  def consume_addition(_token, _scope), do: :expired

  # The link is gone for the use that deleted it, so a refusal of `add_email/2` keeps the deletion
  # (the link is used up) and answers the reason; `{:error, :failed}` rolls everything back.
  defp add_or_refuse(%EmailSignInLink{email: address}, user_id) do
    case SignInMethods.add_email(user_id, address) do
      {:ok, _method} = ok -> ok
      {:error, :failed} -> Repo.rollback(:failed)
      {:error, _reason} = refusal -> refusal
    end
  end

  # No row matched for this account: a live link of another account or purpose is `:wrong_account`
  # and stays unused; anything else is dead.
  defp live_link_answer(hash, now) do
    live? =
      Repo.exists?(
        from(l in EmailSignInLink, where: l.token_hash == ^hash and l.expires_at > ^now),
        log: false
      )

    if live?, do: :wrong_account, else: :expired
  end

  # The email method of any account wins (FR-024, spec 067 R-04); an address held as the stored
  # Google email of an account that still has its Google method creates nothing and signs nobody in
  # (066 FR-021), and the answer carries that account's id for the connect proof; an address with no
  # holder gets an account (066 FR-019).
  defp resolve(%EmailSignInLink{} = link, locale, now) do
    return_to = ReturnTo.sanitize(link.return_to)

    case holders(link.email) do
      {%User{} = user, _google} ->
        {:signed_in, touch(user, now), return_to}

      {nil, holder_id} when is_binary(holder_id) ->
        {:google_account, return_to, holder_id}

      {nil, nil} ->
        # Held to the end of the transaction: the check of the holders and the insert of the
        # account are one step against a concurrent creation or connection of the same address.
        lock(key_hash(:address, link.email))

        case holders(link.email) do
          {%User{} = user, _google} -> {:signed_in, touch(user, now), return_to}
          {nil, holder_id} when is_binary(holder_id) -> {:google_account, return_to, holder_id}
          {nil, nil} -> create_account(link, locale, now, return_to)
        end
    end
  end

  # `{email_account, google_holder_id}`: the account whose email method is `address`, else the id
  # of an account whose Google method has `address` as its stored email, trimmed and lower-cased
  # with no `+` or dot folding (served by `user_sign_in_methods_google_email_lower_index`).
  defp holders(address) do
    email_holder =
      Repo.one(
        from(u in User,
          join: m in SignInMethod,
          on: m.user_id == u.id and m.kind == :email and m.identifier == ^address,
          select: u
        ),
        log: false
      )

    google_holder =
      if is_nil(email_holder) do
        Repo.one(
          from(m in SignInMethod,
            where: m.kind == :google and fragment("lower(btrim(?))", m.email) == ^address,
            select: m.user_id,
            limit: 1
          ),
          log: false
        )
      end

    {email_holder, google_holder}
  end

  # `on_conflict: :nothing` makes a racing first sign-in of the same address yield one account. The
  # method is re-read by its identity: the account is ours when the method carries the user id
  # generated here, otherwise the winner's account is signed in (FR-022).
  defp create_account(link, locale, now, return_to) do
    id = Ecto.UUID.generate()

    changeset =
      User.email_account_changeset(%User{id: id, inserted_at: now}, %{
        address: link.email,
        locale: account_locale(locale, link.locale),
        now: now
      })

    with {:ok, user} <- Repo.insert(changeset, log: false),
         {:ok, _method} <- insert_email_method(user, link.email, now) do
      case Repo.get_by!(SignInMethod, [kind: :email, identifier: link.email], log: false) do
        %SignInMethod{user_id: ^id} ->
          # In the creation transaction: the account never exists without its trial (FR-010).
          Trials.grant_at_sign_up!(user, now)
          {:created, user, return_to}

        %SignInMethod{user_id: winner_id} ->
          # Lost the race: undo this account and sign the winner in.
          Repo.delete!(user, log: false)
          {:signed_in, touch(Repo.get!(User, winner_id, log: false), now), return_to}
      end
    else
      {:error, _changeset} -> Repo.rollback(:account_error)
    end
  end

  defp insert_email_method(user, address, now) do
    Repo.insert(
      %SignInMethod{
        user_id: user.id,
        kind: :email,
        identifier: address,
        email: address,
        inserted_at: now,
        updated_at: now
      },
      on_conflict: :nothing,
      conflict_target: [:kind, :identifier],
      log: false
    )
  end

  defp account_locale(detected, requested) do
    cond do
      Languages.supported?(detected) -> detected
      Languages.supported?(requested) -> requested
      true -> Languages.default()
    end
  end

  defp touch(user, now) do
    user
    |> Ecto.Changeset.change(last_access_at: now)
    |> Repo.update!(log: false)
  end

  @doc "A new raw token: 32 random bytes, URL-safe Base64 without padding."
  @spec new_token() :: String.t()
  def new_token, do: 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

  @doc "The stored form of a token: its SHA-256."
  @spec hash_token(String.t()) :: binary()
  def hash_token(token) when is_binary(token), do: :crypto.hash(:sha256, token)

  defp locale(code), do: if(Languages.supported?(code), do: code, else: Languages.default())

  @doc "The seconds a person waits before asking again for the same address (the 60-second rule)."
  @spec resend_after_seconds() :: pos_integer()
  def resend_after_seconds, do: to_seconds(Keyword.get(config(), :resend_after, {60, :second}))

  defp ttl_seconds, do: to_seconds(Keyword.get(config(), :link_ttl, {15, :minute}))

  defp to_seconds({n, :minute}), do: n * 60
  defp to_seconds({n, :second}), do: n
end
