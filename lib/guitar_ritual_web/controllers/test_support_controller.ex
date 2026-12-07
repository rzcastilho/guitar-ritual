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
    alias GuitarRitual.Exercises.{Exercise, FaultInjection, NameKey}
    alias GuitarRitual.Repo

    @categories ~w(provider_error rejected account_error)
    @max_count 1_000
    @max_seed_count 5_000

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

    @doc """
    `POST /__test__/exercises/seed`: inserts `count` exercises named `<prefix> 001`, …
    for the signed-in user.
    """
    def seed_exercises(conn, %{"count" => count} = params) do
      prefix = Map.get(params, "prefix", "Exercise")

      with {count, ""} when count in 1..@max_seed_count <- Integer.parse(count),
           %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        now = DateTime.utc_now()

        rows =
          for n <- 1..count do
            name = "#{prefix} #{n |> Integer.to_string() |> String.pad_leading(3, "0")}"

            %{
              id: Ecto.UUID.generate(),
              user_id: user_id,
              name: name,
              name_key: NameKey.normalize(name),
              category: :technique,
              default_duration_minutes: 15,
              default_start_bpm: 60,
              default_target_bpm: 120,
              instructions: "",
              lock_version: 1,
              inserted_at: now,
              updated_at: now
            }
          end

        rows
        |> Enum.chunk_every(1_000)
        |> Enum.each(&Repo.insert_all(Exercise, &1))

        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc "`POST /__test__/exercises/fail-next-save`: the next exercise save fails once."
    def fail_next_save(conn, _params) do
      FaultInjection.fail_next_save!()
      send_resp(conn, :no_content, "")
    end
  end
end
