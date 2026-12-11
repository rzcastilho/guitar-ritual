defmodule FretmonkWeb.ExercisesLoggingTest do
  use FretmonkWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures

  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.FaultInjection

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

        # tablature, stored and refused (the sentinel rides in a forged signature)
        valid = ~s({"signature":"4/4","measures":2,"notes":[[3,1,12,null]]})
        forged = ~s({"signature":"#{sentinel}","measures":2,"notes":[[3,1,12,"#{sentinel}"]]})

        view
        |> element("#exercise-form")
        |> render_submit(%{"exercise" => %{"tablature" => valid}})

        view
        |> element("#exercise-form")
        |> render_submit(%{"exercise" => %{"tablature" => forged}})

        # fretboard, stored and refused (the sentinel rides in a forged scale id)
        stored = Jason.encode!(fretboard_config())
        forged = Jason.encode!(fretboard_config(%{"scale" => sentinel}))

        view
        |> element("#exercise-form")
        |> render_submit(%{"exercise" => %{"fretboard" => stored}})

        view
        |> element("#exercise-form")
        |> render_submit(%{"exercise" => %{"fretboard" => forged}})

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
        render_hook(view, "delete_impact", %{})
        render_hook(view, "delete_exercise", %{})
      end)

    refute log =~ sentinel
  end

  test "clip names and video ids never reach the logs", %{conn: conn, user: user} do
    name = "SENTINEL-CLIP-NAME"
    id = "SENTINELx01"
    scope = scope_fixture(user)
    Req.Test.set_req_test_to_shared(%{})
    Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => name}))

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
        Req.Test.stub(Fretmonk.YouTube, fn conn ->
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

  test "audio links and names never reach the logs", %{conn: conn, user: user} do
    url = "https://sentinel-audio.example/SENTINEL-AUDIO-URL.mp3"
    name = "SENTINEL-AUDIO-NAME"
    scope = scope_fixture(user)

    log =
      capture_log([level: :debug], fn ->
        {:ok, view, _} = live(conn, ~p"/exercises/new")

        view
        |> element("#audio-form")
        |> render_submit(%{
          "audio" => %{"url" => url, "start" => "", "end" => "", "name" => name}
        })

        view |> form("#exercise-form", exercise: %{name: "Con audio"}) |> render_submit()

        [exercise] = Exercises.list_exercises(scope)
        {:ok, list, _} = live(conn, ~p"/exercises")
        list |> form("#exercise-filter-form", %{"q" => name}) |> render_change()

        render_hook(view, "delete_impact", %{})
        render_hook(view, "delete_exercise", %{exercise: exercise.id})
      end)

    refute log =~ "SENTINEL-AUDIO"
  end
end
