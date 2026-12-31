defmodule Fretmonk.Accounts.Workers.DeliverMethodNotice do
  @moduledoc """
  Sends the change notice of one `sign_in_method_notices` row (spec 067, contracts/email.md § 3).

  The job args hold only the row id. The row is deleted before the job returns `:ok`, so a retry
  after a success finds no row and sends nothing twice. A notice older than the notice lifetime is
  dropped, not sent late (FR-031).
  """
  use Oban.Worker,
    queue: :sign_in,
    max_attempts: 20,
    unique: [
      keys: [:notice_id],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  import Ecto.Query

  require Logger

  alias Fretmonk.Accounts.{MethodNoticeEmail, SignInMethodNotice, SignInMethods}
  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Reminders.Mailer

  # Postmark error codes of a permanent refusal: inactive recipient and invalid email address.
  @permanent_errors [406, 300]

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(5 * Integer.pow(2, attempt - 1), 60)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"notice_id" => notice_id}}) do
    case Repo.get(SignInMethodNotice, notice_id, log: false) do
      nil ->
        :ok

      %SignInMethodNotice{} = notice ->
        if expired?(notice) do
          delete(notice)
          log(:dropped, notice)
          {:cancel, :expired}
        else
          deliver(notice)
        end
    end
  end

  defp expired?(notice) do
    cutoff = DateTime.add(Clock.utc_now(), -SignInMethods.notice_ttl_seconds(), :second)
    DateTime.compare(notice.occurred_at, cutoff) != :gt
  end

  defp deliver(notice) do
    case Mailer.deliver(MethodNoticeEmail.build(notice)) do
      {:ok, _response} ->
        delete(notice)
        log(:sent, notice)
        :ok

      {:error, {_status, %{"ErrorCode" => code}}} when code in @permanent_errors ->
        delete(notice)
        log(:dropped, notice)
        {:cancel, :rejected}

      {:error, reason} ->
        log(:retry, notice)
        {:error, reason}
    end
  end

  defp delete(notice),
    do: Repo.delete_all(from(n in SignInMethodNotice, where: n.id == ^notice.id), log: false)

  # Only the event, the outcome and the account id are logged: never the address (FR-038).
  defp log(outcome, notice) do
    Logger.info("event=sign_in_method_notice outcome=#{outcome} user_id=#{notice.user_id}")
  end
end
