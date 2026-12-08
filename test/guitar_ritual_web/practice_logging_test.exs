defmodule GuitarRitualWeb.PracticeLoggingTest do
  # The fault-injection seam and the logger level are global.
  use GuitarRitualWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 1]
  import GuitarRitual.PracticeFixtures

  alias GuitarRitual.Exercises.FaultInjection
  alias GuitarRitual.Practice

  setup :register_and_sign_in

  setup do
    previous = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: previous) end)
  end

  test "fact payloads never reach the logs", %{conn: conn, user: user} do
    sentinel = "SENTINEL-#{System.unique_integer([:positive])}"
    scope = scope_fixture(user)
    %{plan: plan, blocks: %{1 => [block]}} = practice_plan_fixture(scope, %{1 => [10]})

    ok = fact("day_state", plan.id, %{"state" => state_map(%{block.id => {1, false}})})

    carrying_sentinel =
      fact("day_state", plan.id, %{
        "state" => state_map(%{block.id => {1, false}}),
        "blocks" => sentinel,
        "state_note" => sentinel
      })

    invalid = fact("day_state", plan.id, %{"weekday" => 99, "blocks" => sentinel})

    log =
      capture_log([level: :debug], fn ->
        conn = put_req_header(conn, "accept", "application/json")

        post(conn, ~p"/practice/facts", ok)
        post(conn, ~p"/practice/facts", carrying_sentinel)
        post(conn, ~p"/practice/facts", invalid)
        post(conn, ~p"/practice/facts", session_fact(plan.id, [block]))

        FaultInjection.fail_next!(:practice_fact)
        post(conn, ~p"/practice/facts", Map.put(ok, "state", %{"blocks" => %{sentinel => 1}}))

        Practice.open(scope, today(), 1)
        Practice.record_fact(scope, session_fact(plan.id, [block]))
      end)

    refute log =~ sentinel
    refute log =~ block.id
    refute log =~ ~s("remaining_ms")
  end

  test "tempo entry payloads never reach the logs", %{conn: conn, user: user} do
    sentinel = "SENTINEL-#{System.unique_integer([:positive])}"
    scope = scope_fixture(user)
    entry = %{"exercise_name" => sentinel}

    log =
      capture_log([level: :debug], fn ->
        conn = put_req_header(conn, "accept", "application/json")
        logged = tempo_fact("tempo_logged", nil, entry)

        post(conn, ~p"/practice/facts", logged)
        post(conn, ~p"/practice/facts", logged)
        post(conn, ~p"/practice/facts", tempo_fact("tempo_deleted", nil, entry))

        post(
          conn,
          ~p"/practice/facts",
          tempo_fact("tempo_logged", nil, %{"bpm" => 1, "exercise_name" => sentinel})
        )

        FaultInjection.fail_next!(:practice_fact)
        post(conn, ~p"/practice/facts", tempo_fact("tempo_logged", nil, entry))

        Practice.record_fact(scope, tempo_fact("tempo_logged", nil, entry))
        Practice.tempo_entries_for(scope, [], today())
        Practice.list_tempo_entries(scope)
      end)

    refute log =~ sentinel
  end

  test "state and blocks parameters are filtered" do
    filtered =
      "config/config.exs"
      |> Config.Reader.read!(env: :test)
      |> Keyword.fetch!(:phoenix)
      |> Keyword.fetch!(:filter_parameters)

    assert "state" in filtered
    assert "blocks" in filtered
    assert "entry" in filtered
  end
end
