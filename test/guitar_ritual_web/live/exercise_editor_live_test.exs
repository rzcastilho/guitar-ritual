defmodule GuitarRitualWeb.ExerciseEditorLiveTest do
  # async: false: the failed-save test arms the global fault-injection seam (R-06).
  use GuitarRitualWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import GuitarRitual.ExercisesFixtures

  alias GuitarRitual.Exercises

  describe "new exercise" do
    setup :register_and_sign_in

    setup %{user: user}, do: %{scope: scope_fixture(user)}

    test "renders the defaults", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#exercise-form")
      assert has_element?(view, "#exercise_name[value='']")
      assert has_element?(view, "#exercise_category_technique[checked]")
      assert has_element?(view, "#exercise_default_duration_minutes[value='15']")
      assert has_element?(view, "#exercise_default_start_bpm[value='60']")
      assert has_element?(view, "#exercise_default_target_bpm[value='120']")
      assert has_element?(view, "#back-to-list")
      assert has_element?(view, "#exercise-summary")
      refute has_element?(view, "#delete-exercise")
    end

    test "exactly one category is checked", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      checked =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#exercise-category input[checked]")

      assert Enum.count(checked) == 1
    end

    test "saves with only a name and instructions", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> form("#exercise-form", exercise: %{name: "Spider walk", instructions: "Slowly."})
      |> render_submit()

      assert [exercise] = Exercises.list_exercises(scope)
      assert exercise.name == "Spider walk"
      assert exercise.category == :technique
      assert exercise.default_duration_minutes == 15
      assert exercise.default_start_bpm == 60
      assert exercise.default_target_bpm == 120
      assert has_element?(view, "#exercise-status p")
      assert has_element?(view, "#back-to-list")
      assert_patch(view, ~p"/exercises/#{exercise.id}")
    end

    test "a whitespace-only name is refused next to its field", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view |> form("#exercise-form", exercise: %{name: "   "}) |> render_submit()

      assert has_element?(view, "#exercise_name_error")
      assert has_element?(view, "#exercise_name[aria-invalid]")
      assert Exercises.count_exercises(scope) == 0
    end

    test "no errors before a save attempt", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view |> form("#exercise-form", exercise: %{name: ""}) |> render_change()

      refute has_element?(view, ".field-error")
    end

    for {field, value} <- [
          default_duration_minutes: "7",
          default_duration_minutes: "125",
          default_start_bpm: "39",
          default_start_bpm: "241",
          default_target_bpm: "39",
          default_target_bpm: "60.5"
        ] do
      test "refuses #{field} = #{value} next to its own field", %{conn: conn, scope: scope} do
        {:ok, view, _} = live(conn, ~p"/exercises/new")

        view
        |> form("#exercise-form", exercise: Map.put(%{name: "X"}, unquote(field), unquote(value)))
        |> render_submit()

        assert has_element?(view, "#exercise_#{unquote(field)}_error")
        assert Exercises.count_exercises(scope) == 0
      end
    end

    test "the second save updates instead of creating", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view |> form("#exercise-form", exercise: %{name: "One"}) |> render_submit()
      view |> form("#exercise-form", exercise: %{name: "Two"}) |> render_submit()

      assert [%{name: "Two"}] = Exercises.list_exercises(scope)
    end

    test "warns about a duplicate name but saves", %{conn: conn, scope: scope} do
      exercise_fixture(scope, %{name: "Café Scales"})
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view |> form("#exercise-form", exercise: %{name: "  cafe scales "}) |> render_submit()

      assert has_element?(view, "#exercise-status .exercise-warning")
      assert Exercises.count_exercises(scope) == 2
    end

    test "accepts a start tempo above the target", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> form("#exercise-form",
        exercise: %{name: "Fast", default_start_bpm: "200", default_target_bpm: "100"}
      )
      |> render_submit()

      assert [%{default_start_bpm: 200, default_target_bpm: 100}] =
               Exercises.list_exercises(scope)
    end

    test "renders an XSS-shaped name literally", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      name = "<script>alert(1)</script>"

      html = view |> form("#exercise-form", exercise: %{name: name}) |> render_submit()

      refute html =~ name
      assert html =~ "&lt;script&gt;"
    end

    test "keeps the list query on the back link", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new?q=scale&category=theory")

      assert has_element?(view, "#back-to-list[href='/exercises?category=theory&q=scale']")
    end
  end

  describe "edit exercise" do
    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      %{scope: scope, exercise: exercise_fixture(scope, %{name: "Spider walk"})}
    end

    test "is populated from storage", %{conn: conn, exercise: exercise} do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#exercise_name[value='Spider walk']")
      assert has_element?(view, "#exercise-form[data-baseline]")
      assert has_element?(view, "#unsaved-changes-dialog #unsaved-stay")
      assert has_element?(view, "#unsaved-changes-dialog #unsaved-discard")
    end

    test "saves changes and moves the baseline", %{conn: conn, scope: scope, exercise: exercise} do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view |> form("#exercise-form", exercise: %{default_start_bpm: "80"}) |> render_submit()

      assert Exercises.get_exercise(scope, exercise.id).default_start_bpm == 80
      assert has_element?(view, "#exercise-status p")

      baseline =
        view
        |> element("#exercise-form")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.attribute("data-baseline")
        |> List.first()
        |> Jason.decode!()

      assert baseline["default_start_bpm"] == "80"
    end

    test "missing, malformed and foreign ids give the same 404", %{conn: conn} do
      other = GuitarRitual.AccountsFixtures.user_fixture()
      foreign = exercise_fixture(scope_fixture(other), %{name: "Theirs"})

      for id <- [Ecto.UUID.generate(), "not-a-uuid", foreign.id] do
        assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/#{id}") end
      end
    end
  end

  describe "delete exercise" do
    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      %{scope: scope, exercise: exercise_fixture(scope, %{name: "Spider walk"})}
    end

    test "the dialog names the exercise, escaped", %{conn: conn, scope: scope} do
      xss = exercise_fixture(scope, %{name: "<script>alert(1)</script>"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{xss.id}")

      view |> element("#delete-exercise") |> render_click()

      assert has_element?(view, "#delete-exercise-dialog #cancel-delete")
      assert has_element?(view, "#delete-exercise-dialog #confirm-delete")
      refute has_element?(view, "#delete-exercise-dialog script")
      assert render(view) =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    test "cancel removes nothing", %{conn: conn, scope: scope, exercise: exercise} do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view |> element("#delete-exercise") |> render_click()
      view |> element("#cancel-delete") |> render_click()

      assert Exercises.get_exercise(scope, exercise.id)
      assert has_element?(view, "#exercise-form")
    end

    test "confirm removes and returns to the list with a notice", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}?category=theory&q=spi")

      view |> element("#delete-exercise") |> render_click()
      view |> element("#confirm-delete") |> render_click()

      {path, flash} = assert_redirect(view)
      assert path == "/exercises?category=theory&q=spi"
      assert flash["info"] == "Exercício excluído."
      assert Exercises.get_exercise(scope, exercise.id) == nil
    end

    test "already deleted elsewhere gives the notice", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      :ok = Exercises.delete_exercise(scope, exercise.id)

      view |> element("#delete-exercise") |> render_click()
      view |> element("#confirm-delete") |> render_click()

      {_path, flash} = assert_redirect(view)
      assert flash["info"] == "Este exercício já foi excluído."
    end

    test "a foreign id is a 404", %{conn: conn} do
      other = GuitarRitual.AccountsFixtures.user_fixture()
      foreign = exercise_fixture(scope_fixture(other), %{name: "Theirs"})

      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/#{foreign.id}") end
    end
  end

  describe "resilient saving" do
    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      %{scope: scope, exercise: exercise_fixture(scope, %{name: "Spider walk"})}
    end

    test "a failed save keeps the values, stores nothing and can be retried", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      GuitarRitual.Exercises.FaultInjection.fail_next_save!()

      view
      |> form("#exercise-form", exercise: %{name: "Alternate", instructions: "Slow"})
      |> render_submit()

      assert has_element?(view, "#exercise-alert p")
      assert has_element?(view, "#exercise_name[value='Alternate']")
      assert Exercises.count_exercises(scope) == 1

      view |> form("#exercise-form") |> render_submit()

      refute has_element?(view, "#exercise-alert p")
      assert has_element?(view, "#exercise-status p")
      assert Exercises.count_exercises(scope) == 2
    end

    test "a stale save offers reload, which shows the latest values", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      b |> form("#exercise-form", exercise: %{name: "From B"}) |> render_submit()

      assert has_element?(b, "#stale-exercise-dialog #stale-reload")
      assert has_element?(b, "#exercise-alert p")
      assert Exercises.get_exercise(scope, exercise.id).name == "From A"

      b |> element("#stale-reload") |> render_click()

      assert has_element?(b, "#exercise_name[value='From A']")
      refute has_element?(b, "#exercise-alert p")
    end

    test "overwrite stores this tab's values", %{conn: conn, scope: scope, exercise: exercise} do
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      b |> form("#exercise-form", exercise: %{name: "From B"}) |> render_submit()
      b |> element("#stale-overwrite") |> render_click()

      assert Exercises.get_exercise(scope, exercise.id).name == "From B"
      assert has_element?(b, "#exercise-status p")
    end

    test "tabs that never saved are never warned", %{conn: conn, exercise: exercise} do
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      refute has_element?(b, "#exercise-alert p")
      assert has_element?(a, "#exercise-status p")
    end

    test "deleted elsewhere offers save as new", %{conn: conn, scope: scope, exercise: exercise} do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      :ok = Exercises.delete_exercise(scope, exercise.id)

      view |> form("#exercise-form", exercise: %{name: "Revived"}) |> render_submit()

      assert has_element?(view, "#deleted-elsewhere-back")
      assert has_element?(view, "#save-as-new")

      view |> element("#save-as-new") |> render_click()

      assert [created] = Exercises.list_exercises(scope)
      assert created.name == "Revived"
      assert created.id != exercise.id
      assert_patch(view, ~p"/exercises/#{created.id}")
    end
  end

  test "signed-out visitors are sent to sign in", %{conn: conn} do
    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/exercises/new")
    assert to == "/" or String.starts_with?(to, "/?")
  end
end
