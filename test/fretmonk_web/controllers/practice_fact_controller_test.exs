defmodule FretmonkWeb.PracticeFactControllerTest do
  # The fault-injection seam is global, so this file does not run concurrently.
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Practice

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.PracticeFixtures

  setup :register_and_sign_in

  setup %{conn: conn, user: user} do
    scope = scope_fixture(user)
    %{plan: plan, blocks: %{1 => blocks}} = practice_plan_fixture(scope, %{1 => [10, 15]})

    {:ok, scope: scope, plan_id: plan.id, blocks: blocks, conn: with_csrf(conn)}
  end

  # ConnTest skips CSRF by default; the endpoint under test enforces it.
  defp with_csrf(conn) do
    token = Plug.CSRFProtection.get_csrf_token()
    state = Plug.CSRFProtection.dump_state()

    conn
    |> put_private(:plug_skip_csrf_protection, false)
    |> put_session("_csrf_token", state)
    |> put_req_header("x-csrf-token", token)
  end

  defp post_fact(conn, fact), do: post(conn, ~p"/practice/facts", fact)

  test "200 ok then 200 duplicate for the same session fact", ctx do
    fact = session_fact(ctx.plan_id, ctx.blocks)

    assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
    assert %{"status" => "duplicate"} = ctx.conn |> post_fact(fact) |> json_response(200)
    assert Practice.day_totals(ctx.scope, today()) == %{sessions: 1, minutes: 25}
  end

  test "200 ok for a day_state fact", ctx do
    fact = fact("day_state", ctx.plan_id, %{"state" => state_map(%{})})
    assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
  end

  test "200 ok when saved_at has millisecond precision, as JavaScript sends it", ctx do
    [b1, _] = ctx.blocks
    state = state_map(%{b1.id => {300_000, true}}, focus: b1.id)
    state = Map.put(state, "saved_at", "2026-12-08T15:00:00.000Z")

    fact = fact("block_completed", ctx.plan_id, %{"state" => state, "block_id" => b1.id})
    assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
  end

  test "200 ok for a fact of a plan that is no longer active", ctx do
    other = Fretmonk.PlansFixtures.plan_fixture(ctx.scope, name: "Other", active: false)

    assert %{"status" => "ok"} =
             ctx.conn
             |> post_fact(session_fact(other.id, ctx.blocks))
             |> json_response(200)

    assert [%{plan_id: plan_id}] = Fretmonk.Repo.all(Fretmonk.Practice.CompletedSession)
    assert plan_id == other.id
  end

  test "a foreign plan_id is stored as NULL and still recorded", ctx do
    foreign =
      Fretmonk.PlansFixtures.plan_fixture(
        scope_fixture(Fretmonk.AccountsFixtures.user_fixture(%{})),
        []
      )

    assert %{"status" => "ok"} =
             ctx.conn
             |> post_fact(session_fact(foreign.id, ctx.blocks))
             |> json_response(200)

    assert [%{plan_id: nil}] = Fretmonk.Repo.all(Fretmonk.Practice.CompletedSession)
  end

  test "422 for payloads over the 90-block limits", ctx do
    too_many = for _ <- 1..91, do: %{id: Ecto.UUID.generate(), duration_minutes: 5}

    assert %{"status" => "invalid", "field" => "blocks"} =
             ctx.conn
             |> post_fact(session_fact(ctx.plan_id, too_many))
             |> json_response(422)

    entries = Map.new(1..91, &{Ecto.UUID.generate(), {&1, false}})

    assert %{"status" => "invalid", "field" => "state"} =
             ctx.conn
             |> post_fact(fact("day_state", ctx.plan_id, %{"state" => state_map(entries)}))
             |> json_response(422)
  end

  test "422 names the offending field", ctx do
    fact = fact("day_state", ctx.plan_id, %{"weekday" => 9, "state" => state_map(%{})})

    assert %{"status" => "invalid", "field" => "weekday"} =
             ctx.conn |> post_fact(fact) |> json_response(422)
  end

  test "422 for an unknown kind and for an empty body", ctx do
    assert %{"field" => "kind"} =
             ctx.conn |> post_fact(%{"kind" => "x"}) |> json_response(422)

    assert %{"field" => "kind"} = ctx.conn |> post_fact(%{}) |> json_response(422)
  end

  test "401 JSON without a redirect when signed out" do
    conn = Plug.Test.init_test_session(build_conn(), %{}) |> with_csrf()
    conn = post_fact(conn, %{"kind" => "day_state"})

    assert %{"status" => "unauthorized"} = json_response(conn, 401)
    assert get_resp_header(conn, "location") == []
  end

  test "403 on a CSRF mismatch", ctx do
    conn =
      ctx.conn
      |> put_req_header("x-csrf-token", "wrong")
      |> put_req_header("accept", "application/json")

    {403, _headers, body} =
      assert_error_sent 403, fn -> post_fact(conn, session_fact(ctx.plan_id, ctx.blocks)) end

    assert Jason.decode!(body) == %{"status" => "Forbidden"}

    assert Practice.list_sessions(ctx.scope, today()) == []
  end

  test "503 when the database fails, then the same fact applies", ctx do
    fact = session_fact(ctx.plan_id, ctx.blocks)
    FaultInjection.fail_next!(:practice_fact)

    assert %{"status" => "unavailable"} = ctx.conn |> post_fact(fact) |> json_response(503)
    assert Practice.list_sessions(ctx.scope, today()) == []

    assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
  end

  test "413 over 64 KB", ctx do
    conn = put_req_header(ctx.conn, "content-length", Integer.to_string(70_000))
    assert conn |> post_fact(%{"kind" => "day_state"}) |> json_response(413)
  end

  test "the test-only routes arm the seam and list sessions", ctx do
    assert ctx.conn |> post(~p"/__test__/practice/fail-next-fact") |> response(204)
    assert ctx.conn |> post_fact(session_fact(ctx.plan_id, ctx.blocks)) |> json_response(503)

    fact = session_fact(ctx.plan_id, ctx.blocks)
    assert ctx.conn |> post_fact(fact) |> json_response(200)

    date = Date.to_iso8601(today())

    assert [%{"date" => ^date, "minutes" => 25, "block_count" => 2, "weekday" => 1}] =
             ctx.conn
             |> get(~p"/__test__/practice/sessions", %{"date" => date})
             |> json_response(200)
  end

  describe "tempo facts" do
    test "200 ok then 200 duplicate for tempo_logged", ctx do
      fact = tempo_fact("tempo_logged", ctx.plan_id)

      assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
      assert %{"status" => "duplicate"} = ctx.conn |> post_fact(fact) |> json_response(200)
      assert [_one] = Practice.list_tempo_entries(ctx.scope)
    end

    test "200 ok for every tempo_deleted case", ctx do
      own = tempo_fact("tempo_logged", ctx.plan_id)
      assert ctx.conn |> post_fact(own) |> json_response(200)
      own_id = own["entry"]["id"]

      foreign_scope = Fretmonk.ExercisesFixtures.scope_fixture()

      foreign_id =
        Fretmonk.ExercisesFixtures.exercise_fixture(foreign_scope, %{})
        |> then(&tempo_entry_fixture(foreign_scope, &1))

      for id <- [Ecto.UUID.generate(), own_id, own_id, foreign_id] do
        fact = tempo_fact("tempo_deleted", ctx.plan_id, %{"id" => id})
        assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
      end

      assert [%{deleted_at: nil}] = Practice.list_tempo_entries(foreign_scope)
    end

    test "422 invalid entry for bad payloads", ctx do
      for entry <- [%{"bpm" => 300}, %{"id" => "x"}, %{"extra" => 1}] do
        fact = tempo_fact("tempo_logged", ctx.plan_id, entry)

        assert %{"status" => "invalid", "field" => "entry"} =
                 ctx.conn |> post_fact(fact) |> json_response(422)
      end

      assert Practice.list_tempo_entries(ctx.scope) == []
    end

    test "503 on a database failure, then the same fact applies", ctx do
      fact = tempo_fact("tempo_logged", ctx.plan_id)
      FaultInjection.fail_next!(:practice_fact)

      assert %{"status" => "unavailable"} = ctx.conn |> post_fact(fact) |> json_response(503)
      assert Practice.list_tempo_entries(ctx.scope) == []
      assert %{"status" => "ok"} = ctx.conn |> post_fact(fact) |> json_response(200)
    end

    test "401 when signed out" do
      conn = Plug.Test.init_test_session(build_conn(), %{}) |> with_csrf()

      assert %{"status" => "unauthorized"} =
               conn |> post_fact(tempo_fact("tempo_logged", nil)) |> json_response(401)
    end

    test "the test-only routes seed and list entries, tombstones included", ctx do
      exercise = Fretmonk.ExercisesFixtures.exercise_fixture(ctx.scope, %{name: "Seeded"})

      assert ctx.conn
             |> post(~p"/__test__/practice/tempo-entries/seed", %{
               "entries" => [%{"exercise_name" => "Seeded", "bpm" => "92"}]
             })
             |> response(204)

      deleted = tempo_fact("tempo_deleted", ctx.plan_id)
      assert ctx.conn |> post_fact(deleted) |> json_response(200)

      exercise_id = exercise.id

      assert [
               %{"bpm" => 92, "exercise_id" => ^exercise_id, "deleted" => false},
               %{"deleted" => true}
             ] =
               ctx.conn |> get(~p"/__test__/practice/tempo-entries") |> json_response(200)
    end
  end
end
