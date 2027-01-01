defmodule Fretmonk.Billing.Trials do
  @moduledoc """
  The 14-day Pro trial (spec 072; contracts/trial-api.md): the reads and the one grant every
  story shares. One trial per account, structurally: `trials.user_id` is the primary key.

  Every read takes the owner from the scope, never from a parameter. Nothing here changes the
  tier; `Fretmonk.Billing.Tier` does.
  """
  import Ecto.Query, only: [from: 2, dynamic: 2]

  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Billing.{Payment, ProEntitlement, Sales, SalesState, Subscription, Trial}
  alias Fretmonk.{Clock, Entitlements, Repo}

  @day 86_400

  @doc "The account's own trial, or `nil`."
  @spec get(Scope.t() | nil) :: Trial.t() | nil
  def get(%Scope{user: %{id: user_id}}), do: Repo.get(Trial, user_id)
  def get(_scope), do: nil

  @doc """
  Gives a `running` trial to every account that has none and no billing history (no row in
  `pro_entitlements`, `subscriptions` or `payments`) in one `INSERT … SELECT … ON CONFLICT
  (user_id) DO NOTHING` (R-03 step 5), and returns how many were inserted. A second call inserts
  nothing, so no start date ever changes (SC-002).

  Options: `:origin` (`:at_opening`, the default, starts at `:now`; `:at_sign_up` starts at the
  account's creation instant), `:now` (default `Clock.utc_now/0`) and `:since` (only accounts
  created at or after it).
  """
  @spec grant_missing(keyword()) :: non_neg_integer()
  def grant_missing(opts \\ []) do
    origin = Keyword.get(opts, :origin, :at_opening)
    now = Keyword.get_lazy(opts, :now, &Clock.utc_now/0)
    since = Keyword.get(opts, :since)
    seconds = Entitlements.trial_days() * @day

    query =
      case origin do
        :at_opening ->
          from u in without_trial_or_history(since),
            select: %{
              user_id: u.id,
              origin: "at_opening",
              starts_at: type(^now, :utc_datetime),
              ends_at: type(^DateTime.add(now, seconds, :second), :utc_datetime),
              state: "running",
              inserted_at: type(^now, :utc_datetime),
              updated_at: type(^now, :utc_datetime)
            }

        :at_sign_up ->
          from u in without_trial_or_history(since),
            select: %{
              user_id: u.id,
              origin: "at_sign_up",
              starts_at: u.inserted_at,
              ends_at: datetime_add(u.inserted_at, ^seconds, "second"),
              state: "running",
              inserted_at: type(^now, :utc_datetime),
              updated_at: type(^now, :utc_datetime)
            }
      end

    {count, _} =
      Repo.insert_all(Trial, query, on_conflict: :nothing, conflict_target: [:user_id])

    count
  end

  @doc """
  The trial of a new account, inside its account-creation transaction (FR-010): reads
  `sales_state` `FOR SHARE`, so a sign-up and the opening action never both miss the account
  (R-03), and when sales are open inserts a `running` trial with origin `at_sign_up` that starts
  at `now`. Returns `:granted`, `:closed` or `:exists`. Never called by sign-in method linking.
  """
  @spec grant_at_sign_up!(User.t() | Ecto.UUID.t(), DateTime.t()) :: :granted | :closed | :exists
  def grant_at_sign_up!(user, now \\ Clock.utc_now())
  def grant_at_sign_up!(%{id: user_id}, now), do: grant_at_sign_up!(user_id, now)

  def grant_at_sign_up!(user_id, %DateTime{} = now) when is_binary(user_id) do
    stored_open =
      Repo.one(from s in SalesState, where: s.id == 1, select: s.open, lock: "FOR SHARE") == true

    if stored_open and Sales.openable?() do
      starts_at = DateTime.truncate(now, :second)

      row = %{
        user_id: user_id,
        origin: :at_sign_up,
        starts_at: starts_at,
        ends_at: DateTime.add(starts_at, Entitlements.trial_days() * @day, :second),
        state: :running,
        inserted_at: starts_at,
        updated_at: starts_at
      }

      case Repo.insert_all(Trial, [row], on_conflict: :nothing, conflict_target: [:user_id]) do
        {1, _} -> :granted
        {0, _} -> :exists
      end
    else
      :closed
    end
  end

  @doc """
  What the account menu shows: `nil` unless sales are open and the trial is `running`, else
  `%{days_left: pos_integer, ends_at: DateTime.t(), show_end_date?: boolean}` (the end date in
  the last three days).
  """
  @spec menu_line(Scope.t() | nil, DateTime.t()) ::
          %{days_left: pos_integer(), ends_at: DateTime.t(), show_end_date?: boolean()} | nil
  def menu_line(scope, now \\ Clock.utc_now()) do
    with %Trial{state: :running, ends_at: ends_at} <- get(scope),
         true <- Sales.open?(),
         days when days > 0 <- days_left(ends_at, now) do
      %{days_left: days, ends_at: ends_at, show_end_date?: days <= 3}
    else
      _ -> nil
    end
  end

  @doc "The plans-page sentence data: `%{ends_at: DateTime.t()}` for a running trial while sales are open, else `nil`."
  @spec plans_note(Scope.t() | nil) :: %{ends_at: DateTime.t()} | nil
  def plans_note(scope) do
    with %Trial{state: :running, ends_at: ends_at} <- get(scope),
         true <- Sales.open?() do
      %{ends_at: ends_at}
    else
      _ -> nil
    end
  end

  @doc """
  The on-screen announcement of the opening (FR-024): `%{ends_at: DateTime.t()}` while sales are
  open, the trial is `running`, the announcement was queued and not yet dismissed, else `nil`. It
  shows whether or not the email went out, and never outlives the trial it announces.
  """
  @spec announcement(Scope.t() | nil) :: %{ends_at: DateTime.t()} | nil
  def announcement(scope) do
    with %Trial{state: :running, announced_at: %DateTime{}, notice_dismissed_at: nil} = trial <-
           get(scope),
         true <- Sales.open?() do
      %{ends_at: trial.ends_at}
    else
      _ -> nil
    end
  end

  @doc "Dismisses the announcement for good; the first dismissal instant stays. Always `:ok`."
  @spec dismiss_announcement(Scope.t() | nil) :: :ok
  def dismiss_announcement(%Scope{user: %{id: user_id}}) do
    now = Clock.utc_now()

    Repo.update_all(
      from(t in Trial, where: t.user_id == ^user_id and is_nil(t.notice_dismissed_at)),
      set: [notice_dismissed_at: now, updated_at: now]
    )

    :ok
  end

  def dismiss_announcement(_scope), do: :ok

  @doc """
  Records an applied payment on the account's trial (US4, R-11), in the payment's transaction:
  a `running` trial becomes `converted` with `converted_at` = `paid_at`, and an `ended` one
  does too when `paid_at` is no later than `ends_at` plus `Entitlements.conversion_window_days/0`.
  Any other trial (`paused`, `converted`, ended past the window) and a missing one stay as they
  are. The trial's days are never added to `paid_until`; `Tier.desired/2` keeps a `converted`
  trial on Pro until its own `ends_at`. Returns `:converted` or `:unchanged`; the caller
  broadcasts after its commit.
  """
  @spec record_payment!(Ecto.UUID.t(), DateTime.t()) :: :converted | :unchanged
  def record_payment!(user_id, %DateTime{} = paid_at) when is_binary(user_id) do
    paid_at = DateTime.truncate(paid_at, :second)

    case Repo.one(from t in Trial, where: t.user_id == ^user_id, lock: "FOR UPDATE") do
      %Trial{state: :running} = trial ->
        convert!(trial, paid_at)

      %Trial{state: :ended, ends_at: ends_at} = trial ->
        window_end = DateTime.add(ends_at, Entitlements.conversion_window_days() * @day, :second)

        if DateTime.compare(paid_at, window_end) == :gt,
          do: :unchanged,
          else: convert!(trial, paid_at)

      _other ->
        :unchanged
    end
  end

  defp convert!(trial, paid_at) do
    trial |> Ecto.Changeset.change(state: :converted, converted_at: paid_at) |> Repo.update!()
    :converted
  end

  @doc """
  What the data export carries of the account's trial (data-model § 7): `origin`, `starts_at`,
  `ends_at`, `state` and `converted_at`, or `nil` when the account has none. The email markers
  and the dismissal instant are operational and stay out. The state is the atom; the export
  turns it into the word of the account's language.
  """
  @spec export(User.t()) ::
          %{
            origin: atom(),
            starts_at: DateTime.t(),
            ends_at: DateTime.t(),
            state: atom(),
            converted_at: DateTime.t() | nil
          }
          | nil
  def export(%User{id: user_id}) do
    case Repo.get(Trial, user_id) do
      nil -> nil
      trial -> Map.take(trial, [:origin, :starts_at, :ends_at, :state, :converted_at])
    end
  end

  @doc """
  Whole days left, rounded up: `ceil((ends_at - now) / 86 400)`, never below 0. Takes a trial or
  its `ends_at`.
  """
  @spec days_left(Trial.t() | DateTime.t(), DateTime.t()) :: non_neg_integer()
  def days_left(trial_or_ends_at, now \\ Clock.utc_now())
  def days_left(%Trial{ends_at: ends_at}, now), do: days_left(ends_at, now)

  def days_left(%DateTime{} = ends_at, %DateTime{} = now) do
    seconds = DateTime.diff(ends_at, now, :second)
    max(0, -Integer.floor_div(-seconds, @day))
  end

  defp without_trial_or_history(since) do
    no_trial = not_exists(from t in Trial, where: t.user_id == parent_as(:user).id)
    no_entitlement = not_exists(from e in ProEntitlement, where: e.user_id == parent_as(:user).id)
    no_subscription = not_exists(from s in Subscription, where: s.user_id == parent_as(:user).id)
    no_payment = not_exists(from p in Payment, where: p.user_id == parent_as(:user).id)

    created = if since, do: dynamic([user: u], u.inserted_at >= ^since), else: true

    from u in User,
      as: :user,
      where: ^no_trial,
      where: ^no_entitlement,
      where: ^no_subscription,
      where: ^no_payment,
      where: ^created
  end

  defp not_exists(subquery), do: dynamic([], not exists(subquery))
end
