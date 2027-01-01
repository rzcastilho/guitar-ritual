defmodule Fretmonk.Billing.Workers.DeliverTrialEmail do
  @moduledoc """
  Sends one trial email (spec 072, R-08; contracts/trial-api.md § Workers). Args: `user_id`, `kind`
  (`announcement` or `ending_soon`) and `first_attempt_at` (ISO 8601).

  One email per account and kind, for ever: the job is unique on both and a trial whose
  `<kind>_email_state` is no longer `pending` ends it. The conditions are checked again at send
  time: the account must still exist, and both kinds need sales still open and a running trial (so
  nothing is sent to an account that subscribed, or whose trial is paused or over). The ending
  notice is a service message: it does not depend on the reminder opt-in. The account's language is read now, English when unknown. A failed hand-over is retried
  with a growing delay until `first_attempt_at + email_retry_window_hours`, then recorded as
  `failed` and never sent later (FR-025). Nothing here touches the trial, the tier or Pro.
  """
  use Oban.Worker,
    queue: :billing_email,
    max_attempts: 200,
    unique: [keys: [:user_id, :kind], period: :infinity]

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing.{Sales, Trial, TrialEmail}
  alias Fretmonk.{Clock, Entitlements, Repo}
  alias Fretmonk.Reminders.Mailer

  @kinds %{"announcement" => :announcement, "ending_soon" => :ending_soon}

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(30 * Integer.pow(2, min(attempt, 6) - 1), 900)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id, "kind" => kind} = args}) do
    with {:ok, kind} <- Map.fetch(@kinds, kind),
         %Trial{} = trial <- Repo.get(Trial, user_id),
         :pending <- state(trial, kind),
         %User{} = user <- Repo.get(User, user_id) do
      if due?(kind, trial), do: deliver(kind, trial, user, args), else: {:cancel, :not_applicable}
    else
      # Unknown kind, account or trial gone, or already sent or failed: nothing to do.
      _done_or_gone -> :ok
    end
  end

  defp state(%Trial{announcement_email_state: state}, :announcement), do: state
  defp state(%Trial{ending_email_state: state}, :ending_soon), do: state

  defp due?(_kind, %Trial{state: state}), do: state == :running and Sales.open?()

  defp deliver(kind, trial, user, args) do
    email = TrialEmail.build(kind, user, %{"ends_at" => DateTime.to_iso8601(trial.ends_at)})

    case Mailer.deliver(email) do
      {:ok, _response} ->
        record(trial, kind, :sent)
        :ok

      {:error, reason} ->
        if window_passed?(args) do
          record(trial, kind, :failed)
          {:cancel, :window_passed}
        else
          {:error, reason}
        end
    end
  end

  defp record(trial, :announcement, state) do
    trial |> Ecto.Changeset.change(announcement_email_state: state) |> Repo.update!()
  end

  defp record(trial, :ending_soon, state) do
    trial |> Ecto.Changeset.change(ending_email_state: state) |> Repo.update!()
  end

  defp window_passed?(%{"first_attempt_at" => first}) do
    with {:ok, first, _offset} <- DateTime.from_iso8601(first) do
      deadline = DateTime.add(first, Entitlements.email_retry_window_hours() * 3600, :second)
      DateTime.compare(Clock.utc_now(), deadline) != :lt
    else
      _invalid -> true
    end
  end

  defp window_passed?(_args), do: true
end
