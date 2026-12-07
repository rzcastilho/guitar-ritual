# Compiled only where the test-only routes exist (test, e2e; FR-019).
if Application.compile_env(:guitar_ritual, :test_routes, false) do
  defmodule GuitarRitualWeb.TestSupportController do
    @moduledoc """
    Test-only endpoints that drive server state for the Playwright suite
    (contracts/http-routes.md).
    """
    use GuitarRitualWeb, :controller

    import Ecto.Query

    alias GuitarRitual.Accounts.{SignInMonitor, User, UserSession}
    alias GuitarRitual.Repo

    @categories ~w(provider_error rejected account_error)
    @max_count 1_000

    @doc "`POST /__test__/sign-in-failures`: records `count` failures of `category`."
    def sign_in_failures(conn, %{"count" => count, "category" => category})
        when category in @categories do
      case Integer.parse(count) do
        {count, ""} when count in 1..@max_count ->
          category = String.to_existing_atom(category)
          for _ <- 1..count, do: SignInMonitor.record_failure(category)
          send_resp(conn, :no_content, "")

        _ ->
          send_resp(conn, :bad_request, "")
      end
    end

    def sign_in_failures(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/session/age`: moves this browser's session `minutes` into the
    past (`UserSession.last_active_at` and `User.last_access_at`).
    """
    def age_session(conn, %{"minutes" => minutes}) do
      with {minutes, ""} when minutes > 0 <- Integer.parse(minutes),
           token when is_binary(token) <- get_session(conn, :user_token),
           hash = :crypto.hash(:sha256, token),
           %UserSession{} = session <- Repo.get_by(UserSession, token_hash: hash) do
        seconds = -minutes * 60

        Repo.update_all(from(s in UserSession, where: s.id == ^session.id),
          set: [last_active_at: DateTime.add(session.last_active_at, seconds)]
        )

        Repo.update_all(
          from(u in User, where: u.id == ^session.user_id and not is_nil(u.last_access_at)),
          set: [
            last_access_at:
              dynamic(
                [u],
                fragment(
                  "? + ? * interval '1 second'",
                  u.last_access_at,
                  type(^seconds, :integer)
                )
              )
          ]
        )

        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end
  end
end
