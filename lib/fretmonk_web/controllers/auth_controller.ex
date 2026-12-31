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
  alias Fretmonk.Accounts.{Scope, SignInMethods, SignInMonitor}
  alias FretmonkWeb.{ReturnTo, UserAuth}

  # Fixed at compile time: a production build cannot be pointed at the simulator.
  @provider Application.compile_env(
              :fretmonk,
              :identity_provider,
              Fretmonk.Accounts.Google
            )
  @attempt_key "sign_in_attempt"
  @default_destination "/plan"
  @methods_path "/account/sign-in-methods"
  @connect_key "connect_proof"
  @counted [:provider_error, :rejected, :account_error]

  plug :no_store
  plug :noindex when action == :callback

  @doc """
  `GET /auth/google`: starts an attempt and sends the popup to the provider.

  With `intent=add` and a signed-in browser the attempt carries a single-use proof bound to that
  session (spec 067, R-07); signed out, the intent is ignored and this is the usual sign-in.
  """
  def request(conn, params) do
    attempt = new_attempt(ReturnTo.sanitize(params["return_to"]))

    with {:ok, conn, attempt} <- add_intent(conn, attempt, params["intent"]),
         {:ok, url} <- provider().authorize_url(attempt, redirect_uri()) do
      conn
      |> put_session(@attempt_key, dump(attempt))
      |> redirect(external: url)
    else
      {:error, :not_configured} ->
        conn |> delete_session(@attempt_key) |> fail(:provider_error)

      {:error, :failed} ->
        conn |> delete_session(@attempt_key) |> fail(:account_error)
    end
  end

  defp add_intent(conn, attempt, "add") do
    case conn.assigns[:current_scope] do
      %Scope{} = scope ->
        with {:ok, proof} <- SignInMethods.create_proof(:add_google, scope) do
          {:ok, conn,
           %{attempt | return_to: @methods_path} |> Map.merge(%{proof: proof, intent: "add"})}
        end

      _signed_out ->
        {:ok, conn, attempt}
    end
  end

  defp add_intent(conn, attempt, "connect") do
    case get_session(conn, @connect_key) do
      proof when is_binary(proof) ->
        {:ok, conn, Map.merge(attempt, %{proof: proof, intent: "connect"})}

      _none ->
        {:ok, conn, attempt}
    end
  end

  defp add_intent(conn, attempt, _intent), do: {:ok, conn, attempt}

  @doc "`GET /auth/google/callback`: resolves the provider's answer."
  def callback(conn, params) do
    attempt = load(get_session(conn, @attempt_key))
    conn = delete_session(conn, @attempt_key)

    with :ok <- check_attempt(attempt, params),
         :ok <- check_provider_answer(params),
         {:ok, identity} <- exchange(params, attempt) do
      resolve(conn, attempt, identity)
    else
      :canceled ->
        discard_proof(attempt)
        Logger.info("sign_in", event: "sign_in", outcome: "canceled")
        canceled(conn, attempt)

      {:error, category} ->
        discard_proof(attempt)
        fail(conn, category)
    end
  end

  # The usual sign-in, or the addition of Google when the attempt carries a proof this browser's
  # session can still redeem (FR-009).
  defp resolve(conn, %{intent: "add", proof: proof}, identity) when is_binary(proof) do
    session_id = with %Scope{session_id: id} <- conn.assigns[:current_scope], do: id

    case session_id && SignInMethods.add_google(proof, identity, session_id: session_id) do
      {:ok, _method} -> added(conn, "google_added")
      {:error, :taken} -> added(conn, "google_taken")
      {:error, :already_connected} -> added(conn, "google_already")
      {:error, :failed} -> fail(conn, :account_error)
      _invalid_proof -> sign_in(conn, identity, @default_destination)
    end
  end

  # The usual sign-in of the identity, then the connection of the address (FR-026): whatever the
  # answer, the browser stays signed in as the account Google named and the proof is spent.
  defp resolve(conn, %{intent: "connect", proof: proof} = attempt, identity)
       when is_binary(proof) do
    destination = attempt.return_to || @default_destination

    with {:ok, user} <- Accounts.sign_in_with_identity(identity, conn.assigns[:locale]),
         {:ok, conn} <- UserAuth.log_in_user(conn, user) do
      Logger.info("sign_in", event: "sign_in", outcome: "success", user_id: user.id)

      conn
      |> delete_session(@connect_key)
      |> put_session("phoenix_flash", connect_flash(SignInMethods.connect_email(proof, user)))
      |> outcome(:success, destination)
    else
      {:error, category} -> fail(conn, category)
    end
  end

  defp resolve(conn, attempt, identity),
    do: sign_in(conn, identity, attempt.return_to || @default_destination)

  defp sign_in(conn, identity, destination) do
    with {:ok, user} <- Accounts.sign_in_with_identity(identity, conn.assigns[:locale]),
         {:ok, conn} <- UserAuth.log_in_user(conn, user) do
      Logger.info("sign_in", event: "sign_in", outcome: "success", user_id: user.id)
      outcome(conn, :success, destination)
    else
      {:error, category} -> fail(conn, category)
    end
  end

  # An addition ends on the Sign-in methods screen with its result in the flash. The outcome page
  # answers 200, which the flash does not survive, so the value goes straight into the session
  # where `fetch_flash` reads it on the next request. The browser stays signed in as it was.
  defp added(conn, result) do
    Logger.info("sign_in", event: "sign_in", outcome: "method_#{result}")

    conn
    |> put_session("phoenix_flash", %{"sign_in_methods" => result})
    |> outcome(:success, @methods_path)
  end

  defp connect_flash({:ok, _method}),
    do: %{"info" => gettext("sign_in_methods.connect.connected")}

  defp connect_flash({:error, reason})
       when reason in [:other_account, :has_email, :taken, :expired],
       do: %{"error" => connect_reason(reason)}

  defp connect_flash({:error, _failed}),
    do: %{"error" => gettext("sign_in_methods.connect.failed")}

  defp connect_reason(:other_account),
    do: gettext("sign_in_methods.connect.not_connected.other_account")

  defp connect_reason(:has_email), do: gettext("sign_in_methods.connect.not_connected.has_email")
  defp connect_reason(:taken), do: gettext("sign_in_methods.connect.not_connected.taken")
  defp connect_reason(:expired), do: gettext("sign_in_methods.connect.not_connected.expired")

  defp canceled(conn, %{intent: "add"}), do: added(conn, "google_cancelled")
  defp canceled(conn, _attempt), do: outcome(conn, :canceled)

  # A connect proof stays: the page that holds it may be tried again until it expires.
  defp discard_proof(%{intent: "add", proof: proof}), do: SignInMethods.discard_proof(proof)
  defp discard_proof(_attempt), do: :ok

  @doc "`GET /auth/status`: whether this browser holds a session; nothing else."
  def status(conn, _params) do
    json(conn, %{signed_in: FretmonkWeb.UserAuth.signed_in?(conn)})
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

  defp load(
         %{
           "state" => state,
           "verifier" => verifier,
           "nonce" => nonce,
           "return_to" => return_to,
           "started_at" => started_at
         } = session
       ) do
    %{
      state: state,
      verifier: verifier,
      nonce: nonce,
      return_to: return_to,
      started_at: started_at
    }
    |> put_intent(session)
  end

  defp load(_), do: nil

  # The proof and the intent are optional; both are required together or neither is kept.
  defp put_intent(attempt, %{"proof" => proof, "intent" => "add"}) when is_binary(proof),
    do: Map.merge(attempt, %{proof: proof, intent: "add"})

  defp put_intent(attempt, %{"proof" => proof, "intent" => "connect"}) when is_binary(proof),
    do: Map.merge(attempt, %{proof: proof, intent: "connect"})

  defp put_intent(attempt, _session), do: attempt

  defp check_attempt(nil, _params), do: {:error, :rejected}

  defp check_attempt(attempt, params) do
    age = DateTime.to_unix(Clock.utc_now()) - attempt.started_at

    cond do
      not is_binary(params["state"]) -> {:error, :rejected}
      not Plug.Crypto.secure_compare(params["state"], attempt.state) -> {:error, :rejected}
      age > max_age(attempt) -> {:error, :rejected}
      true -> :ok
    end
  end

  # An attempt that carries a proof lives as long as the proof (R-07, FR-009); any other keeps 002's
  # attempt lifetime.
  defp max_age(%{proof: _}), do: SignInMethods.proof_ttl_seconds()
  defp max_age(_attempt), do: Accounts.attempt_ttl_seconds()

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
