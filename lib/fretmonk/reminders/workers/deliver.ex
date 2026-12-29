defmodule Fretmonk.Reminders.Workers.Deliver do
  @moduledoc """
  Sends the reminder of one account for one local date (research R-07).

  Every attempt re-reads the account, the setting and today's plan, so what is sent is the state
  at the moment of sending. The unique `(user_id, date)` day row is the single guard for "one
  reminder per account per day"; the row is `sending` while the mailer is called and `sent` once
  the sending service accepted the message.
  """
  use Oban.Worker,
    queue: :reminders,
    max_attempts: 20,
    unique: [
      keys: [:user_id, :date],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  import Ecto.Query

  alias Fretmonk.Accounts.User
  alias Fretmonk.Clock
  alias Fretmonk.Reminders
  alias Fretmonk.Reminders.{Day, Eligibility, Email, Mailer, Schedule, Settings}
  alias Fretmonk.Repo

  # Postmark error codes of a permanent refusal: inactive recipient and invalid email address
  # (contracts/email.md § 4).
  @permanent_errors [406, 300]

  # A reminder later than this after its due instant is no longer useful and is never sent
  # (research R-07 step 2, FR-024).
  @late_after_seconds 2 * 60 * 60

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(30 * Integer.pow(2, attempt - 1), 600)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "date" => date}} = job) do
    date = Date.from_iso8601!(date)
    user = Repo.get(User, user_id, log: false)
    settings = user && Repo.get_by(Settings, [user_id: user_id], log: false)

    if user && settings && settings.enabled && is_nil(settings.stopped_reason),
      do: deliver(job, user, settings, date),
      else: :ok
  end

  defp deliver(job, user, settings, date) do
    due_at = Schedule.due_at(date, settings.time_of_day, settings.time_zone)

    # The time or zone changed after this job was queued, or the saved schedule no longer makes
    # this date's reminder eligible: end without recording the day, so the dispatcher may pick
    # a new due time still ahead today (research R-06, FR-025).
    cond do
      stale?(job, due_at, settings) -> :ok
      late?(due_at) -> drop(job, user, due_at, date)
      true -> check_eligibility(job, user, settings, due_at, date)
    end
  end

  defp check_eligibility(job, user, settings, due_at, date) do
    case Eligibility.today(user.id, date, Date.day_of_week(date)) do
      {:remind, summary} -> send_reminder(job, user, settings, due_at, date, summary)
      _not_eligible -> skip(job, user, due_at, date)
    end
  end

  defp late?(due_at), do: DateTime.diff(now(), due_at, :second) > @late_after_seconds

  # Past the lateness window the day is settled as `dropped` without a message, so a later retry
  # or another run never sends it (FR-024). A row this job still owns is settled the same way.
  defp drop(job, user, due_at, date) do
    insert_day(user, %{date: date, status: :dropped, due_at: due_at})
    drop_own_row(job, user, date)
    :ok
  end

  defp insert_day(user, attrs) do
    {:ok, _day} =
      %Day{user_id: user.id}
      |> Day.changeset(attrs)
      |> Repo.insert(on_conflict: :nothing, conflict_target: [:user_id, :date], log: false)
  end

  defp drop_own_row(job, user, date) do
    from(d in Day,
      where:
        d.user_id == ^user.id and d.date == ^date and d.status == :sending and
          d.attempt_ref == ^job.id
    )
    |> Repo.update_all([set: [status: :dropped]], log: false)
  end

  defp stale?(%Oban.Job{args: args}, due_at, %Settings{armed_at: armed_at}) do
    queued_due_at =
      with %{"due_at" => iso} <- args,
           {:ok, queued, _offset} <- DateTime.from_iso8601(iso) do
        queued
      else
        _no_due_at -> due_at
      end

    DateTime.compare(queued_due_at, due_at) != :eq or DateTime.compare(due_at, armed_at) != :gt
  end

  # A rest day, no active plan or a completed day is recorded as `skipped`, so the date is
  # settled and nothing is sent later (research R-07 step 3). A row this job still owns from an
  # earlier temporary error, before any hand-over, is settled the same way; any other existing
  # row (final, or `sending` for another job) is left as it is.
  defp skip(job, user, due_at, date) do
    insert_day(user, %{date: date, status: :skipped, due_at: due_at})

    from(d in Day,
      where:
        d.user_id == ^user.id and d.date == ^date and d.status == :sending and
          d.attempt_ref == ^job.id and is_nil(d.handover_at)
    )
    |> Repo.update_all([set: [status: :skipped]], log: false)

    :ok
  end

  # The day row is inserted `sending` first; a row that already exists (sent by another job or
  # an earlier run) ends this job without a second email.
  defp send_reminder(job, user, settings, due_at, date, summary) do
    attrs = %{date: date, status: :sending, due_at: due_at, attempt_ref: job.id}

    {:ok, _day} =
      %Day{user_id: user.id}
      |> Day.changeset(attrs)
      |> Repo.insert(on_conflict: :nothing, conflict_target: [:user_id, :date], log: false)

    day = Repo.get_by!(Day, [user_id: user.id, date: date], log: false)

    if day.status == :sending and day.attempt_ref == job.id do
      hand_over(day, user, settings, summary)
    else
      :ok
    end
  end

  # A row of this job whose `handover_at` is still set means an earlier attempt crashed during the
  # mailer call, so the message may already be out: the day is dropped and nothing is sent
  # (research R-07 step 6, FR-016).
  defp hand_over(%Day{handover_at: %DateTime{}} = day, _user, _settings, _summary) do
    Repo.update_all(
      from(d in Day, where: d.id == ^day.id and d.status == :sending),
      [set: [status: :dropped]],
      log: false
    )

    :ok
  end

  # The hand-over is claimed first (`handover_at` set while still unset), so the same job running
  # twice at once still sends once (research R-07 step 6).
  defp hand_over(day, user, settings, summary) do
    claimed =
      from(d in Day, where: d.id == ^day.id and d.status == :sending and is_nil(d.handover_at))
      |> Repo.update_all([set: [handover_at: now()]], log: false)

    case claimed do
      {1, _} -> send_email(day, user, settings, summary)
      {0, _} -> :ok
    end
  end

  defp send_email(day, user, settings, summary) do
    email = Email.build(user, settings, summary, Reminders.unsubscribe_url(settings))

    case Mailer.deliver(email) do
      {:ok, %{id: message_id}} ->
        day
        |> Ecto.Changeset.change(status: :sent, provider_message_id: message_id)
        |> Repo.update!(log: false)

        :ok

      {:ok, _response} ->
        day |> Ecto.Changeset.change(status: :sent) |> Repo.update!(log: false)
        :ok

      {:error, {_status, %{"ErrorCode" => code}}} when code in @permanent_errors ->
        # The address refuses mail for good: no retry, and it counts toward stopping (R-09).
        Reminders.record_rejection(day, status: :dropped)
        :ok

      {:error, reason} ->
        # The mail was not handed over: release the claim so the retry may send (R-07 step 6).
        Repo.update_all(from(d in Day, where: d.id == ^day.id), [set: [handover_at: nil]],
          log: false
        )

        {:error, reason}
    end
  end

  defp now, do: Clock.utc_now()
end
