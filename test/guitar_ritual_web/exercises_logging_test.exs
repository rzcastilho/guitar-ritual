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

  test "clip names and video ids never reach the logs", %{conn: conn, user: user} do
    name = "SENTINEL-CLIP-NAME"
    id = "SENTINELx01"
    scope = scope_fixture(user)
    Req.Test.set_req_test_to_shared(%{})
    Req.Test.stub(GuitarRitual.YouTube, &Req.Test.json(&1, %{"title" => name}))

    add = fn view, video_id ->
      clip = %{
        "url" => "https://youtu.be/#{video_id}",
        "start" => "",
        "end" => "1:00",
        "name" => name
      }

      view |> element("#clip-form") |> render_submit(%{"clip" => clip})
    end

    log =
      capture_log([level: :debug], fn ->
        {:ok, view, _} = live(conn, ~p"/exercises/new")

        # add, toggle, save
        add.(view, id)
        render_async(view)

        key = view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query(".clip-row")
        [row_id] = key |> LazyHTML.attribute("id")

        view
        |> element("#exercise-form")
        |> render_change(%{
          "exercise" => %{
            "clips" => %{
              "0" => %{"key" => String.replace_prefix(row_id, "clip-row-", ""), "loop" => "true"}
            }
          }
        })

        view |> form("#exercise-form", exercise: %{name: "Clips"}) |> render_submit()
        [exercise] = Exercises.list_exercises(scope)

        # failed save
        FaultInjection.fail_next_save!()
        view |> form("#exercise-form", exercise: %{name: "Clips 2"}) |> render_submit()

        # stale overwrite
        {:ok, other, _} = live(conn, ~p"/exercises/#{exercise.id}")
        render_async(other)
        {:ok, stale, _} = live(conn, ~p"/exercises/#{exercise.id}")
        render_async(stale)
        other |> form("#exercise-form", exercise: %{name: "Clips 3"}) |> render_submit()
        stale |> form("#exercise-form", exercise: %{name: "Clips 4"}) |> render_submit()
        stale |> element("#stale-overwrite") |> render_click()

        # lookup timeout
        Req.Test.stub(GuitarRitual.YouTube, fn conn ->
          Process.sleep(1_000)
          Req.Test.json(conn, %{"title" => name})
        end)

        add.(view, id)
        render_async(view, 3_000)

        # remove
        for remove <-
              view
              |> render()
              |> LazyHTML.from_fragment()
              |> LazyHTML.query("[id^='clip-remove-']")
              |> LazyHTML.attribute("id") do
          view |> element("##{remove}") |> render_click()
        end
      end)

    refute log =~ name
    refute log =~ id
  end
end
