defmodule Fretmonk.Billing.Launch do
  @moduledoc """
  The team's opening and closing of sales (spec 072, contracts/launch-action.md).

  `open/1` is the only code that turns the stored sales switch on. It is run by the team outside
  the product (`Fretmonk.Release.open_sales/1`, `mix sales.open`); no route, LiveView or socket
  reaches it (FR-001). It refuses, naming every missing item and writing nothing, or in one
  transaction locks `sales_state`, opens the switch, records the opening, resumes paused trials,
  gives every account without a trial and without billing history a 14-day trial and recomputes
  every stored tier; after the commit it queues one announcement email per trial not yet
  announced. Running it again changes no start date and sends nothing twice, and completes
  whatever an interrupted run left undone (FR-005).

  `close/1` is the symmetric action: running trials are paused with their days left and every
  account is Pro again (FR-032).
  """
  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Sales, SalesOpening, SalesState, Tier, Trial, Trials}
  alias Fretmonk.Billing.Workers.DeliverTrialEmail
  alias Fretmonk.{Clock, Entitlements, Repo}

  @batch 1_000

  @type missing ::
          :prices
          | :seller_name
          | :cancel_in_product
          | :terms_statement
          | :test_purchase_statement

  @type open_result ::
          {:opened,
           %{
             at: DateTime.t(),
             kind: :open | :reopen,
             trials_granted: non_neg_integer(),
             trials_resumed: non_neg_integer(),
             announcements_enqueued: non_neg_integer()
           }}
          | {:already_open,
             %{
               since: DateTime.t() | nil,
               trials_granted: non_neg_integer(),
               announcements_enqueued: non_neg_integer()
             }}
          | {:refused, [missing()]}

  @type close_result ::
          {:closed, %{at: DateTime.t(), trials_paused: non_neg_integer()}}
          | {:already_closed, %{}}

  @doc """
  Opens sales. Options: `:by` (non-blank name of who runs it), `:terms_published` and
  `:test_purchase_passed` (both must be `true`: the team's statements), `:now`.
  """
  @spec open(keyword()) :: open_result()
  def open(opts) do
    now = now(opts)

    case missing(opts) do
      [] -> do_open(Keyword.fetch!(opts, :by), now)
      missing -> {:refused, missing}
    end
  end

  @doc "Closes sales again: running trials pause, every account is Pro. Option: `:by`, `:now`."
  @spec close(keyword()) :: close_result()
  def close(opts) do
    now = now(opts)
    by = opts |> Keyword.get(:by) |> name_or("mix")

    {:ok, result} =
      Repo.transaction(fn ->
        ensure_state_row!()

        if stored_open?(lock: true) do
          Sales.put(false, by)

          paused = pause_running_trials(now)
          changes = Tier.reconcile_all!(now)
          record!(:close, now, by, %{trials_paused: paused}, false)
          {{:closed, %{at: now, trials_paused: paused}}, changes}
        else
          {{:already_closed, %{}}, []}
        end
      end)

    {reply, changes} = result
    Tier.broadcast(changes)
    reply
  end

  @doc """
  What `mix sales.status` prints: whether sales are open, `first_opened_at`, the trials per state
  and the announcement and ending emails per state.
  """
  @spec status() :: map()
  def status do
    state = Repo.get(SalesState, 1)

    %{
      open: state != nil and state.open,
      first_opened_at: state && state.first_opened_at,
      trials: counts(from(t in Trial, group_by: t.state, select: {t.state, count()})),
      announcement_emails:
        counts(
          from(t in Trial,
            where: not is_nil(t.announcement_email_state),
            group_by: t.announcement_email_state,
            select: {t.announcement_email_state, count()}
          )
        ),
      ending_emails:
        counts(
          from(t in Trial,
            where: not is_nil(t.ending_email_state),
            group_by: t.ending_email_state,
            select: {t.ending_email_state, count()}
          )
        )
    }
  end

  # --- open --------------------------------------------------------------------------------

  defp do_open(by, now) do
    {:ok, {result, changes}} =
      Repo.transaction(fn ->
        ensure_state_row!()

        case Repo.one(from s in SalesState, where: s.id == 1, lock: "FOR UPDATE") do
          %SalesState{open: true, first_opened_at: since} ->
            # Already open: change nothing that was done, complete what is missing (FR-005).
            granted = Trials.grant_missing(origin: :at_sign_up, now: now)
            {{:already_open, %{since: since, trials_granted: granted}}, []}

          %SalesState{first_opened_at: first} ->
            kind = if first, do: :reopen, else: :open
            Sales.put(true, by)

            Repo.update_all(
              from(s in SalesState, where: s.id == 1 and is_nil(s.first_opened_at)),
              set: [first_opened_at: now]
            )

            resumed = resume_paused_trials(now)
            granted = Trials.grant_missing(origin: :at_opening, now: now)
            changes = Tier.reconcile_all!(now)

            record!(
              kind,
              now,
              by,
              %{trials_granted: granted, trials_resumed: resumed},
              true
            )

            {{:opened, %{at: now, kind: kind, trials_granted: granted, trials_resumed: resumed}},
             changes}
        end
      end)

    Tier.broadcast(changes)
    enqueued = enqueue_announcements(now)

    {tag, info} = result
    if tag == :opened and enqueued > 0, do: add_announcements(by, now, enqueued)
    {tag, Map.put(info, :announcements_enqueued, enqueued)}
  end

  # The opening row carries the count the second step found, written once the step is done.
  defp add_announcements(by, now, enqueued) do
    Repo.update_all(
      from(o in SalesOpening,
        where: o.run_by == ^by and o.at == ^now and o.kind in [:open, :reopen]
      ),
      inc: [announcements_enqueued: enqueued]
    )
  end

  defp missing(opts) do
    by = Keyword.get(opts, :by)

    [
      {:prices, Entitlements.prices_set?()},
      {:seller_name, seller_named?()},
      {:cancel_in_product, Billing.cancel_in_product?()},
      {:terms_statement, Keyword.get(opts, :terms_published) == true and named?(by)},
      {:test_purchase_statement, Keyword.get(opts, :test_purchase_passed) == true}
    ]
    |> Enum.reject(fn {_item, ok?} -> ok? end)
    |> Enum.map(&elem(&1, 0))
  end

  defp seller_named?, do: named?(Entitlements.seller().name)

  defp named?(name), do: is_binary(name) and String.trim(name) != ""

  defp name_or(name, default), do: if(named?(name), do: name, else: default)

  defp now(opts) do
    opts |> Keyword.get_lazy(:now, &Clock.utc_now/0) |> DateTime.truncate(:second)
  end

  defp ensure_state_row! do
    Repo.insert!(
      %SalesState{id: 1, open: false, changed_at: Clock.utc_now(), changed_by: "mix"},
      on_conflict: :nothing,
      conflict_target: :id
    )
  end

  defp stored_open?(lock: true) do
    Repo.one(from s in SalesState, where: s.id == 1, select: s.open, lock: "FOR UPDATE") == true
  end

  defp record!(kind, now, by, counts, statements?) do
    Repo.insert!(
      struct!(
        %SalesOpening{
          kind: kind,
          at: now,
          run_by: by,
          terms_published_statement: statements?,
          test_purchase_statement: statements?,
          trials_granted: 0,
          trials_resumed: 0,
          trials_paused: 0,
          announcements_enqueued: 0
        },
        counts
      )
    )
  end

  # `ends_at = now + remaining_seconds`, so the days left are those of the closing (FR-032).
  defp resume_paused_trials(now) do
    {count, _} =
      Repo.update_all(
        from(t in Trial,
          where: t.state == :paused,
          update: [
            set: [
              state: :running,
              ends_at:
                fragment("?::timestamp + make_interval(secs => ?)", ^now, t.remaining_seconds),
              remaining_seconds: nil,
              updated_at: ^now
            ]
          ]
        ),
        []
      )

    count
  end

  defp pause_running_trials(now) do
    {count, _} =
      Repo.update_all(
        from(t in Trial,
          where: t.state == :running,
          update: [
            set: [
              state: :paused,
              remaining_seconds:
                fragment("GREATEST(0, EXTRACT(EPOCH FROM (? - ?))::integer)", t.ends_at, ^now),
              updated_at: ^now
            ]
          ]
        ),
        []
      )

    count
  end

  # --- announcements (R-03, second step) -----------------------------------------------------

  # Claims every unannounced running opening trial with one `UPDATE … RETURNING` (two overlapping
  # runs never claim the same row) and queues its job in the same transaction; the job is unique
  # per account and kind for ever besides. A chunk that fails to commit leaves its rows
  # unclaimed, for the next run.
  defp enqueue_announcements(now) do
    enqueue_batch(now, 0)
  end

  defp enqueue_batch(now, total) do
    {:ok, claimed} =
      Repo.transaction(fn ->
        ids =
          Repo.all(
            from t in Trial,
              where: t.state == :running and t.origin == :at_opening and is_nil(t.announced_at),
              order_by: t.user_id,
              limit: @batch,
              select: t.user_id,
              lock: "FOR UPDATE SKIP LOCKED"
          )

        Repo.update_all(from(t in Trial, where: t.user_id in ^ids),
          set: [announced_at: now, announcement_email_state: :pending, updated_at: now]
        )

        ids
        |> Enum.map(
          &DeliverTrialEmail.new(%{user_id: &1, kind: "announcement", first_attempt_at: now})
        )
        |> Oban.insert_all()

        length(ids)
      end)

    if claimed < @batch, do: total + claimed, else: enqueue_batch(now, total + claimed)
  end

  defp counts(query) do
    query |> Repo.all() |> Map.new()
  end
end
