defmodule FretmonkWeb.AuthController do
  @moduledoc """
  The sign-in flow that runs inside the popup: start an attempt, resolve the
  provider's callback and report the outcome (R-01, R-03, R-04).

  The attempt lives in the encrypted session cookie, is removed before the code
  exchange and so resolves at most once.
  """
  use FretmonkWeb, :controller

  require Logger

  alias Fretmonk.{Accounts, Clock}
  alias Fretmonk.Accounts.SignInMonitor
  alias FretmonkWeb.{ReturnTo, UserAuth}

  # Fixed at compile time: a production build cannot be pointed at the simulator.
  @provider Application.compile_env(
              :fretmonk,
              :identity_provider,
              Fretmonk.Accounts.Google
            )
  @attempt_key "sign_in_attempt"
  @default_destination "/plan"
  @counted [:provider_error, :rejected, :account_error]

  plug :no_store
  plug :noindex when action == :callback

  @doc "`GET /auth/google`: starts an attempt and sends the popup to the provider."
  def request(conn, params) do
    attempt = new_attempt(ReturnTo.sanitize(params["return_to"]))

    case provider().authorize_url(attempt, redirect_uri()) do
      {:ok, url} ->
        conn
        |> put_session(@attempt_key, dump(attempt))
        |> redirect(external: url)

      {:error, :not_configured} ->
        conn |> delete_session(@attempt_key) |> fail(:provider_error)
    end
  end

  @doc "`GET /auth/google/callback`: resolves the provider's answer."
  def callback(conn, params) do
    attempt = load(get_session(conn, @attempt_key))
    conn = delete_session(conn, @attempt_key)

    with :ok <- check_attempt(attempt, params),
         :ok <- check_provider_answer(params),
         {:ok, identity} <- exchange(params, attempt),
         {:ok, user} <- Accounts.sign_in_with_identity(identity, conn.assigns[:locale]),
         {:ok, conn} <- UserAuth.log_in_user(conn, user) do
      Logger.info("sign_in", event: "sign_in", outcome: "success", user_id: user.id)
      outcome(conn, :success, attempt.return_to || @default_destination)
    else
      :canceled ->
        Logger.info("sign_in", event: "sign_in", outcome: "canceled")
        outcome(conn, :canceled)

      {:error, category} ->
        fail(conn, category)
    end
  end

  @doc "`GET /auth/status`: whether this browser holds a session; nothing else."
  def status(conn, _params) do
    json(conn, %{signed_in: not is_nil(conn.assigns[:current_scope])})
  end

  ## Attempt

  defp new_attempt(return_to) do
    %{
      state: random(32),
      verifier: random(64),
      nonce: random(32),
      return_to: return_to,
      started_at: DateTime.to_unix(Clock.utc_now())
    }
  end

  defp random(bytes),
    do: bytes |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

  defp dump(attempt), do: Map.new(attempt, fn {key, value} -> {Atom.to_string(key), value} end)

  defp load(%{
         "state" => state,
         "verifier" => verifier,
         "nonce" => nonce,
         "return_to" => return_to,
         "started_at" => started_at
       }) do
    %{
      state: state,
      verifier: verifier,
      nonce: nonce,
      return_to: return_to,
      started_at: started_at
    }
  end

  defp load(_), do: nil

  defp check_attempt(nil, _params), do: {:error, :rejected}

  defp check_attempt(attempt, params) do
    age = DateTime.to_unix(Clock.utc_now()) - attempt.started_at

    cond do
      not is_binary(params["state"]) -> {:error, :rejected}
      not Plug.Crypto.secure_compare(params["state"], attempt.state) -> {:error, :rejected}
      age > Accounts.attempt_ttl_seconds() -> {:error, :rejected}
      true -> :ok
    end
  end

  defp check_provider_answer(%{"error" => "access_denied"}), do: :canceled
  defp check_provider_answer(%{"error" => _}), do: {:error, :provider_error}
  defp check_provider_answer(_params), do: :ok

  defp exchange(%{"code" => code}, attempt) when is_binary(code) do
    case provider().exchange(%{"code" => code}, attempt, redirect_uri()) do
      {:ok, identity} -> {:ok, identity}
      {:error, :rejected} -> {:error, :rejected}
      {:error, _} -> {:error, :provider_error}
    end
  end

  defp exchange(_params, _attempt), do: {:error, :rejected}

  # Behind a call so the type checker does not narrow to the one adapter of this build.
  defp provider, do: Enum.fetch!([@provider], 0)

  defp redirect_uri, do: url(~p"/auth/google/callback")

  # A counted failure: logged with its category only (FR-021) and fed to the monitor.
  defp fail(conn, category) do
    category = if category in @counted, do: category, else: :account_error

    Logger.info("sign_in", event: "sign_in", outcome: Atom.to_string(category))
    SignInMonitor.record_failure(category)
    outcome(conn, :failed)
  end

  ## Outcome page

  defp outcome(conn, outcome, destination \\ nil) do
    conn
    |> put_resp_header("cross-origin-opener-policy", "same-origin-allow-popups")
    |> assign(:page_title, gettext("page_title.sign_in_outcome"))
    |> render(:outcome, outcome: outcome, destination: destination)
  end

  defp no_store(conn, _opts), do: put_resp_header(conn, "cache-control", "no-store")

  # The callback is not a page to find in search; the robots file leaves it crawlable so the
  # engine can read this header (research R-11).
  defp noindex(conn, _opts), do: put_resp_header(conn, "x-robots-tag", "noindex")
end
