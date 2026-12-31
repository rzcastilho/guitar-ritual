defmodule Fretmonk.Accounts.Workers.DeliverSignInLink do
  @moduledoc """
  Sends the sign-in message of one link row (contracts/email.md "Delivery rules", research R-03).

  Every attempt makes a fresh token and writes only its hash on the row, so Oban's `jobs.args`
  never holds the token or the address, and after a retry only the newest token works.
  """
  use Oban.Worker,
    queue: :sign_in,
    max_attempts: 20,
    unique: [
      keys: [:link_id],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  import Ecto.Query

  require Logger

  alias Fretmonk.Accounts.{EmailSignIn, EmailSignInLink, SignInEmail}
  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Reminders.Mailer

  # Postmark error codes of a permanent refusal: inactive recipient and invalid email address.
  @permanent_errors [406, 300]

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(5 * Integer.pow(2, attempt - 1), 60)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"link_id" => link_id}}) do
    now = Clock.utc_now()

    case Repo.get(EmailSignInLink, link_id, log: false) do
      nil ->
        :ok

      %EmailSignInLink{expires_at: expires_at} when expires_at <= now ->
        log(:dropped)
        {:cancel, :expired}

      link ->
        attempt(link, now)
    end
  end

  defp attempt(link, now) do
    token = EmailSignIn.new_token()

    claim =
      from l in EmailSignInLink, where: l.id == ^link.id and l.expires_at > ^now

    case Repo.update_all(claim, [set: [token_hash: EmailSignIn.hash_token(token)]], log: false) do
      {1, _} -> send_message(link, token)
      {0, _} -> :ok
    end
  end

  defp send_message(link, token) do
    case Mailer.deliver(SignInEmail.build(link, token)) do
      {:ok, _response} ->
        log(:sent)
        :ok

      {:error, {_status, %{"ErrorCode" => code}}} when code in @permanent_errors ->
        log(:dropped)
        {:cancel, :rejected}

      {:error, reason} ->
        log(:retry)
        {:error, reason}
    end
  end

  # Only the event and the outcome are logged: never the address, the token or the place (FR-031).
  defp log(outcome),
    do: Logger.info("sign_in_link", event: "sign_in_link", outcome: to_string(outcome))
end
