defmodule Fretmonk.Billing.Workers.TrialSweep do
  @moduledoc """
  Each minute, while sales are open, does the time-driven work of the trial (spec 072, R-06):

  1. **grant missing**: an account created while open but without a trial (a crash between its
     sign-up steps) gets one, origin `at_sign_up`;
  2. **ending email**: a `running` trial with `ends_at - trial_notice_hours <= now < ends_at` and no
     notice yet is marked (`ending_email_at`, `ending_email_state: :pending`) and one
     `DeliverTrialEmail` of kind `ending_soon` is enqueued; after a reopen with less time left the
     notice goes at once;
  3. **end**: a `running` trial with `ends_at <= now` becomes `ended` and the tier follows
     `Fretmonk.Billing.Tier` (Free unless a payment or a grace covers the account). Nothing is
     deleted; the 068 Free rules apply as for any Free account.

  Every pass is idempotent, so a repeated or overlapping run changes nothing twice. While sales are
  closed trials are paused and nothing here runs. The optional `"now"` arg (ISO 8601) is for the
  tests and the test-support route.
  """
  use Oban.Worker, queue: :billing, max_attempts: 3, unique: [period: 60]

  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Billing.{Sales, Tier, Trial, Trials}
  alias Fretmonk.Billing.Workers.DeliverTrialEmail
  alias Fretmonk.{Clock, Entitlements, Repo}

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    if Sales.open?(), do: sweep(now(args))
    :ok
  end

  @doc "Runs the three passes at `now`; returns the number of notices queued and trials ended."
  @spec sweep(DateTime.t()) :: %{
          granted: non_neg_integer(),
          noticed: non_neg_integer(),
          ended: non_neg_integer()
        }
  def sweep(now) do
    granted = Trials.grant_missing(origin: :at_sign_up, now: now)
    noticed = enqueue_ending_emails(now)
    ended = end_trials(now)
    %{granted: granted, noticed: noticed, ended: ended}
  end

  defp now(%{"now" => iso}) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, at, _offset} -> DateTime.truncate(at, :second)
      _invalid -> Clock.utc_now()
    end
  end

  defp now(_args), do: Clock.utc_now()

  defp enqueue_ending_emails(now) do
    window_start = DateTime.add(now, Entitlements.trial_notice_hours() * 3600, :second)

    {:ok, count} =
      Repo.transaction(fn ->
        ids =
          Repo.all(
            from t in Trial,
              where:
                t.state == :running and is_nil(t.ending_email_at) and t.ends_at > ^now and
                  t.ends_at <= ^window_start,
              select: t.user_id,
              lock: "FOR UPDATE SKIP LOCKED"
          )

        Repo.update_all(from(t in Trial, where: t.user_id in ^ids),
          set: [ending_email_at: now, ending_email_state: :pending, updated_at: now]
        )

        ids
        |> Enum.map(
          &DeliverTrialEmail.new(%{user_id: &1, kind: "ending_soon", first_attempt_at: now})
        )
        |> Oban.insert_all()

        length(ids)
      end)

    count
  end

  defp end_trials(now) do
    ids =
      Repo.all(
        from t in Trial, where: t.state == :running and t.ends_at <= ^now, select: t.user_id
      )

    Enum.count(ids, fn user_id ->
      {:ok, {ended?, changes}} = Repo.transaction(fn -> end_trial!(user_id, now) end)
      Tier.broadcast(changes)
      ended?
    end)
  end

  # One account at a time, so a trial that a payment converted meanwhile is left alone. Returns
  # `{ended?, tier_changes}`; the broadcast waits for the commit.
  defp end_trial!(user_id, now) do
    case Repo.one(
           from t in Trial,
             where: t.user_id == ^user_id and t.state == :running and t.ends_at <= ^now,
             lock: "FOR UPDATE"
         ) do
      nil ->
        {false, []}

      trial ->
        trial |> Ecto.Changeset.change(state: :ended) |> Repo.update!()

        case Tier.apply_in_transaction!(user_id, now) do
          {tier, true} -> {true, [{user_id, tier}]}
          {_tier, false} -> {true, []}
        end
    end
  end
end
