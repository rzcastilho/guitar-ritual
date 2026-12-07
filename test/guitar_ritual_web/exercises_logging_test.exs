defmodule GuitarRitualWeb.ExercisesLoggingTest do
  use GuitarRitualWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import GuitarRitual.ExercisesFixtures

  alias GuitarRitual.Exercises
  alias GuitarRitual.Exercises.FaultInjection

  setup :register_and_sign_in

  setup do
    previous = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: previous) end)
  end

  test "exercise content never reaches the logs", %{conn: conn, user: user} do
    sentinel = "SENTINEL-#{System.unique_integer([:positive])}"
    scope = scope_fixture(user)

    log =
      capture_log([level: :debug], fn ->
        {:ok, view, _} = live(conn, ~p"/exercises/new")

        # create
        view
        |> form("#exercise-form", exercise: %{name: sentinel, instructions: sentinel})
        |> render_submit()

        [exercise] = Exercises.list_exercises(scope)

        # update
        view
        |> form("#exercise-form", exercise: %{name: sentinel <> "-2", instructions: sentinel})
        |> render_submit()

        # refused save
        view |> form("#exercise-form", exercise: %{name: "  "}) |> render_submit()

        # failed save
        FaultInjection.fail_next_save!()
        view |> form("#exercise-form", exercise: %{name: sentinel}) |> render_submit()

        # stale save
        {:ok, other, _} = live(conn, ~p"/exercises/#{exercise.id}")
        {:ok, stale, _} = live(conn, ~p"/exercises/#{exercise.id}")
        other |> form("#exercise-form", exercise: %{name: sentinel <> "-3"}) |> render_submit()
        stale |> form("#exercise-form", exercise: %{name: sentinel <> "-4"}) |> render_submit()

        # search
        {:ok, list, _} = live(conn, ~p"/exercises")
        list |> form("#exercise-filter-form", %{"q" => sentinel}) |> render_change()

        # delete
        view |> element("#delete-exercise") |> render_click()
        view |> element("#confirm-delete") |> render_click()
      end)

    refute log =~ sentinel
  end
end
