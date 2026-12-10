defmodule GuitarRitualWeb.PlansLoggingTest do
  # The fault-injection seam is global, so this file does not run concurrently.
  use GuitarRitualWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import GuitarRitual.ExercisesFixtures
  import GuitarRitual.PlansFixtures, except: [change: 1, change: 2]

  alias GuitarRitual.Exercises.FaultInjection
  alias GuitarRitual.PlansFixtures

  setup :register_and_sign_in

  setup do
    previous = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: previous) end)
  end

  test "notes, exercise names and change payloads never reach the logs", %{
    conn: conn,
    user: user
  } do
    sentinel = "SENTINEL-#{System.unique_integer([:positive])}"
    scope = scope_fixture(user)
    plan = plan_fixture(scope)
    exercise = exercise_fixture(scope, %{name: sentinel <> "-exercise"})
    block = block_fixture(scope, plan, exercise, %{day: 2})
    block_id = Ecto.UUID.generate()

    log =
      capture_log([level: :debug], fn ->
        {:ok, view, _} = live(conn, ~p"/plan")
        render_hook(view, "load", %{})

        # ok: add, then notes
        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "add", %{
            "block_id" => block_id,
            "exercise_id" => exercise.id,
            "day" => 3
          })
        )

        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "update", %{
            "block_id" => block.id,
            "field" => "notes",
            "value" => sentinel <> "-notes"
          })
        )

        # invalid: notes too long, carrying the sentinel
        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "update", %{
            "block_id" => block.id,
            "field" => "notes",
            "value" => sentinel <> String.duplicate("a", 2001)
          })
        )

        # invalid: bad day
        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "add", %{
            "block_id" => Ecto.UUID.generate(),
            "exercise_id" => exercise.id,
            "day" => 9
          })
        )

        # retry
        FaultInjection.fail_next!(:plan_change)

        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "update", %{
            "block_id" => block.id,
            "field" => "notes",
            "value" => sentinel <> "-retry"
          })
        )

        # gone
        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "update", %{
            "block_id" => Ecto.UUID.generate(),
            "field" => "notes",
            "value" => sentinel <> "-gone"
          })
        )

        # remove
        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "remove", %{"block_id" => block.id})
        )
      end)

    refute log =~ sentinel
  end

  test "plan names never reach the logs through the plan management events", %{
    conn: conn,
    user: user
  } do
    sentinel = "SENTINEL-#{System.unique_integer([:positive])}"
    scope = scope_fixture(user)
    first = plan_fixture(scope, name: sentinel <> "-first")
    second = plan_fixture(scope, name: sentinel <> "-second", active: false)

    log =
      capture_log([level: :debug], fn ->
        {:ok, view, _} = live(conn, ~p"/plans")

        view |> element("#plans-rename-#{first.id}") |> render_click()

        view
        |> form("#plans-rename-form-#{first.id}", plan: %{name: sentinel <> "-renamed"})
        |> render_submit()

        view |> element("#plans-duplicate-#{first.id}") |> render_click()
        view |> element("#plans-activate-#{second.id}") |> render_click()

        render_hook(view, "delete_plan", %{
          "plan_id" => second.id,
          "request_id" => Ecto.UUID.generate()
        })

        # creating navigates away, so it comes last
        view |> element("#plans-new") |> render_click()

        {:ok, _} = GuitarRitual.Plans.delete_plan(scope, Ecto.UUID.generate(), first.id)
        :gone = GuitarRitual.Plans.delete_plan(scope, Ecto.UUID.generate(), second.id) && :gone
        :gone = GuitarRitual.Plans.rename_plan(scope, Ecto.UUID.generate(), first.id, sentinel)
      end)

    refute log =~ sentinel
  end
end
