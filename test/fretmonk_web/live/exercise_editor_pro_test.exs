defmodule FretmonkWeb.ExerciseEditorProTest do
  @moduledoc """
  Feature 069, US2 (FR-009, FR-010, FR-015): a save that would change Pro material on a Free
  account is refused as a whole, announced by `#pro-notice` and keeps the typed text; a save that
  keeps the Pro parts as stored goes through, and Pro changes them freely.
  """
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.FreeTierHelpers

  alias Fretmonk.Exercises

  setup :register_and_sign_in

  setup %{user: user} do
    scope = scope_fixture(user)
    %{exercise: exercise} = seed_pro_material(scope)
    set_tier(user, :free)

    %{scope: scope, exercise: Exercises.get_exercise(scope, exercise.id)}
  end

  defp params(exercise, overrides \\ %{}) do
    audio =
      exercise.audio_items
      |> Enum.with_index()
      |> Map.new(fn {item, index} ->
        {Integer.to_string(index),
         %{
           "url" => item.url,
           "start_seconds" => item.start_seconds,
           "end_seconds" => item.end_seconds,
           "name" => item.name,
           "kind" => Atom.to_string(item.kind),
           "loop" => item.loop
         }}
      end)

    Map.merge(
      %{
        "name" => exercise.name,
        "category" => Atom.to_string(exercise.category),
        "default_duration_minutes" => exercise.default_duration_minutes,
        "default_start_bpm" => exercise.default_start_bpm,
        "default_target_bpm" => exercise.default_target_bpm,
        "instructions" => exercise.instructions,
        "audio_items" => audio,
        "fretboard" => Jason.encode!(exercise.fretboard)
      },
      overrides
    )
  end

  defp save(view, params), do: render_hook(view, "save", %{"exercise" => params})

  test "a stale form with a changed audio title is refused and keeps the typed text", %{
    conn: conn,
    scope: scope,
    exercise: exercise
  } do
    {:ok, view, _html} = live(conn, ~p"/exercises/#{exercise.id}")

    changed =
      exercise
      |> params(%{"name" => "Typed name", "instructions" => "Typed instructions"})
      |> put_in(["audio_items", "1", "name"], "Another title")

    save(view, changed)

    assert has_element?(view, "#pro-notice[role=alert]")
    assert has_element?(view, "#exercise_name[value='Typed name']")
    assert render(view) =~ "Typed instructions"

    stored = Exercises.get_exercise(scope, exercise.id)
    assert stored.name == exercise.name
    assert stored.instructions == exercise.instructions
    assert Enum.map(stored.audio_items, & &1.name) == Enum.map(exercise.audio_items, & &1.name)
  end

  test "a stale form with a changed region is refused", %{
    conn: conn,
    scope: scope,
    exercise: exercise
  } do
    {:ok, view, _html} = live(conn, ~p"/exercises/#{exercise.id}")

    moved = put_in(exercise.fretboard, ["region", "position"], 4)
    save(view, params(exercise, %{"fretboard" => Jason.encode!(moved)}))

    assert has_element?(view, "#pro-notice[role=alert]")
    refute has_element?(view, "#fretboard-error")
    assert Exercises.get_exercise(scope, exercise.id).fretboard == exercise.fretboard
  end

  test "an instructions-only save shows no notice and keeps the Pro parts", %{
    conn: conn,
    scope: scope,
    exercise: exercise
  } do
    {:ok, view, _html} = live(conn, ~p"/exercises/#{exercise.id}")

    save(view, params(exercise, %{"instructions" => "Only this changed"}))

    refute has_element?(view, "#pro-notice")

    stored = Exercises.get_exercise(scope, exercise.id)
    assert stored.instructions == "Only this changed"
    assert stored.fretboard == exercise.fretboard
    assert Enum.map(stored.audio_items, & &1.url) == Enum.map(exercise.audio_items, & &1.url)
  end

  test "the notice goes away once the next save succeeds", %{conn: conn, exercise: exercise} do
    {:ok, view, _html} = live(conn, ~p"/exercises/#{exercise.id}")

    changed = params(exercise) |> put_in(["audio_items", "0", "name"], "Another title")
    save(view, changed)
    assert has_element?(view, "#pro-notice")

    save(view, params(exercise, %{"instructions" => "Fixed"}))
    refute has_element?(view, "#pro-notice")
  end

  test "the same stale form saves on Pro", %{
    conn: conn,
    user: user,
    scope: scope,
    exercise: exercise
  } do
    set_tier(user, :pro)
    {:ok, view, _html} = live(conn, ~p"/exercises/#{exercise.id}")

    changed = params(exercise) |> put_in(["audio_items", "1", "name"], "Another title")
    save(view, changed)

    refute has_element?(view, "#pro-notice")

    assert Enum.at(Exercises.get_exercise(scope, exercise.id).audio_items, 1).name ==
             "Another title"
  end

  describe "a new exercise (US4)" do
    @creation_sections [
      "#audio-section",
      "#add-audio",
      "#audio-preview",
      "#exercise-fretboard",
      "#fretboard-editor"
    ]

    defp locked_names(view, selector) do
      view
      |> element(selector)
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.attribute("data-locked-tools")
      |> List.first()
      |> Jason.decode!()
    end

    test "on Free the audio, region, CAGED and drawing tools are announced to the device", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/exercises/new")

      for selector <- @creation_sections, do: assert(has_element?(view, selector))

      for selector <- ["#fretboard-editor", "#audio-preview"] do
        locked = locked_names(view, selector)

        for capability <- ~w(add_backing_audio edit_fretboard_regions edit_caged edit_drawings) do
          assert capability in locked
        end

        # The scale and chord tools are not Pro tools: nothing names them.
        refute Enum.any?(locked, &String.contains?(&1, "scale"))
        refute Enum.any?(locked, &String.contains?(&1, "chord"))
      end
    end

    test "a Pro account's page names no locked tool and renders no Pro tag", %{
      conn: conn,
      scope: scope
    } do
      set_tier(scope, :pro)
      {:ok, view, html} = live(conn, ~p"/exercises/new")

      assert locked_names(view, "#fretboard-editor") == []
      assert locked_names(view, "#audio-preview") == []
      refute html =~ "pro-tag"
      refute has_element?(view, "#pro-notice")
    end
  end
end
