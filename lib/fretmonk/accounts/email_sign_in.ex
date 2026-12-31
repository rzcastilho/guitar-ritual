defmodule Fretmonk.Accounts.EmailSignIn do
  @moduledoc """
  Sign-in links sent by email (spec 066; contracts/contexts.md, research R-02, R-03, R-06).

  There is at most one live link per address: a row of `email_sign_in_links`. A request replaces
  the row, so every older token stops matching. The raw token is made by the delivery job and only
  its SHA-256 is stored. Using a link deletes the row in the statement that finds it, so "used",
  "replaced", "expired" and "unknown" are the same answer (no live row).
  """
  import Ecto.Query

  alias Fretmonk.Accounts.{EmailAddress, EmailSignInLink, EmailSignInRequest, User}
  alias Fretmonk.Accounts.Workers.DeliverSignInLink
  alias Fretmonk.{Clock, Languages, Metrics, Repo}
  alias FretmonkWeb.ReturnTo

  @limiter_salt "email sign-in limits"
  @window_seconds 3600

  @type request_opts :: [
          return_to: String.t() | nil,
          locale: String.t(),
          place: String.t(),
          device_hash: binary()
        ]

  @doc """
  Asks for a link for `address`.

  Writes nothing unless it returns `{:ok, :queued}`: the link row (replacing the address's older
  one), the two request records of the limits and the delivery job go in one transaction. The job
  args hold only the link id. A refused request writes nothing, so a refused person is not locked
  out for longer (research R-07).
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

      row = %EmailSignInLink{
        id: Ecto.UUID.generate(),
        email: email,
        token_hash: nil,
        device_hash: Keyword.fetch!(opts, :device_hash),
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

  defp queue(row, address_key, place_key, now) do
    link =
      Repo.insert!(row,
        on_conflict:
          {:replace,
           [:id, :token_hash, :device_hash, :return_to, :locale, :inserted_at, :expires_at]},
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
  Reads a live link without using it: its saved destination and the device it was asked from.
  """
  @spec peek(term()) :: {:ok, %{return_to: String.t() | nil, device_hash: binary()}} | :error
  def peek(token) when is_binary(token) do
    hash = hash_token(token)
    now = Clock.utc_now()

    query =
      from l in EmailSignInLink,
        where: l.token_hash == ^hash and l.expires_at > ^now,
        select: %{return_to: l.return_to, device_hash: l.device_hash}

    case Repo.one(query, log: false) do
      nil -> :error
      link -> {:ok, %{link | return_to: ReturnTo.sanitize(link.return_to)}}
    end
  end

  def peek(_token), do: :error

  @doc """
  Uses a link: deletes its row and resolves the account of its address (research R-06).

  Two uses of one token at once yield one non-`:expired` answer.
  """
  @spec consume(term(), String.t() | nil) ::
          {:signed_in, User.t(), String.t() | nil}
          | {:created, User.t(), String.t() | nil}
          | {:google_account, String.t() | nil}
          | :expired
          | {:error, :account_error}
  def consume(token, locale) when is_binary(token) do
    hash = hash_token(token)
    now = Clock.utc_now()

    result =
      Repo.transaction(fn ->
        query = from l in EmailSignInLink, where: l.token_hash == ^hash and l.expires_at > ^now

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

  # An existing email account signs in (FR-020); an address held only by a Google account creates
  # nothing and signs nobody in (FR-021); an address with no account gets one (FR-019).
  defp resolve(%EmailSignInLink{} = link, locale, now) do
    return_to = ReturnTo.sanitize(link.return_to)

    case Repo.get_by(User, [provider: :email, provider_uid: link.email], log: false) do
      %User{} = user ->
        {:signed_in, touch(user, now), return_to}

      nil ->
        if google_account?(link.email),
          do: {:google_account, return_to},
          else: create_account(link, locale, now, return_to)
    end
  end

  # Matches the stored Google email trimmed and lower-cased, with no `+` or dot folding; served by
  # `users_google_email_lower_index`.
  defp google_account?(address) do
    Repo.exists?(
      from(u in User,
        where: u.provider == :google and fragment("lower(btrim(?))", u.email) == ^address
      ),
      log: false
    )
  end

  # `on_conflict: :nothing` makes a racing first sign-in of the same address yield one row. The
  # row is re-read by its identity: it is ours when it carries the id generated here, otherwise
  # the winner's row is signed in (FR-022).
  defp create_account(link, locale, now, return_to) do
    id = Ecto.UUID.generate()

    changeset =
      User.email_account_changeset(%User{id: id, inserted_at: now}, %{
        address: link.email,
        locale: account_locale(locale, link.locale),
        now: now
      })

    case Repo.insert(changeset,
           on_conflict: :nothing,
           conflict_target: [:provider, :provider_uid],
           log: false
         ) do
      {:ok, _user} ->
        case Repo.get_by!(User, [provider: :email, provider_uid: link.email], log: false) do
          %User{id: ^id} = user -> {:created, user, return_to}
          %User{} = user -> {:signed_in, touch(user, now), return_to}
        end

      {:error, _changeset} ->
        Repo.rollback(:account_error)
    end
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
