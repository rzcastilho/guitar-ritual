defmodule FretmonkWeb.ExerciseEditorLiveTest do
  # async: false: the failed-save test arms the global fault-injection seam (R-06).
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Repo

  alias Fretmonk.Exercises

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

    test "lays out the form, steppers, category chips and summary card", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "div.exercise-editor > form#exercise-form")
      assert has_element?(view, "div.exercise-editor > aside#exercise-summary.card")

      assert has_element?(
               view,
               "fieldset#exercise-category label.category-option.chip",
               "Técnica"
             )

      assert has_element?(
               view,
               "#stepper-duration #exercise_default_duration_minutes[type=number]"
             )

      assert has_element?(view, "#stepper-start-bpm #stepper-start-bpm-increase")
      assert has_element?(view, "#stepper-target-bpm #stepper-target-bpm-decrease")
      assert has_element?(view, "#exercise-save-indicator[data-view-href='/exercises']")

      assert has_element?(
               view,
               "#exercise-editor-header .page-header-aside button#save-exercise.primary-button[form='exercise-form']"
             )

      assert has_element?(view, "#exercise-editor-header .page-header-aside a#cancel-exercise")
      assert has_element?(view, "#exercise-form #exercise-info.card #exercise-info-heading")
      assert has_element?(view, "#exercise-form #clips-section.card")
      refute has_element?(view, "div.form-actions button#save-exercise")
      assert has_element?(view, "#summary-clips-count", "0")

      assert has_element?(
               view,
               "#exercise-summary #summary-block.plan-block-preview #summary-duration"
             )

      assert has_element?(view, "table#summary-material caption")
      refute has_element?(view, "table#summary-material[hidden]")
    end

    test "has one instructions label, no separate hint, and a short minutes unit", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "label[for='exercise_instructions']")
      refute has_element?(view, "#exercise_instructions_hint")
      refute has_element?(view, "#exercise_instructions[aria-describedby]")
      assert has_element?(view, "#stepper-duration .stepper-unit", "min")
    end

    test "the clip URL hint spans the fields row and is linked to the URL input", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      html = view |> element("#clips-section") |> render()
      document = LazyHTML.from_fragment(html)

      assert document
             |> LazyHTML.query("fieldset.clip-fields > p#clip_url_hint.field-hint")
             |> Enum.count() == 1

      assert document |> LazyHTML.query(".clip-fields .field > p.field-hint") |> Enum.count() == 0
      assert has_element?(view, "#clip_url[aria-describedby~='clip_url_hint']")
    end

    test "every field label of the editor is a .field-label", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for selector <- [
            "label.field-label[for='exercise_name']",
            "#exercise-category legend.field-label",
            "#stepper-duration label.field-label",
            "label.field-label[for='exercise_instructions']",
            "#clip-fields legend.field-label",
            "label.field-label[for='clip_url']"
          ] do
        assert has_element?(view, selector), "missing #{selector}"
      end
    end

    test "an empty name is reported below the field", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view |> form("#exercise-form", exercise: %{name: "  "}) |> render_submit()

      assert has_element?(view, "#exercise_name[aria-invalid=true]")
      assert has_element?(view, "#exercise_name_error")
      assert_push_event(view, "exercise:save_result", %{status: "invalid"})
    end

    test "a stepper error carries aria-invalid", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> form("#exercise-form", exercise: %{name: "A", default_duration_minutes: "7"})
      |> render_submit()

      assert has_element?(view, "#exercise_default_duration_minutes[aria-invalid=true]")
      assert has_element?(view, "#exercise_default_duration_minutes_error")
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
      assert_push_event(view, "exercise:save_result", %{status: "saved"})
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

    test "keeps the origin filter on the back link, and drops an unknown one (#64)", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new?origin=mine")
      assert has_element?(view, "#back-to-list[href='/exercises?origin=mine']")

      {:ok, view, _} = live(conn, ~p"/exercises/new?origin=bogus")
      assert has_element?(view, "#back-to-list[href='/exercises']")
    end

    test "the list's links carry the origin filter", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, list, _} = live(conn, ~p"/exercises?origin=mine")

      assert has_element?(
               list,
               "#edit-#{exercise.id}[href='/exercises/#{exercise.id}?origin=mine']"
             )

      assert has_element?(list, "#new-exercise[href='/exercises/new?origin=mine']")
    end
  end

  describe "from the plan library" do
    setup :register_and_sign_in

    setup %{user: user}, do: %{scope: scope_fixture(user)}

    test "back goes to the plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new?from=plan")

      assert has_element?(view, "#back-to-list[href='/plan']")
    end

    test "a successful first save returns to the plan", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new?from=plan")

      view
      |> form("#exercise-form", exercise: %{name: "From the plan", category: "technique"})
      |> render_submit()

      assert_redirect(view, "/plan")
      assert [%{name: "From the plan"}] = Exercises.list_exercises(scope)
    end

    test "any other value is ignored", %{conn: conn} do
      for value <- ["//evil.example", "/plan", "PLAN", "plan/../x", ""] do
        {:ok, view, _} = live(conn, "/exercises/new?" <> URI.encode_query(%{"from" => value}))
        assert has_element?(view, "#back-to-list[href='/exercises']")
      end
    end

    test "is not carried by an existing exercise", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}?from=plan")

      assert has_element?(view, "#back-to-list[href='/exercises']")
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
      assert_push_event(view, "exercise:save_result", %{status: "saved"})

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
      other = Fretmonk.AccountsFixtures.user_fixture()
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

    test "the editor renders the two-press button and no dialog", %{
      conn: conn,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#delete-exercise[data-two-press-delete][data-state=idle]")
      refute has_element?(view, "#delete-exercise-dialog")
      refute has_element?(view, "#confirm-delete")
    end

    test "the delete button is an outline at rest and sits first in the actions row, apart from save (#52)",
         %{
           conn: conn,
           exercise: exercise
         } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#delete-exercise.outline-button")
      refute has_element?(view, "#delete-exercise.block-action-danger")

      buttons =
        view
        |> element("form .form-actions")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("button")
        |> LazyHTML.attribute("id")

      assert List.first(buttons) == "delete-exercise"
      assert List.last(buttons) == "save-exercise-bottom"
    end

    test "the alert and status regions stay in the DOM with their roles", %{
      conn: conn,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#exercise-alert[role=alert]")
      assert has_element?(view, "#exercise-status[role=status]")
    end

    test "a new exercise has no delete button", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      refute has_element?(view, "#delete-exercise")
    end

    test "the button's label names the exercise, escaped", %{conn: conn, scope: scope} do
      xss = exercise_fixture(scope, %{name: "<script>alert(1)</script>"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{xss.id}")

      refute has_element?(view, "#exercise-form script")
      assert render(view) =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    test "delete_impact states how many blocks use the exercise", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      render_hook(view, "delete_impact", %{})
      assert_reply(view, %{impact: nil})

      plan = Fretmonk.PlansFixtures.plan_fixture(scope)
      block_fixture = &Fretmonk.PlansFixtures.block_fixture(scope, plan, exercise, &1)
      block_fixture.(%{day: 1})

      render_hook(view, "delete_impact", %{})
      assert_reply(view, %{impact: "usado em 1 bloco"})

      block_fixture.(%{day: 2})
      block_fixture.(%{day: 3})

      render_hook(view, "delete_impact", %{})
      assert_reply(view, %{impact: "usado em 3 blocos"})
    end

    test "delete_exercise removes, flashes and returns to the list", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}?category=theory&q=spi")

      render_hook(view, "delete_exercise", %{})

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

      render_hook(view, "delete_exercise", %{})

      {_path, flash} = assert_redirect(view)
      assert flash["info"] == "Este exercício já foi excluído."
    end

    test "a failed delete replies failed and keeps the exercise", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      Fretmonk.Exercises.FaultInjection.fail_next!(:exercise_delete)
      render_hook(view, "delete_exercise", %{})

      assert_reply(view, %{status: "failed", message: message})
      assert is_binary(message)
      assert Exercises.get_exercise(scope, exercise.id)
      assert has_element?(view, "#exercise-form")
    end

    test "a foreign id is a 404", %{conn: conn} do
      other = Fretmonk.AccountsFixtures.user_fixture()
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
      Fretmonk.Exercises.FaultInjection.fail_next_save!()

      view
      |> form("#exercise-form", exercise: %{name: "Alternate", instructions: "Slow"})
      |> render_submit()

      assert_push_event(view, "exercise:save_result", %{status: "failed"})
      refute has_element?(view, "#exercise-alert p")
      assert has_element?(view, "#exercise_name[value='Alternate']")
      assert has_element?(view, "#exercise_instructions", "Slow")
      assert Exercises.count_exercises(scope) == 1

      view |> form("#exercise-form") |> render_submit()

      assert_push_event(view, "exercise:save_result", %{status: "saved"})
      assert Exercises.count_exercises(scope) == 2
    end

    test "the save indicator sits in the bottom row and the old saved paragraph is gone", %{
      conn: conn,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, ".form-actions > #exercise-save-indicator")

      view |> form("#exercise-form", exercise: %{name: "Renamed"}) |> render_submit()

      refute has_element?(view, "#exercise-status p")
    end

    test "invalid input and a deleted exercise report their own result", %{
      conn: conn,
      scope: scope,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view |> form("#exercise-form", exercise: %{name: "   "}) |> render_submit()
      assert_push_event(view, "exercise:save_result", %{status: "invalid"})

      :ok = Exercises.delete_exercise(scope, exercise.id)
      view |> form("#exercise-form", exercise: %{name: "Gone"}) |> render_submit()
      assert_push_event(view, "exercise:save_result", %{status: "deleted_elsewhere"})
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
      assert_push_event(b, "exercise:save_result", %{status: "stale"})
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
      assert_push_event(b, "exercise:save_result", %{status: "saved"})
    end

    test "tabs that never saved are never warned", %{conn: conn, exercise: exercise} do
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      refute has_element?(b, "#exercise-alert p")
      assert_push_event(a, "exercise:save_result", %{status: "saved"})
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

  describe "adding clips" do
    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Looked up"}))
      %{scope: scope_fixture(user)}
    end

    @link "https://youtu.be/dQw4w9WgXcQ"

    defp default_name(n),
      do: Gettext.dgettext(FretmonkWeb.Gettext, "default", "clip.default_name", n: n)

    defp add_clip(view, attrs \\ %{}) do
      clip = Map.merge(%{"url" => @link, "start" => "", "end" => "1:00", "name" => ""}, attrs)
      view |> element("#clip-form") |> render_submit(%{"clip" => clip})
    end

    test "starts empty", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#clips-section")
      assert has_element?(view, "#clips-empty")
      assert has_element?(view, "#clip-form")
      assert has_element?(view, "#clip_url")
      assert has_element?(view, "#clip_start")
      assert has_element?(view, "#clip_end")
      assert has_element?(view, "#clip_name")
      assert has_element?(view, "#add-clip")
      refute has_element?(view, ".clip-row")
    end

    test "add appends a row, clears the form and moves focus", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"start" => "0:00"})

      assert has_element?(view, "#clip-list .clip-row")
      assert has_element?(view, ".clip-row .clip-times", "0:00–1:00")
      assert has_element?(view, ".clip-row .clip-duration", "1:00")
      refute has_element?(view, "#clips-empty")
      assert has_element?(view, "#clip_url[value='']")
      assert has_element?(view, "#clip_end[value='']")
      assert has_element?(view, "#clip-status p")
      assert_push_event(view, "clip:focus", %{id: "clip_url"})
      assert Exercises.count_exercises(scope) == 0
    end

    test "a typed name is kept; an unnamed clip shows the video title", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"name" => "Intro riff"})
      add_clip(view)
      render_async(view)

      assert has_element?(view, ".clip-name", "Intro riff")
      assert has_element?(view, ".clip-name", "Looked up")
    end

    test "without a name or a title a clip shows Clip n by its place", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"name" => "Intro riff"})
      add_clip(view)
      render_async(view)

      assert has_element?(view, ".clip-name", "Intro riff")
      assert has_element?(view, ".clip-name", default_name(2))
    end

    test "a clip needs only its link: no start, no end, no name (#70)", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"end" => ""})
      render_async(view)

      assert has_element?(view, ".clip-name", default_name(1))

      assert has_element?(
               view,
               ".clip-interval",
               Gettext.dgettext(FretmonkWeb.Gettext, "default", "clip.interval.whole")
             )

      refute has_element?(view, ".clip-duration")
    end

    test "the same video can be added twice", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view)
      add_clip(view, %{"start" => "0:10", "end" => "0:20"})

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(".clip-row")
             |> Enum.count() == 2
    end

    test "the lookup updates the row status", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view)
      render_async(view)

      assert has_element?(view, ".clip-row[data-status='available']")
      assert has_element?(view, ".clip-row .clip-thumb img[alt='']")
    end

    test "an unavailable video keeps its row", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view)
      render_async(view)

      assert has_element?(view, ".clip-row[data-status='unavailable']")
    end

    test "a refused add shows the errors and keeps the typed values", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"url" => "nope", "end" => "1:00"})

      refute has_element?(view, ".clip-row")
      assert has_element?(view, "#clip_url_error")
      assert has_element?(view, "#clip_url[aria-invalid]")
      assert has_element?(view, "#clip_end[value='1:00']")
      assert_push_event(view, "clip:focus_invalid", %{})
    end

    test "each invalid field gets its own message beside it and nothing is added", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"url" => "https://example.com/x", "start" => "2:7x", "end" => "9:9"})

      refute has_element?(view, ".clip-row")
      assert has_element?(view, "#clip_url_error.field-error")
      assert has_element?(view, "#clip_start_error.field-error")
      assert has_element?(view, "#clip_end_error.field-error")
      refute has_element?(view, "#clip_name_error")

      assert has_element?(
               view,
               "#clip_url[aria-invalid='true'][aria-describedby~='clip_url_error']"
             )

      assert has_element?(view, "#clip_start[aria-invalid='true']")
      assert has_element?(view, "#clip_start[value='2:7x']")
      assert has_element?(view, "#clip_url[value='https://example.com/x']")
      assert_push_event(view, "clip:focus_invalid", %{})
      refute has_element?(view, "#exercise-status p")
    end

    test "an end before the start is reported on the end field", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"start" => "1:30", "end" => "1:00"})

      refute has_element?(view, ".clip-row")
      assert has_element?(view, "#clip_end_error")
      refute has_element?(view, "#clip_start_error")
      assert has_element?(view, "#clip_start[value='1:30']")
    end

    test "a refusal leaves the clips already in the list", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"name" => "Kept"})
      add_clip(view, %{"end" => "x"})

      assert has_element?(view, ".clip-row", "Kept")
      assert has_element?(view, "#clip_end_error")

      assert render(view)
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(".clip-row")
             |> Enum.count() == 1
    end

    test "errors show only after an attempt, then follow the typing", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#clip-form")
      |> render_change(%{"clip" => %{"url" => "nope", "end" => "x"}})

      refute has_element?(view, ".field-error")
      assert has_element?(view, "#clip_url[value='nope']")

      add_clip(view, %{"url" => "nope", "end" => "x"})
      assert has_element?(view, "#clip_url_error")
      assert has_element?(view, "#clip_end_error")

      view
      |> element("#clip-form")
      |> render_change(%{"clip" => %{"url" => @link, "end" => "x"}})

      refute has_element?(view, "#clip_url_error")
      assert has_element?(view, "#clip_end_error")
    end

    test "clips are stored on the first save and restored on reopen", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_clip(view, %{"start" => "2:15", "end" => "3:00"})
      add_clip(view, %{"name" => "Second"})

      view |> form("#exercise-form", exercise: %{name: "With clips"}) |> render_submit()

      assert [exercise] = Exercises.list_exercises(scope)
      stored = Exercises.get_exercise(scope, exercise.id)

      assert Enum.map(stored.clips, &{&1.video_id, &1.start_seconds, &1.end_seconds, &1.name}) ==
               [{"dQw4w9WgXcQ", 135, 180, nil}, {"dQw4w9WgXcQ", nil, 60, "Second"}]

      {:ok, reopened, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(reopened, ".clip-row .clip-times", "2:15–3:00")
      assert has_element?(reopened, ".clip-row .clip-duration", "0:45")
      assert has_element?(reopened, ".clip-name", "Second")
    end

    test "saving an exercise with no clips leaves none", %{conn: conn, scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(1))
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, ".clip-row")
      view |> form("#exercise-form", exercise: %{name: "Renamed"}) |> render_submit()

      assert Exercises.get_exercise(scope, exercise.id).clips |> length() == 1
    end
  end

  describe "loop and remove clips" do
    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Looked up"}))
      %{scope: scope_fixture(user)}
    end

    defp clip_keys(view) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(".clip-row")
      |> Enum.map(fn row ->
        row |> LazyHTML.attribute("id") |> List.first() |> String.replace_prefix("clip-row-", "")
      end)
    end

    defp toggle_loop(view, index) do
      key = view |> clip_keys() |> Enum.at(index)
      view |> element("#clip-loop-#{key}") |> render_click()
    end

    test "a new clip has loop off", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)

      [key] = clip_keys(view)
      assert has_element?(view, "#clip-loop-#{key}")
      assert has_element?(view, "#clip-loop-#{key}.chip[aria-pressed='false']")
      assert has_element?(view, "#clip-loop-#{key}[aria-describedby='clip-name-#{key}']")
    end

    test "toggling loop syncs by key and neither adds nor drops clips", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)
      add_clip(view)
      [first, second] = clip_keys(view)

      toggle_loop(view, 0)

      assert clip_keys(view) == [first, second]
      assert has_element?(view, "#clip-loop-#{first}[aria-pressed='true']")
      refute has_element?(view, "#clip-loop-#{second}[aria-pressed='true']")
    end

    test "loop is stored on save and restored on reopen", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)
      add_clip(view, %{"start" => "0:10", "end" => "0:20"})
      toggle_loop(view, 0)
      view |> form("#exercise-form", exercise: %{name: "Looping"}) |> render_submit()

      assert [exercise] = Exercises.list_exercises(scope)

      assert Enum.map(Exercises.get_exercise(scope, exercise.id).clips, & &1.loop) == [
               true,
               false
             ]

      {:ok, reopened, _} = live(conn, ~p"/exercises/#{exercise.id}")
      [first, second] = clip_keys(reopened)
      assert has_element?(reopened, "#clip-loop-#{first}[aria-pressed='true']")
      refute has_element?(reopened, "#clip-loop-#{second}[aria-pressed='true']")
    end

    test "removing a clip keeps the order of the others and announces it", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view, %{"name" => "A"})
      add_clip(view, %{"name" => "B"})
      add_clip(view, %{"name" => "C"})
      [first, second, third] = clip_keys(view)

      view |> element("#clip-remove-#{second}") |> render_click()

      assert clip_keys(view) == [first, third]
      assert has_element?(view, "#clip-status p")
      assert render(view) =~ "B"
      expected = "clip-remove-#{third}"
      assert_push_event(view, "clip:focus", %{id: ^expected})
    end

    test "focus goes to the previous remove button, then to the link field", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)
      add_clip(view)
      [first, second] = clip_keys(view)

      view |> element("#clip-remove-#{second}") |> render_click()
      expected = "clip-remove-#{first}"
      assert_push_event(view, "clip:focus", %{id: ^expected})

      view |> element("#clip-remove-#{first}") |> render_click()
      assert_push_event(view, "clip:focus", %{id: "clip_url"})
      assert has_element?(view, "#clips-empty")
    end

    test "an unknown key is a no-op", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)
      before = clip_keys(view)

      render_click(view, "remove_clip", %{"key" => "c-missing"})

      assert clip_keys(view) == before
    end

    test "removing is stored on save", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view, %{"name" => "A"})
      add_clip(view, %{"name" => "B"})
      [first, _second] = clip_keys(view)
      view |> element("#clip-remove-#{first}") |> render_click()
      view |> form("#exercise-form", exercise: %{name: "Removing"}) |> render_submit()

      assert [exercise] = Exercises.list_exercises(scope)
      assert Enum.map(Exercises.get_exercise(scope, exercise.id).clips, & &1.name) == ["B"]
    end

    test "Clip n follows the place in the list after a remove", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)
      add_clip(view)
      render_async(view)
      [first, _second] = clip_keys(view)

      view |> element("#clip-remove-#{first}") |> render_click()
      add_clip(view)
      render_async(view)

      names =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query(".clip-name")
        |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

      assert names == [default_name(1), default_name(2)]
    end

    test "at 20 clips add is disabled, forged adds are refused and removing re-enables",
         %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      for _ <- 1..20, do: add_clip(view)

      assert has_element?(view, "#add-clip[disabled]")
      assert has_element?(view, "#clips-limit-notice")

      add_clip(view)
      assert length(clip_keys(view)) == 20

      [first | _] = clip_keys(view)
      view |> element("#clip-remove-#{first}") |> render_click()

      refute has_element?(view, "#add-clip[disabled]")
      refute has_element?(view, "#clips-limit-notice")
    end
  end

  describe "unavailable and unknown videos" do
    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      %{scope: scope_fixture(user)}
    end

    defp add_link(view, id, attrs \\ %{}) do
      clip =
        Map.merge(
          %{"url" => "https://youtu.be/#{id}", "start" => "", "end" => "1:00", "name" => ""},
          attrs
        )

      view |> element("#clip-form") |> render_submit(%{"clip" => clip})
    end

    defp row_key(view, index), do: view |> clip_keys() |> Enum.at(index)

    for status <- [401, 404] do
      test "a #{status} answer marks the clip unavailable with a way to open it", %{conn: conn} do
        Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, unquote(status), ""))
        {:ok, view, _} = live(conn, ~p"/exercises/new")

        add_link(view, "unavail0001")
        render_async(view)
        key = row_key(view, 0)

        assert has_element?(view, "#clip-row-#{key}[data-status='unavailable']")
        assert has_element?(view, "#clip-row-#{key} .clip-unavailable")
        refute has_element?(view, "#clip-row-#{key} .clip-title")

        assert has_element?(
                 view,
                 "#clip-open-#{key}[href='https://www.youtube.com/watch?v=unavail0001'][target='_blank'][rel~='noopener']"
               )

        assert has_element?(view, "#clip-remove-#{key}")
      end
    end

    test "an available clip has neither the mark nor the link", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Fine"}))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_link(view, "fine0000001")
      render_async(view)

      refute has_element?(view, ".clip-unavailable")
      refute has_element?(view, "[id^='clip-open-']")
    end

    test "a slow platform degrades to unknown after the add returned", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, fn conn ->
        Process.sleep(1_000)
        Req.Test.json(conn, %{"title" => "Late"})
      end)

      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_link(view, "slowvid0001")
      assert has_element?(view, ".clip-row[data-status='unknown']")

      render_async(view, 3_000)

      assert has_element?(view, ".clip-row[data-status='unknown']")
      refute has_element?(view, ".clip-unavailable")
      refute has_element?(view, ".clip-title")
    end

    test "a server error is unknown, not unavailable", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 500, ""))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_link(view, "brokenx0001")
      render_async(view)

      assert has_element?(view, ".clip-row[data-status='unknown']")
      refute has_element?(view, ".clip-unavailable")
    end

    test "opening a stored exercise looks each distinct video up once", %{
      conn: conn,
      scope: scope
    } do
      test_pid = self()

      Req.Test.stub(Fretmonk.YouTube, fn conn ->
        send(test_pid, {:lookup, conn.params["url"] || conn.query_string})
        Plug.Conn.send_resp(conn, 404, "")
      end)

      clip = fn id, name ->
        %{"video_id" => id, "start_seconds" => 0, "end_seconds" => 30, "name" => name}
      end

      {:ok, exercise, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          Map.put(exercise_attrs_with_clips(0), "clips", %{
            "0" => clip.("aaaaaaaaaaa", "A"),
            "1" => clip.("aaaaaaaaaaa", "B"),
            "2" => clip.("bbbbbbbbbbb", "C")
          })
        )

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      render_async(view)

      assert has_element?(view, ".clip-row[data-status='unavailable']", "C")
      assert_received {:lookup, _}
      assert_received {:lookup, _}
      refute_received {:lookup, _}
    end

    test "a clip name and a video title are rendered as text", %{conn: conn} do
      xss = "<script>alert(1)</script>"
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => xss}))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_link(view, "fine0000001", %{"name" => "<img src=x onerror=alert(1)>"})
      render_async(view)

      html = render(view)
      refute html =~ "<script>alert"
      refute html =~ "<img src=x"
      assert has_element?(view, ".clip-name", "<img src=x onerror=alert(1)>")
    end

    test "recover rebuilds the fields and the clip list and starts the lookups", %{conn: conn} do
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      params = %{
        "name" => "Recovered",
        "clips" => %{
          "0" => %{
            "key" => "c-recovered-1",
            "video_id" => "unavail0001",
            "start_seconds" => "5",
            "end_seconds" => "65",
            "name" => "Kept",
            "loop" => "true"
          },
          "1" => %{"key" => "c-bad", "video_id" => "short", "start_seconds" => "x"},
          "2" => %{
            "key" => "c-bare",
            "video_id" => "unavail0002",
            "start_seconds" => "",
            "end_seconds" => "",
            "name" => ""
          }
        }
      }

      render_hook(view, "recover", %{"exercise" => params})
      render_async(view)

      assert has_element?(view, "#clip-row-c-recovered-1[data-status='unavailable']")
      assert has_element?(view, "#clip-loop-c-recovered-1[aria-pressed='true']")
      assert has_element?(view, "#exercise_name[value='Recovered']")
      assert clip_keys(view) == ["c-recovered-1", "c-bare"]

      render_hook(view, "recover", %{"exercise" => %{"name" => "Recovered"}})
      assert clip_keys(view) == []
      assert has_element?(view, "#clips-empty")
    end
  end

  describe "clip preview" do
    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Looked up"}))
      %{scope: scope_fixture(user)}
    end

    test "the preview container is a client-only hook", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(
               view,
               "#clips-section #clip-preview[phx-hook='ClipPreview'][phx-update='ignore'][hidden]"
             )
    end

    test "toggle_clip_loop flips the draft flag of that clip only and ignores unknown keys",
         %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)
      add_clip(view)
      [first, second] = clip_keys(view)

      view |> element("#clip-loop-#{first}") |> render_click()
      assert has_element?(view, "#clip-loop-#{first}[aria-pressed='true']")
      assert has_element?(view, "input[name='exercise[clips][0][loop]'][value='true']")
      assert has_element?(view, "#clip-loop-#{second}[aria-pressed='false']")

      render_hook(view, "toggle_clip_loop", %{"key" => "nope"})
      assert clip_keys(view) == [first, second]
      assert has_element?(view, "#clip-loop-#{first}[aria-pressed='true']")
    end

    test "a failed add fills #clip-alert and the next validate clears it", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view, %{"url" => "nope"})

      assert has_element?(view, "#clip_url_error")
      assert has_element?(view, "#clip-alert[role='alert']", ~r/\S/)

      view |> element("#clip-form") |> render_change(%{"clip" => %{"url" => ""}})
      refute has_element?(view, "#clip-alert", ~r/\S/)
    end

    test "rows have no per-row preview button", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view, %{"name" => "Solo"})

      [key] = clip_keys(view)
      refute has_element?(view, "#clip-preview-#{key}")
      refute has_element?(view, "[data-clip-preview]")
    end
  end

  describe "ownership and stale versions with clips" do
    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Looked up"}))
      %{scope: scope_fixture(user)}
    end

    test "a foreign exercise with clips is not found", %{conn: conn} do
      foreign =
        Fretmonk.AccountsFixtures.user_fixture()
        |> scope_fixture()
        |> then(&Exercises.create_exercise(&1, exercise_attrs_with_clips(2)))
        |> then(fn {:ok, exercise, _} -> exercise end)

      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/#{foreign.id}") end
    end

    test "forged clip identifiers in a save are ignored", %{conn: conn, scope: scope} do
      other = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())
      {:ok, theirs, _} = Exercises.create_exercise(other, exercise_attrs_with_clips(1))
      [their_clip] = theirs.clips

      {:ok, view, _} = live(conn, ~p"/exercises/new")
      add_clip(view)

      [key] = clip_keys(view)

      view
      |> element("#exercise-form")
      |> render_submit(%{
        "exercise" => %{
          "name" => "Mine",
          "clips" => %{
            "0" => %{
              "key" => key,
              "id" => their_clip.id,
              "exercise_id" => theirs.id,
              "position" => "9"
            }
          }
        }
      })

      [mine] = Exercises.list_exercises(scope)
      stored = Exercises.get_exercise(scope, mine.id)
      assert [%{position: 0} = clip] = stored.clips
      assert clip.id != their_clip.id
      assert [%{id: id}] = Exercises.get_exercise(other, theirs.id).clips
      assert id == their_clip.id
    end

    test "a clip-only change elsewhere makes this editor's save stale; overwrite replaces clips",
         %{conn: conn, scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_clips(2))

      {:ok, first, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, second, _} = live(conn, ~p"/exercises/#{exercise.id}")

      [gone | _] = clip_keys(second)
      second |> element("#clip-remove-#{gone}") |> render_click()
      second |> form("#exercise-form") |> render_submit()
      assert length(Exercises.get_exercise(scope, exercise.id).clips) == 1

      first |> form("#exercise-form", exercise: %{instructions: "Mine"}) |> render_submit()
      assert has_element?(first, "#stale-exercise-dialog")
      assert length(Exercises.get_exercise(scope, exercise.id).clips) == 1

      first |> element("#stale-overwrite") |> render_click()

      stored = Exercises.get_exercise(scope, exercise.id)
      assert length(stored.clips) == 2
      assert stored.instructions == "Mine"
    end
  end

  test "signed-out visitors are sent to sign in", %{conn: conn} do
    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/exercises/new")
    assert to == "/sign-in" or String.starts_with?(to, "/sign-in?")
  end

  describe "template view" do
    setup :register_and_sign_in

    setup do
      %{template: template_fixture()}
    end

    test "shows the read-only contents and no editing controls", %{conn: conn, template: t} do
      {:ok, view, _} = live(conn, ~p"/exercises/#{t.id}?q=abc")

      for id <-
            ~w(template-view template-origin template-name template-category template-duration
               template-tempos template-instructions template-customize template-back) do
        assert has_element?(view, "##{id}"), id
      end

      assert has_element?(view, "#template-name", t.name)

      assert has_element?(
               view,
               "#template-customize[href='/exercises/new?q=abc&template=#{t.id}']"
             )

      assert has_element?(view, "#template-back[href='/exercises?q=abc']")

      for id <- ~w(exercise-form delete-exercise clips-section exercise-summary) do
        refute has_element?(view, "##{id}"), id
      end

      refute has_element?(view, "main form")
      refute has_element?(view, "main button[type=submit]")
    end

    test "every mutating event is refused and changes nothing", %{conn: conn, template: t} do
      {:ok, view, _} = live(conn, ~p"/exercises/#{t.id}")

      events = [
        {"save", %{"exercise" => %{"name" => "Hacked"}}},
        {"validate", %{"exercise" => %{"name" => "Hacked"}}},
        {"delete_exercise", %{}},
        {"delete_impact", %{}},
        {"add_clip", %{"clip" => %{"url" => "https://youtu.be/dQw4w9WgXcQ"}}},
        {"remove_clip", %{"key" => "c-1"}},
        {"overwrite", %{}},
        {"save_as_new", %{}},
        {"made_up_event", %{}}
      ]

      for {event, params} <- events do
        html = render_hook(view, event, params)
        assert html =~ "não podem ser alterados"
        assert has_element?(view, "#flash-info")
        assert has_element?(view, "#template-view")
      end

      assert Repo.get!(Fretmonk.Exercises.Exercise, t.id) == t
    end

    test "hidden, unknown and malformed ids are not found", %{conn: conn} do
      hidden = hidden_template_fixture()

      for id <- [hidden.id, Ecto.UUID.generate(), "not-a-uuid"] do
        assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/#{id}") end
      end
    end
  end

  describe "template view material (033)" do
    setup :register_and_sign_in

    test "shows clips, audio, tablature and diagram read-only", %{conn: conn} do
      item =
        Fretmonk.TemplateMaterialFixtures.template_with_material_attrs(%{"key" => "view-mat"})

      {:ok, _} = Fretmonk.Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
      t = Repo.get_by!(Exercises.Exercise, team_key: "view-mat")

      {:ok, view, _} = live(conn, ~p"/exercises/#{t.id}")

      for id <- ~w(template-material template-clip-list template-audio-list template-tablature
                   template-fretboard) do
        assert has_element?(view, "##{id}")
      end

      assert has_element?(view, "#template-clip-list .clip-row", "Shape E")
      assert has_element?(view, "#template-audio-list .audio-row", "Backing in A")
      refute has_element?(view, "#template-material input")
      refute has_element?(view, "#template-material .clip-remove")
      refute has_element?(view, "#template-material .audio-remove")
      refute has_element?(view, "#template-material button.chip")
    end

    test "has no material section for a template without material", %{conn: conn} do
      t = template_fixture()
      {:ok, view, _} = live(conn, ~p"/exercises/#{t.id}")

      assert has_element?(view, "#template-view")
      refute has_element?(view, "#template-material")
      refute has_element?(view, "#template-clip-list")
      refute has_element?(view, "#template-tablature")
    end
  end

  describe "customize a template" do
    setup :register_and_sign_in

    setup %{user: user} do
      %{scope: scope_fixture(user), template: template_fixture(%{default_duration_minutes: 15})}
    end

    defp baseline(view) do
      view
      |> element("#exercise-form")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.attribute("data-baseline")
      |> List.first()
      |> Jason.decode!()
    end

    test "pre-fills the form and stores nothing before save", %{
      conn: conn,
      scope: scope,
      template: t
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/new?template=#{t.id}")

      assert has_element?(view, "#exercise-form")
      assert has_element?(view, "#exercise_name[value='#{t.name}']")
      assert has_element?(view, "#exercise_category_#{t.category}[checked]")
      assert has_element?(view, "#exercise_default_duration_minutes[value='15']")
      assert has_element?(view, "#exercise_default_start_bpm[value='#{t.default_start_bpm}']")
      assert has_element?(view, "#exercise_default_target_bpm[value='#{t.default_target_bpm}']")
      assert has_element?(view, "#exercise_instructions", t.instructions)
      refute has_element?(view, "#delete-exercise")
      refute has_element?(view, "#clips li")

      assert Exercises.list_exercises(scope) == []
      assert Repo.aggregate(Exercises.Exercise, :count) == 1
    end

    test "an unchanged form is its own baseline", %{conn: conn, template: t} do
      {:ok, view, _} = live(conn, ~p"/exercises/new?template=#{t.id}")

      assert %{"name" => name, "default_duration_minutes" => "15"} = baseline(view)
      assert name == t.name
      assert has_element?(view, "#unsaved-changes-dialog #unsaved-discard")
    end

    test "saving creates the user's own exercise and a second save updates it", %{
      conn: conn,
      scope: scope,
      user: user,
      template: t
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/new?template=#{t.id}")

      view
      |> form("#exercise-form", exercise: %{default_duration_minutes: "10"})
      |> render_submit()

      [own] = Exercises.list_exercises(scope)
      assert_patch(view, ~p"/exercises/#{own.id}")
      assert own.user_id == user.id
      assert is_nil(own.team_key)
      assert own.default_duration_minutes == 10
      assert own.name == t.name
      assert has_element?(view, "#delete-exercise")

      view
      |> form("#exercise-form", exercise: %{default_duration_minutes: "20"})
      |> render_submit()

      assert [again] = Exercises.list_exercises(scope)
      assert again.id == own.id
      assert again.default_duration_minutes == 20
      assert baseline(view)["default_duration_minutes"] == "20"

      assert Repo.get!(Exercises.Exercise, t.id) == t
    end

    test "the saved copy records its template, and the list shows both (#64)", %{
      conn: conn,
      scope: scope,
      template: t
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/new?template=#{t.id}")
      view |> form("#exercise-form") |> render_submit()

      [own] = Exercises.list_exercises(scope)
      assert own.template_id == t.id

      {:ok, list, _} = live(conn, ~p"/exercises")

      assert has_element?(
               list,
               "#exercises-mine #exercises-#{own.id} .exercise-row-meta",
               "personalizado a partir de um modelo"
             )

      assert has_element?(
               list,
               "#exercises-templates #exercises-#{t.id} .exercise-row-meta",
               "você tem uma versão sua"
             )
    end

    test "Customize holds the template material; Save stores it and Cancel stores nothing", %{
      conn: conn,
      scope: scope
    } do
      item =
        Fretmonk.TemplateMaterialFixtures.template_with_material_attrs(%{"key" => "cust-mat"})

      {:ok, _} = Fretmonk.Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
      t = Repo.get_by!(Exercises.Exercise, team_key: "cust-mat")

      {:ok, view, _} = live(conn, ~p"/exercises/new?template=#{t.id}")

      refute has_element?(view, "#clips-empty")
      assert has_element?(view, ".clip-row")
      assert has_element?(view, ".audio-row")
      assert Exercises.list_exercises(scope) == []

      view |> form("#exercise-form") |> render_submit()

      [own] = Exercises.list_exercises(scope)
      own = Repo.preload(own, [:clips, :audio_items])
      assert own.template_id == t.id
      assert own.tuning == :drop_d
      assert length(own.clips) == 2
      assert length(own.audio_items) == 2
      assert [%{notes: notes}] = own.tablatures
      assert length(notes) == 4
      assert is_map(own.fretboard)
    end

    test "a new exercise without a template records none", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> form("#exercise-form", exercise: %{name: "Do zero"})
      |> render_submit()

      assert [%{template_id: nil}] = Exercises.list_exercises(scope)
    end

    test "unknown, malformed and hidden templates are not found", %{conn: conn} do
      hidden = hidden_template_fixture()

      for id <- [hidden.id, Ecto.UUID.generate(), "not-a-uuid"] do
        assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/new?template=#{id}") end
      end
    end
  end

  defp copied_plan!(scope) do
    source = Fretmonk.GalleryFixtures.shared_template_plan!()

    {:ok, %{plan: plan}} =
      Fretmonk.Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

    {plan, source}
  end

  describe "origin of a copied exercise" do
    setup :register_and_sign_in
    setup %{user: user}, do: %{scope: scope_fixture(user)}

    test "shows #exercise-origin, kept after an edit; own exercises show none", %{
      conn: conn,
      scope: scope
    } do
      {plan, _} = copied_plan!(scope)
      [block | _] = Fretmonk.Repo.all(Ecto.assoc(plan, :blocks))
      own = exercise_fixture(scope)

      {:ok, view, _} = live(conn, ~p"/exercises/#{block.exercise_id}")
      assert has_element?(view, "#exercise-origin [data-provenance=team_copy]")

      view
      |> form("#exercise-form", exercise: %{name: "Renomeado"})
      |> render_submit()

      assert Fretmonk.Exercises.Exercise.from_team?(
               Fretmonk.Repo.get!(Fretmonk.Exercises.Exercise, block.exercise_id)
             )

      {:ok, view, _} = live(conn, ~p"/exercises/#{own.id}")
      refute has_element?(view, "#exercise-origin")
    end

    test "a copy from a community plan names the gallery and the author", %{
      conn: conn,
      scope: scope
    } do
      copy = exercise_fixture(scope)

      Fretmonk.Repo.update_all(
        from(e in Fretmonk.Exercises.Exercise, where: e.id == ^copy.id),
        set: [source_key: Ecto.UUID.generate(), source_title: "Plano", source_author: "Ana Souza"]
      )

      {:ok, view, _} = live(conn, ~p"/exercises/#{copy.id}")

      assert has_element?(
               view,
               "#exercise-origin [data-provenance=community_copy]",
               "Copiado da galeria · Ana Souza"
             )
    end

    test "a legacy copy with no recorded source shows no origin", %{conn: conn, scope: scope} do
      legacy = exercise_fixture(scope)

      {:ok, view, _} = live(conn, ~p"/exercises/#{legacy.id}")

      refute has_element?(view, "#exercise-origin")
    end
  end

  describe "fretboard section" do
    setup :register_and_sign_in

    test "renders the section, the hook container and the hidden input", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#exercise-form #exercise-fretboard")
      assert has_element?(view, "#exercise-fretboard #fretboard-heading")

      assert has_element?(
               view,
               "#fretboard-editor[phx-hook='FretboardEditor'][phx-update='ignore'][data-initial='blank'][data-tuning='standard']"
             )

      assert has_element?(view, "#fretboard-editor #exercise_fretboard[value='blank']")
      refute has_element?(view, "#fretboard-error")
    end

    test "save persists the diagram and pushes fretboard:stored", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Scales"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      value = Jason.encode!(fretboard_config(%{"root" => 9, "scale" => "minor_pentatonic"}))

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"fretboard" => value}})

      assert Exercises.get_exercise(scope, exercise.id).fretboard["root"] == 9
      assert_push_event(view, "fretboard:stored", %{value: stored})
      assert Jason.decode!(stored)["scale"] == "minor_pentatonic"
      assert_push_event(view, "exercise:save_result", %{status: "saved"})
      assert has_element?(view, "#exercise-form[data-baseline*='minor_pentatonic']")
    end

    test "a manual drawing is saved and reopens with mode, marks, name and shared fields",
         %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Licks"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      marks = [
        %{"string" => 6, "fret" => 5, "type" => "root"},
        %{"string" => 5, "fret" => 4, "type" => "third"}
      ]

      value =
        Jason.encode!(
          fretboard_config(%{
            "mode" => "manual",
            "marks" => marks,
            "name" => "Box 1",
            "label" => "note",
            "mirrored" => true,
            "strings" => [true, true, true, true, false, true]
          })
        )

      view |> element("#exercise-form") |> render_submit(%{"exercise" => %{"fretboard" => value}})

      stored = Exercises.get_exercise(scope, exercise.id).fretboard

      assert %{"mode" => "manual", "name" => "Box 1", "label" => "note", "mirrored" => true} =
               stored

      assert stored["marks"] == Enum.sort_by(marks, &{&1["string"], &1["fret"]})

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      assert has_element?(view, "#fretboard-editor[data-initial*='\"mode\":\"manual\"']")
      assert has_element?(view, "#fretboard-editor[data-initial*='Box 1']")
      assert has_element?(view, "#fretboard-editor[data-initial*='\"type\":\"third\"']")
    end

    test "forged marks are refused and the editor state is kept", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Before"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      for marks <- [
            [%{"string" => 1, "fret" => 18, "type" => "note"}],
            [%{"string" => 1, "fret" => 3, "type" => "bogus"}],
            [
              %{"string" => 1, "fret" => 3, "type" => "note"},
              %{"string" => 1, "fret" => 3, "type" => "root"}
            ]
          ] do
        value = Jason.encode!(fretboard_config(%{"mode" => "manual", "marks" => marks}))

        view
        |> element("#exercise-form")
        |> render_submit(%{"exercise" => %{"name" => "After", "fretboard" => value}})

        assert has_element?(view, "#fretboard-error[role='alert']")
        assert has_element?(view, "#fretboard-editor[data-initial='blank']")
        assert Exercises.get_exercise(scope, exercise.id).fretboard == nil
      end
    end

    test "a forged value shows the error and saves nothing", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Before"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"name" => "After", "fretboard" => ~s({"mode":"x"})}})

      assert has_element?(view, "#fretboard-error[role='alert']")
      stored = Exercises.get_exercise(scope, exercise.id)
      assert stored.name == "Before"
      assert stored.fretboard == nil
    end

    test "validate drops the fretboard value", %{conn: conn, user: user} do
      exercise = exercise_fixture(scope_fixture(user), %{name: "Before"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_change(%{"exercise" => %{"fretboard" => "garbage"}})

      refute has_element?(view, "#fretboard-error")
    end

    test "recover turns a valid value into data-initial, an invalid one keeps the stored", %{
      conn: conn,
      user: user
    } do
      scope = scope_fixture(user)
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_fretboard())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      recovered = fretboard_config(%{"root" => 7, "scale" => "dorian"})

      render_hook(view, "recover", %{
        "exercise" => %{"name" => "N", "fretboard" => Jason.encode!(recovered)}
      })

      assert has_element?(view, "#fretboard-editor[data-initial*='dorian']")

      render_hook(view, "recover", %{"exercise" => %{"name" => "N", "fretboard" => "{"}})
      assert has_element?(view, "#fretboard-editor[data-initial*='major']")
      refute has_element?(view, "#fretboard-editor[data-initial*='dorian']")

      render_hook(view, "recover", %{"exercise" => %{"name" => "N", "fretboard" => "blank"}})
      assert has_element?(view, "#fretboard-editor[data-initial='blank']")
    end

    test "overwrite pushes fretboard:stored", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Shared"})
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      value = Jason.encode!(fretboard_config(%{"scale" => "blues"}))

      b
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"name" => "From B", "fretboard" => value}})

      b |> element("#stale-overwrite") |> render_click()

      assert_push_event(b, "fretboard:stored", %{value: stored})
      assert Jason.decode!(stored)["scale"] == "blues"
      assert Exercises.get_exercise(scope, exercise.id).fretboard["scale"] == "blues"
    end

    test "a Blank save removes the diagram", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_fretboard())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"fretboard" => "blank"}})

      assert Exercises.get_exercise(scope, exercise.id).fretboard == nil
      assert_push_event(view, "fretboard:stored", %{value: "blank"})
    end

    test "a saved region is restored on reopen", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Regions"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      region = %{"kind" => "caged", "from" => 2, "to" => 9, "shape" => "A", "position" => 3}

      value =
        Jason.encode!(fretboard_config(%{"root" => 9, "scale" => "minor", "region" => region}))

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"fretboard" => value}})

      assert Exercises.get_exercise(scope, exercise.id).fretboard["region"] == region
      assert_push_event(view, "fretboard:stored", %{value: stored})
      assert Jason.decode!(stored)["region"] == region

      {:ok, reopened, _} = live(conn, ~p"/exercises/#{exercise.id}")

      [initial] =
        reopened
        |> element("#fretboard-editor")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.attribute("data-initial")

      assert Jason.decode!(initial)["region"] == region
    end

    test "a forged region shows the error and stores nothing", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Before"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      forged = [
        {%{"mode" => "scale"},
         %{"kind" => "caged", "from" => 0, "to" => 17, "shape" => "B", "position" => 1}},
        {%{"mode" => "scale", "scale" => "blues"},
         %{"kind" => "nps", "from" => 0, "to" => 17, "shape" => "E", "position" => 1}}
      ]

      for {overrides, region} <- forged do
        value = Jason.encode!(fretboard_config(Map.put(overrides, "region", region)))

        view
        |> element("#exercise-form")
        |> render_submit(%{"exercise" => %{"name" => "After", "fretboard" => value}})

        assert has_element?(view, "#fretboard-error[role='alert']")
        stored = Exercises.get_exercise(scope, exercise.id)
        assert stored.name == "Before"
        assert stored.fretboard == nil
      end
    end

    test "a legacy payload without a region saves with the default", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Legacy"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"fretboard" => Jason.encode!(fretboard_config())}})

      assert Exercises.get_exercise(scope, exercise.id).fretboard["region"] ==
               Fretmonk.Exercises.Fretboard.default_region()
    end

    test "the summary has a fretboard row", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      assert has_element?(view, "#exercise-summary #summary-fretboard")
    end
  end

  describe "tablature" do
    setup :register_and_sign_in

    setup %{user: user}, do: %{scope: scope_fixture(user)}

    @written ~s([{"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[[3,1,12,null],[1,17,7,"h"]]}])

    test "renders the section, the hidden inputs and the summary row", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#exercise-form #exercise-tablature")

      assert has_element?(
               view,
               "#tablature-editor[phx-hook='TablatureEditor'][phx-update='ignore']"
             )

      assert has_element?(view, "#tablature-editor #exercise_tuning[value='standard']")
      assert has_element?(view, "#tablature-editor #exercise_tablatures")
      assert has_element?(view, "#summary-tablature-state", "Em branco")
      assert has_element?(view, "#tablature-clear-dialog")
      assert has_element?(view, "#tablature-signature-dialog #tablature-signature-continue")
      assert has_element?(view, "#tablature-tuning-dialog #tablature-tuning-cancel")
      refute has_element?(view, "#tablature-error")
    end

    test "saving a valid value stores it and pushes tablature:stored", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#exercise-form")
      |> render_submit(%{
        "exercise" => %{name: "With tab", tablatures: @written, tuning: "drop_d"}
      })

      assert_push_event(view, "tablature:stored", %{
        tuning: "drop_d",
        tablatures: [
          %{
            label: nil,
            signature: "4/4",
            measures: 2,
            tempo_hint: nil,
            notes: [[3, 1, 12, nil], [1, 17, 7, "h"]]
          }
        ]
      })

      assert_push_event(view, "exercise:save_result", %{status: "saved"})
      [exercise] = Exercises.list_exercises(scope)
      assert exercise.tuning == :drop_d
      assert [%{notes: [_, _]}] = Exercises.get_exercise(scope, exercise.id).tablatures
    end

    test "a save after a signature change stores only the visible notes", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#exercise-form")
      |> render_submit(%{
        "exercise" => %{
          name: "Three four",
          tablatures:
            ~s([{"label":null,"signature":"3/4","measures":2,"tempo_hint":null,"notes":[[3,14,5,null]]}])
        }
      })

      assert_push_event(view, "tablature:stored", %{
        tablatures: [%{signature: "3/4", notes: [[3, 14, 5, nil]]}]
      })

      assert_push_event(view, "exercise:save_result", %{status: "saved"})
    end

    test "a note past the last measure refuses the whole save", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#exercise-form")
      |> render_submit(%{
        "exercise" => %{
          name: "Too far",
          tablatures:
            ~s([{"label":null,"signature":"3/4","measures":2,"tempo_hint":null,"notes":[[3,1,5,null],[3,25,5,null]]}])
        }
      })

      assert has_element?(view, "#tablature-error")
      assert_push_event(view, "exercise:save_result", %{status: "invalid"})
      assert Exercises.list_exercises(scope) == []
    end

    test "an edit page opens with the stored tablature", %{conn: conn, scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(scope, exercise_attrs_with_tablature(notes: [[3, 1, 12, nil]]))

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#tablature-editor[data-initial*='[3,1,12,null]']")
      assert has_element?(view, "#summary-tablature-state", "Escrita")
      assert has_element?(view, "#exercise-form[data-baseline*='[3,1,12,null]']")
    end

    test "a forged invalid value shows the error and stores nothing", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#exercise-form")
      |> render_submit(%{
        "exercise" => %{
          name: "Forged",
          tablatures:
            ~s([{"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[[7,1,3,null]]}])
        }
      })

      assert has_element?(view, "#tablature-error")
      assert has_element?(view, "#tablature-staff-anchor[aria-invalid='true']")
      assert_push_event(view, "exercise:save_result", %{status: "invalid"})
      assert_push_event(view, "exercise:focus_invalid", %{})
      assert Exercises.list_exercises(scope) == []
    end

    test "validate ignores the tablature keys", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#exercise-form")
      |> render_change(%{"exercise" => %{name: "Typing", tablatures: "not json", tuning: "nope"}})

      refute has_element?(view, "#tablature-error")
    end

    test "recover keeps the draft", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      render_hook(view, "recover", %{
        "exercise" => %{"name" => "Recovered", "tablatures" => @written, "tuning" => "drop_d"}
      })

      assert has_element?(view, "#tablature-editor[data-initial*='drop_d']")
      assert has_element?(view, "#tablature-editor[data-initial*='[1,17,7,\"h\"]']")

      render_hook(view, "recover", %{"exercise" => %{"name" => "Garbage", "tablatures" => "{"}})
      refute has_element?(view, "#tablature-editor[data-initial*='drop_d']")
    end

    @two ~s([{"label":"Position 5","signature":"4/4","measures":2,"tempo_hint":90,"notes":[[3,1,12,null]]},{"label":"Legato","signature":"3/4","measures":1,"tempo_hint":null,"notes":[]}])

    test "several tablatures are saved whole and pushed back", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{name: "Two tabs", tablatures: @two}})

      assert_push_event(view, "tablature:stored", %{
        tablatures: [
          %{label: "Position 5", tempo_hint: 90, notes: [[3, 1, 12, nil]]},
          %{label: "Legato", signature: "3/4", measures: 1, tempo_hint: nil, notes: []}
        ]
      })

      [exercise] = Exercises.list_exercises(scope)

      assert [%{label: "Position 5"}, %{label: "Legato"}] =
               Exercises.get_exercise(scope, exercise.id).tablatures
    end

    test "one invalid tablature refuses the whole save and the banner names it", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      dup =
        ~s([{"label":"Same","signature":"4/4","measures":2,"tempo_hint":null,"notes":[]},{"label":"same","signature":"4/4","measures":2,"tempo_hint":null,"notes":[]}])

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{name: "Dup labels", tablatures: dup}})

      assert has_element?(view, "#tablature-error", "same")
      assert_push_event(view, "exercise:save_result", %{status: "invalid"})
      assert Exercises.list_exercises(scope) == []
    end

    test "an edit page opens with every stored tablature", %{conn: conn, scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            tablatures: [
              %{"label" => "Position 5", "tempo_hint" => 90, "notes" => [[3, 1, 12, nil]]},
              %{"label" => "Legato"}
            ]
          )
        )

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#tablature-editor[data-initial*='Position 5']")
      assert has_element?(view, "#tablature-editor[data-initial*='Legato']")
      assert has_element?(view, "#exercise_tablatures[value*='\"tempo_hint\":90']")
      assert has_element?(view, "#exercise-form[data-baseline*='Legato']")
      assert has_element?(view, "#summary-tablature-state", "Escrita")
    end

    test "a hidden note in another tablature counts as written", %{conn: conn, scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            tablatures: [
              %{"label" => "Blank"},
              %{"label" => "Written", "notes" => [[3, 1, 12, nil]]}
            ]
          )
        )

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      assert has_element?(view, "#summary-tablature-state", "Escrita")
    end

    test "recover keeps a valid list and ignores an invalid one", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      render_hook(view, "recover", %{"exercise" => %{"name" => "Recovered", "tablatures" => @two}})

      assert has_element?(view, "#tablature-editor[data-initial*='Legato']")

      no_labels =
        ~s([{"label":"A","signature":"4/4","measures":2,"tempo_hint":null,"notes":[]},{"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[]}])

      render_hook(view, "recover", %{"exercise" => %{"name" => "Bad", "tablatures" => no_labels}})
      refute has_element?(view, "#tablature-editor[data-initial*='\"A\"']")
    end

    test "renders the add and remove dialogs of the tab strip", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#tablature-add-dialog #tablature-add-blank")
      assert has_element?(view, "#tablature-add-dialog #tablature-add-copy")
      assert has_element?(view, "#tablature-add-dialog #tablature-add-cancel")
      assert has_element?(view, "#tablature-remove-dialog #tablature-remove-continue")
      assert has_element?(view, "#tablature-remove-dialog #tablature-remove-cancel")
    end

    test "the tablatures param is stored whole and the version moves", %{conn: conn, scope: scope} do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_tablature())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{tablatures: @two}})

      assert_push_event(view, "exercise:save_result", %{status: "saved"})
      stored = Exercises.get_exercise(scope, exercise.id)
      assert stored.lock_version == exercise.lock_version + 1

      assert [%{label: "Position 5", tempo_hint: 90}, %{label: "Legato", measures: 1}] =
               stored.tablatures
    end

    test "an absent tablatures param leaves the stored value", %{conn: conn, scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            tablatures: [
              %{"label" => "A", "notes" => [[3, 1, 12, nil]]},
              %{"label" => "B"}
            ]
          )
        )

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{name: "Renamed"}})

      assert_push_event(view, "exercise:save_result", %{status: "saved"})

      assert [%{label: "A", notes: [_]}, %{label: "B"}] =
               Exercises.get_exercise(scope, exercise.id).tablatures
    end

    test "SC-006: every rule refuses the whole save and names the tablature", %{
      conn: conn,
      scope: scope
    } do
      tab = fn label, extra ->
        Map.merge(
          %{
            "label" => label,
            "signature" => "4/4",
            "measures" => 2,
            "tempo_hint" => nil,
            "notes" => []
          },
          extra
        )
      end

      cases = [
        {"41 characters", [tab.(String.duplicate("a", 41), %{})]},
        {"duplicate", [tab.("Same", %{}), tab.(" same ", %{})]},
        {"missing label", [tab.("A", %{}), tab.(nil, %{})]},
        {"ninth", Enum.map(1..9, &tab.("T#{&1}", %{}))},
        {"hint 39", [tab.("A", %{"tempo_hint" => 39})]},
        {"hint 241", [tab.("A", %{"tempo_hint" => 241})]},
        {"hint decimal", [tab.("A", %{"tempo_hint" => 1.5})]},
        {"hint text", [tab.("A", %{"tempo_hint" => "90"})]}
      ]

      for {title, list} <- cases do
        {:ok, view, _} = live(conn, ~p"/exercises/new")

        view
        |> element("#exercise-form")
        |> render_submit(%{
          "exercise" => %{name: "Refused #{title}", tablatures: Jason.encode!(list)}
        })

        assert has_element?(view, "#tablature-error"), title
        assert_push_event(view, "exercise:save_result", %{status: "invalid"})
        assert Exercises.list_exercises(scope) == [], title
      end
    end

    test "overwrite replaces every tablature with this tab's", %{conn: conn, scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(tablatures: [%{"label" => "A"}, %{"label" => "B"}])
        )

      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()

      b
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"name" => "From B", "tablatures" => @two}})

      b |> element("#stale-overwrite") |> render_click()

      assert_push_event(b, "tablature:stored", %{
        tablatures: [%{label: "Position 5"}, %{label: "Legato"}]
      })

      assert [%{label: "Position 5"}, %{label: "Legato"}] =
               Exercises.get_exercise(scope, exercise.id).tablatures
    end

    test "reload shows the latest stored tablatures", %{conn: conn, scope: scope} do
      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(tablatures: [%{"label" => "A"}, %{"label" => "B"}])
        )

      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"name" => "From A", "tablatures" => @two}})

      b
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"name" => "From B"}})

      b |> element("#stale-reload") |> render_click()

      assert_push_event(b, "tablature:stored", %{
        tablatures: [%{label: "Position 5"}, %{label: "Legato"}]
      })
    end

    test "another user cannot open or change these tablatures", %{conn: conn} do
      other = scope_fixture()

      {:ok, exercise, _} =
        Exercises.create_exercise(
          other,
          exercise_attrs_with_tablature(tablatures: [%{"label" => "Secret"}, %{"label" => "B"}])
        )

      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/#{exercise.id}") end

      assert [%{label: "Secret"}, %{label: "B"}] =
               Exercises.get_exercise(other, exercise.id).tablatures
    end

    test "another user's exercise is not found", %{conn: conn} do
      other = scope_fixture()

      {:ok, exercise, _} =
        Exercises.create_exercise(other, exercise_attrs_with_tablature(notes: [[3, 1, 12, nil]]))

      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/exercises/#{exercise.id}") end
    end
  end

  describe "adding audio" do
    setup :register_and_sign_in

    setup %{user: user}, do: %{scope: scope_fixture(user)}

    defp add_audio(view, attrs) do
      audio = Map.merge(%{"url" => "", "start" => "", "end" => "", "name" => ""}, attrs)
      view |> element("#audio-form") |> render_submit(%{"audio" => audio})
    end

    defp audio_text(key, bindings \\ []),
      do: Gettext.dgettext(FretmonkWeb.Gettext, "default", key, bindings)

    defp audio_keys(view) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("li.audio-row")
      |> Enum.flat_map(&LazyHTML.attribute(&1, "id"))
      |> Enum.map(&String.replace_prefix(&1, "audio-row-", ""))
    end

    test "starts empty with the form outside the exercise form", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#audio-section")
      assert has_element?(view, "#audio-empty")
      assert has_element?(view, "#audio-form")
      assert has_element?(view, "#audio_url[form='audio-form']")
      assert has_element?(view, "#add-audio")
      refute has_element?(view, "#exercise-form #audio-form")
      refute has_element?(view, ".audio-row")
    end

    test "a valid add appends a row, clears the form and announces", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_audio(view, %{"url" => "https://site.com/track.mp3", "start" => "0:30"})

      assert [key] = audio_keys(view)
      assert has_element?(view, "#audio-name-#{key}", "site.com")
      assert has_element?(view, "#audio-source-#{key}", "site.com")

      assert has_element?(
               view,
               "#audio-interval-#{key}",
               audio_text("audio.interval.from", start: "0:30")
             )

      assert has_element?(view, "#audio-kind-#{key}", audio_text("audio.kind.backing"))
      refute has_element?(view, "#audio-empty")
      assert has_element?(view, "#audio_url[value='']")
      assert has_element?(view, "#audio-status p")
      assert_push_event(view, "audio:focus", %{id: "audio_url"})
    end

    test "name and a full interval are shown", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_audio(view, %{
        "url" => "https://site.com/a.mp3",
        "start" => "1:00",
        "end" => "2:30",
        "name" => "Slow groove"
      })

      assert [key] = audio_keys(view)
      assert has_element?(view, "#audio-name-#{key}", "Slow groove")
      assert has_element?(view, "#audio-interval-#{key}", "1:00–2:30")
    end

    test "a script-like name is rendered as text", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_audio(view, %{"url" => "https://site.com/a.mp3", "name" => "<script>alert(1)</script>"})

      assert [key] = audio_keys(view)
      assert has_element?(view, "#audio-name-#{key}", "<script>alert(1)</script>")
      refute has_element?(view, "#audio-section script")
    end

    test "Save then reopen shows the rows in order", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      add_audio(view, %{"url" => "https://site.com/track.mp3", "start" => "0:30"})
      add_audio(view, %{"url" => "https://other.org/b.ogg", "end" => "1:00", "name" => "Second"})

      view |> form("#exercise-form", exercise: %{name: "With audio"}) |> render_submit()

      [exercise] = Enum.filter(Exercises.list_exercises(scope), &(&1.name == "With audio"))
      stored = Exercises.get_exercise(scope, exercise.id)

      assert Enum.map(stored.audio_items, &{&1.url, &1.start_seconds, &1.end_seconds, &1.name}) ==
               [
                 {"https://site.com/track.mp3", 30, nil, nil},
                 {"https://other.org/b.ogg", nil, 60, "Second"}
               ]

      {:ok, reopened, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert [first, second] = audio_keys(reopened)
      assert has_element?(reopened, "#audio-name-#{first}", "site.com")

      assert has_element?(
               reopened,
               "#audio-interval-#{first}",
               audio_text("audio.interval.from", start: "0:30")
             )

      assert has_element?(reopened, "#audio-name-#{second}", "Second")

      assert has_element?(
               reopened,
               "#audio-interval-#{second}",
               audio_text("audio.interval.until", end: "1:00")
             )
    end
  end

  describe "refused audio" do
    setup :register_and_sign_in

    setup %{user: user}, do: %{scope: scope_fixture(user)}

    defp submit_audio(view, attrs) do
      audio = Map.merge(%{"url" => "", "start" => "", "end" => "", "name" => ""}, attrs)
      view |> element("#audio-form") |> render_submit(%{"audio" => audio})
    end

    test "an insecure link shows its message and adds nothing", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_audio(view, %{"url" => "http://site.com/a.mp3", "end" => "1:00"})

      refute has_element?(view, ".audio-row")
      assert has_element?(view, "#audio_url_error.field-error")

      assert has_element?(
               view,
               "#audio_url[aria-invalid='true'][aria-describedby~='audio_url_error']"
             )

      assert has_element?(view, "#audio_url[value='http://site.com/a.mp3']")
      assert has_element?(view, "#audio_end[value='1:00']")
      assert has_element?(view, "#audio-alert", ~r/\S/)
      assert_push_event(view, "audio:focus_invalid", %{})
    end

    test "a link without a scheme is refused", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_audio(view, %{"url" => "www.site.com/track.mp3"})

      refute has_element?(view, ".audio-row")
      assert has_element?(view, "#audio_url_error")
    end

    test "an end before the start is refused beside the end field", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_audio(view, %{"url" => "https://site.com/a.mp3", "start" => "1:30", "end" => "0:45"})

      refute has_element?(view, ".audio-row")
      assert has_element?(view, "#audio_end_error")
      refute has_element?(view, "#audio_start_error")
      refute has_element?(view, "#audio_url_error")
    end

    test "several problems are shown at once and typed values are kept", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_audio(view, %{"url" => "nope", "start" => "2:7x", "name" => "My loop"})

      assert has_element?(view, "#audio_url_error")
      assert has_element?(view, "#audio_start_error")
      assert has_element?(view, "#audio_start[value='2:7x']")
      assert has_element?(view, "#audio_name[value='My loop']")
      refute has_element?(view, ".audio-row")
    end

    test "the list is unchanged by a refused add", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_audio(view, %{"url" => "https://site.com/a.mp3"})
      submit_audio(view, %{"url" => "http://site.com/b.mp3"})

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("li.audio-row")
             |> Enum.count() == 1
    end

    test "errors appear on change only after the first failed add", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      view |> element("#audio-form") |> render_change(%{"audio" => %{"url" => "nope"}})
      refute has_element?(view, "#audio_url_error")

      submit_audio(view, %{"url" => "nope"})
      assert has_element?(view, "#audio_url_error")

      view |> element("#audio-form") |> render_change(%{"audio" => %{"url" => "still nope"}})
      assert has_element?(view, "#audio_url_error")
    end

    test "a successful add after a refusal clears the errors", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_audio(view, %{"url" => "nope"})
      submit_audio(view, %{"url" => "https://site.com/a.mp3"})

      refute has_element?(view, "#audio_url_error")
      assert has_element?(view, ".audio-row")
    end

    test "a bypassed form is refused on Save and nothing is stored", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      html =
        view
        |> element("#exercise-form")
        |> render_submit(%{
          "exercise" => %{
            "name" => "Forged",
            "audio_items" => %{
              "0" => %{"key" => "a-1", "url" => "http://site.com/a.mp3", "kind" => "backing"}
            }
          }
        })

      assert html =~ "audio-alert"

      assert has_element?(
               view,
               "#audio-alert",
               Gettext.dgettext(FretmonkWeb.Gettext, "errors", "audio.error.link_invalid")
             )

      refute Enum.any?(Exercises.list_exercises(scope), &(&1.name == "Forged"))
    end
  end

  describe "managing audio" do
    setup :register_and_sign_in

    setup %{user: user}, do: %{scope: scope_fixture(user)}

    defp manage_keys(view) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("li.audio-row")
      |> Enum.flat_map(&LazyHTML.attribute(&1, "id"))
      |> Enum.map(&String.replace_prefix(&1, "audio-row-", ""))
    end

    defp manage_text(key, bindings \\ []),
      do: Gettext.dgettext(FretmonkWeb.Gettext, "default", key, bindings)

    defp open_with_audio(conn, scope, count) do
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_audio(count))
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {exercise, view}
    end

    test "the toggle flips the type, announces it, and Save keeps it", %{
      conn: conn,
      scope: scope
    } do
      {exercise, view} = open_with_audio(conn, scope, 2)
      [first, second] = manage_keys(view)

      assert has_element?(view, "#audio-kind-#{first}", manage_text("audio.kind.backing"))
      view |> element("#audio-kind-#{first}") |> render_click()

      assert has_element?(view, "#audio-kind-#{first}", manage_text("audio.kind.reference"))
      assert has_element?(view, "#audio-kind-#{second}", manage_text("audio.kind.backing"))

      assert has_element?(
               view,
               "#audio-status",
               manage_text("audio.kind_changed", type: manage_text("audio.kind.reference"))
             )

      view |> form("#exercise-form") |> render_submit()

      kinds = Enum.map(Exercises.get_exercise(scope, exercise.id).audio_items, & &1.kind)
      assert kinds == [:reference, :backing]

      view |> element("#audio-kind-#{first}") |> render_click()
      assert has_element?(view, "#audio-kind-#{first}", manage_text("audio.kind.backing"))
    end

    test "the loop chip flips the flag, the form keeps it and Save stores it (#70)", %{
      conn: conn,
      scope: scope
    } do
      {exercise, view} = open_with_audio(conn, scope, 2)
      [first, second] = manage_keys(view)

      assert has_element?(view, "#audio-loop-#{first}[aria-pressed='false']")
      assert has_element?(view, "#audio-preview-open-#{first}[data-audio-preview-key='#{first}']")
      assert has_element?(view, "#audio-preview[phx-hook='AudioPreview']")

      view |> element("#audio-loop-#{first}") |> render_click()

      assert has_element?(view, "#audio-loop-#{first}[aria-pressed='true']")
      assert has_element?(view, "#audio-loop-#{second}[aria-pressed='false']")
      assert has_element?(view, "input[name='exercise[audio_items][0][loop]'][value='true']")

      view |> form("#exercise-form") |> render_change()
      assert has_element?(view, "#audio-loop-#{first}[aria-pressed='true']")

      view |> form("#exercise-form") |> render_submit()

      loops = Enum.map(Exercises.get_exercise(scope, exercise.id).audio_items, & &1.loop)
      assert loops == [true, false]

      render_hook(view, "toggle_audio_loop", %{"key" => "nope"})
      assert has_element?(view, "#audio-loop-#{first}[aria-pressed='true']")
    end

    test "an unknown key is ignored by toggle and remove", %{conn: conn, scope: scope} do
      {_exercise, view} = open_with_audio(conn, scope, 1)
      keys = manage_keys(view)

      render_hook(view, "toggle_audio_kind", %{"key" => "nope"})
      render_hook(view, "remove_audio", %{"key" => "nope"})

      assert manage_keys(view) == keys
      assert has_element?(view, "#audio-kind-#{hd(keys)}", manage_text("audio.kind.backing"))
    end

    test "remove keeps the order and moves focus to the next, previous, then the link field", %{
      conn: conn,
      scope: scope
    } do
      {_exercise, view} = open_with_audio(conn, scope, 3)
      [a, b, c] = manage_keys(view)

      view |> element("#audio-remove-#{b}") |> render_click()
      assert manage_keys(view) == [a, c]
      assert_push_event(view, "audio:focus", %{id: id})
      assert id == "audio-remove-#{c}"

      view |> element("#audio-remove-#{c}") |> render_click()
      assert manage_keys(view) == [a]
      assert_push_event(view, "audio:focus", %{id: id})
      assert id == "audio-remove-#{a}"

      view |> element("#audio-remove-#{a}") |> render_click()
      assert manage_keys(view) == []
      assert_push_event(view, "audio:focus", %{id: "audio_url"})
      assert has_element?(view, "#audio-empty")
      assert has_element?(view, "#audio-status", manage_text("audio.removed", name: "Audio 1"))
    end

    test "the 20th item disables Add and shows the note; removing re-enables it", %{
      conn: conn,
      scope: scope
    } do
      {_exercise, view} = open_with_audio(conn, scope, 19)
      refute has_element?(view, "#audio-limit")
      refute has_element?(view, "#add-audio[disabled]")

      add_audio(view, %{"url" => "https://site.com/last.mp3"})

      assert has_element?(view, "#audio-limit")
      assert has_element?(view, "#add-audio[disabled]")

      add_audio(view, %{"url" => "https://site.com/extra.mp3"})
      assert length(manage_keys(view)) == 20
      assert has_element?(view, "#audio-alert", ~r/20/)

      view |> element("#audio-remove-#{hd(manage_keys(view))}") |> render_click()
      refute has_element?(view, "#audio-limit")
      refute has_element?(view, "#add-audio[disabled]")
    end

    test "overwrite replaces the stored list with this tab's", %{conn: conn, scope: scope} do
      {exercise, first} = open_with_audio(conn, scope, 2)
      {:ok, second, _} = live(conn, ~p"/exercises/#{exercise.id}")

      [gone | _] = manage_keys(second)
      second |> element("#audio-remove-#{gone}") |> render_click()
      second |> form("#exercise-form") |> render_submit()
      assert length(Exercises.get_exercise(scope, exercise.id).audio_items) == 1

      first |> form("#exercise-form", exercise: %{instructions: "Mine"}) |> render_submit()
      assert has_element?(first, "#stale-exercise-dialog")

      first |> element("#stale-overwrite") |> render_click()
      assert length(Exercises.get_exercise(scope, exercise.id).audio_items) == 2
    end

    test "reload shows the latest audio list", %{conn: conn, scope: scope} do
      {exercise, first} = open_with_audio(conn, scope, 2)
      {:ok, second, _} = live(conn, ~p"/exercises/#{exercise.id}")

      [gone | _] = manage_keys(second)
      second |> element("#audio-remove-#{gone}") |> render_click()
      second |> form("#exercise-form") |> render_submit()

      first |> form("#exercise-form", exercise: %{instructions: "Mine"}) |> render_submit()
      first |> element("#stale-reload") |> render_click()

      assert length(manage_keys(first)) == 1
    end

    test "recover rebuilds the audio list from the draft", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      render_hook(view, "recover", %{
        "exercise" => %{
          "name" => "Recovered",
          "audio_items" => %{
            "0" => %{
              "key" => "a-rec-1",
              "url" => "https://site.com/a.mp3",
              "start_seconds" => "5",
              "end_seconds" => "",
              "name" => "",
              "kind" => "reference"
            }
          }
        }
      })

      assert manage_keys(view) == ["a-rec-1"]
      assert has_element?(view, "#audio-kind-a-rec-1", manage_text("audio.kind.reference"))
      assert has_element?(view, "#audio-loop-a-rec-1[aria-pressed='false']")

      render_hook(view, "recover", %{
        "exercise" => %{
          "name" => "Recovered",
          "audio_items" => %{
            "0" => %{"key" => "a-rec-2", "url" => "https://site.com/a.mp3", "loop" => "true"}
          }
        }
      })

      assert has_element?(view, "#audio-loop-a-rec-2[aria-pressed='true']")

      render_hook(view, "recover", %{"exercise" => %{"name" => "Recovered"}})
      assert manage_keys(view) == []
    end
  end

  describe "chords section" do
    setup :register_and_sign_in

    defp chord_names(scope, id),
      do: scope |> Exercises.get_exercise(id) |> Map.fetch!(:chords) |> Enum.map(& &1["name"])

    defp submit_chords(view, chords, extra \\ %{}) do
      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => Map.put(extra, "chords", Jason.encode!(chords))})
    end

    test "renders the section between the tablature and the fretboard", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#exercise-form #exercise-chords #chords-heading")
      assert has_element?(view, "#exercise-chords #chords-intro")

      assert has_element?(
               view,
               "#chord-editor[phx-hook='ChordEditor'][phx-update='ignore'][data-initial='[]']"
             )

      assert has_element?(view, "#chord-editor #exercise_chords[name='exercise[chords]']")
      refute has_element?(view, "#chords-error")

      html = render(view)
      {tablature, _} = :binary.match(html, ~s(id="exercise-tablature"))
      {chords, _} = :binary.match(html, ~s(id="exercise-chords"))
      {fretboard, _} = :binary.match(html, ~s(id="exercise-fretboard"))
      assert tablature < chords and chords < fretboard
    end

    test "the summary has a chords row", %{conn: conn, user: user} do
      {:ok, view, _} = live(conn, ~p"/exercises/new")
      assert has_element?(view, "#exercise-summary #summary-chords #summary-chords-state")

      scope = scope_fixture(user)
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      assert has_element?(view, "#summary-chords-state", "1")
    end

    test "save persists the chords in order, with barre and above-first-fret shapes, and pushes chords:stored",
         %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Chords"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      chords = [barre_chord_fixture(), above_first_fret_chord_fixture(), chord_fixture()]
      submit_chords(view, chords)

      assert chord_names(scope, exercise.id) == ["F", "Bm", "Am"]
      assert_push_event(view, "chords:stored", %{value: stored})
      assert Jason.decode!(stored) == chords
      assert_push_event(view, "exercise:save_result", %{status: "saved"})

      {:ok, again, _} = live(conn, ~p"/exercises/#{exercise.id}")
      assert has_element?(again, "#chord-editor[data-initial*='\"name\":\"Bm\"']")
    end

    test "the hidden label-mode input holds the stored mode and a save persists a change",
         %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Chords"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#chord-editor[data-label-mode='notes']")
      assert has_element?(view, "#exercise_chord_label_mode[value='notes']")

      view
      |> element("#exercise-form")
      |> render_submit(%{"exercise" => %{"chord_label_mode" => "intervals"}})

      assert Exercises.get_exercise(scope, exercise.id).chord_label_mode == :intervals
      assert_push_event(view, "chords:stored", %{label_mode: "intervals"})
    end

    test "the baseline carries the stored mode so a change reads as unsaved",
         %{conn: conn, user: user} do
      scope = scope_fixture(user)

      {:ok, exercise, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_chords([Fretmonk.ExercisesFixtures.chord_fixture()], %{
            chord_label_mode: "intervals"
          })
        )

      {:ok, _view, html} = live(conn, ~p"/exercises/#{exercise.id}")

      baseline =
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#exercise-form")
        |> LazyHTML.attribute("data-baseline")
        |> hd()
        |> Jason.decode!()

      assert baseline["chord_label_mode"] == "intervals"
    end

    test "a save without the chords param keeps the stored list", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view |> element("#exercise-form") |> render_submit(%{"exercise" => %{"name" => "Renamed"}})

      assert chord_names(scope, exercise.id) == ["Am"]
    end

    test "an empty list removes the chords", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      submit_chords(view, [])

      assert chord_names(scope, exercise.id) == []
    end

    test "validate drops the chords value", %{conn: conn, user: user} do
      exercise = exercise_fixture(scope_fixture(user), %{name: "Before"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view
      |> element("#exercise-form")
      |> render_change(%{"exercise" => %{"chords" => "garbage"}})

      refute has_element?(view, "#chords-error")
    end

    test "a 13th chord is rejected with the limit error and nothing is stored",
         %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Many"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      submit_chords(view, List.duplicate(chord_fixture(), 13), %{"name" => "After"})

      assert has_element?(view, "#chords-error[role='alert']", "12")
      assert chord_names(scope, exercise.id) == []
      assert Exercises.get_exercise(scope, exercise.id).name == "Many"
    end

    test "an invalid shape is rejected with the invalid error", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Bad"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      submit_chords(view, [chord_fixture(%{"name" => "  "})])

      assert has_element?(view, "#chords-error[role='alert']")
      assert chord_names(scope, exercise.id) == []
    end

    test "recover turns a valid list into data-initial, an invalid one keeps the stored",
         %{conn: conn, user: user} do
      scope = scope_fixture(user)
      {:ok, exercise, _} = Exercises.create_exercise(scope, exercise_attrs_with_chords())
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      render_hook(view, "recover", %{
        "exercise" => %{"name" => "N", "chords" => Jason.encode!([barre_chord_fixture()])}
      })

      assert has_element?(view, "#chord-editor[data-initial*='\"name\":\"F\"']")

      render_hook(view, "recover", %{"exercise" => %{"name" => "N", "chords" => "{"}})
      assert has_element?(view, "#chord-editor[data-initial*='\"name\":\"Am\"']")

      render_hook(view, "recover", %{"exercise" => %{"name" => "N"}})
      assert has_element?(view, "#chord-editor[data-initial*='\"name\":\"Am\"']")
    end

    test "overwrite stores this tab's chords and pushes chords:stored", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Shared"})
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      submit_chords(b, [barre_chord_fixture()], %{"name" => "From B"})
      assert has_element?(b, "#stale-exercise-dialog")
      assert chord_names(scope, exercise.id) == []

      b |> element("#stale-overwrite") |> render_click()

      assert_push_event(b, "chords:stored", %{value: stored})
      assert [%{"name" => "F"}] = Jason.decode!(stored)
      assert chord_names(scope, exercise.id) == ["F"]
    end

    test "save as new carries the chords", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Original"})
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      :ok = Exercises.delete_exercise(scope, exercise.id)

      submit_chords(view, [above_first_fret_chord_fixture()], %{"name" => "Revived"})
      view |> element("#save-as-new") |> render_click()

      assert [created] = Exercises.list_exercises(scope)
      assert chord_names(scope, created.id) == ["Bm"]
    end

    test "a stale save still reports stale when chords are sent", %{conn: conn, user: user} do
      scope = scope_fixture(user)
      exercise = exercise_fixture(scope, %{name: "Stale"})
      {:ok, a, _} = live(conn, ~p"/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, ~p"/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      submit_chords(b, [chord_fixture()])

      assert_push_event(b, "exercise:save_result", %{status: "stale"})
      assert has_element?(b, "#stale-exercise-dialog #stale-reload")
    end

    test "customizing a template carries its chords into the unsaved copy", %{conn: conn} do
      template = template_fixture()
      template |> Ecto.Changeset.change(chords: [chord_fixture()]) |> Fretmonk.Repo.update!()
      {:ok, view, _} = live(conn, ~p"/exercises/new?template=#{template.id}")

      assert has_element?(view, "#chord-editor[data-initial*='\"name\":\"Am\"']")
    end
  end

  describe "limits from the entitlements (057)" do
    alias Fretmonk.Entitlements

    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Looked up"}))
      scope = scope_fixture(user)
      %{scope: scope, entry: Entitlements.for_scope(scope)}
    end

    defp submit_nth_clip(view, n) do
      clip = %{
        "url" => "https://youtu.be/dQw4w9WgXcQ",
        "start" => "",
        "end" => "1:00",
        "name" => "C#{n}"
      }

      view |> element("#clip-form") |> render_submit(%{"clip" => clip})
    end

    defp submit_nth_audio(view, n) do
      audio = %{
        "url" => "https://site.com/t#{n}.mp3",
        "start" => "",
        "end" => "",
        "name" => "A#{n}"
      }

      view |> element("#audio-form") |> render_submit(%{"audio" => audio})
    end

    defp count_nth_rows(view, selector) do
      view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query(selector) |> Enum.count()
    end

    test "#tablature-editor carries the account's tablature limit", %{conn: conn, scope: scope} do
      max = Entitlements.limit(scope, :tablatures_per_exercise)

      {:ok, view, _} = live(conn, ~p"/exercises/new")

      assert has_element?(view, "#tablature-editor[data-max-tablatures='#{max}']")
    end

    test "the editor of a stored exercise carries it too", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope)
      max = Entitlements.limit(scope, :tablatures_per_exercise)

      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#tablature-editor[data-max-tablatures='#{max}']")
    end

    test "the clip guard refuses beyond the limit and shows the limit note", %{
      conn: conn,
      entry: entry
    } do
      max = entry.limits.clips_per_exercise
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..max do
        refute has_element?(view, "#clips-limit-notice")
        submit_nth_clip(view, n)
      end

      assert count_nth_rows(view, ".clip-row") == max
      assert has_element?(view, "#clips-limit-notice", Integer.to_string(max))
      assert has_element?(view, "#add-clip[disabled]")

      submit_nth_clip(view, max + 1)
      assert count_nth_rows(view, ".clip-row") == max
    end

    test "the audio guard refuses beyond the limit with the limit message", %{
      conn: conn,
      entry: entry
    } do
      max = entry.limits.audio_links_per_exercise
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..max do
        refute has_element?(view, "#audio-limit")
        submit_nth_audio(view, n)
      end

      assert count_nth_rows(view, "li.audio-row") == max
      assert has_element?(view, "#audio-limit", Integer.to_string(max))
      assert has_element?(view, "#add-audio[disabled]")

      submit_nth_audio(view, max + 1)

      assert count_nth_rows(view, "li.audio-row") == max

      expected = FretmonkWeb.CoreComponents.translate_error({"audio.error.limit", count: max})

      assert has_element?(view, "#audio-alert", expected)
    end
  end

  describe "a request cannot claim another tier or limit (057, FR-012)" do
    alias Fretmonk.Accounts.User
    alias Fretmonk.Entitlements

    setup :register_and_sign_in

    setup %{user: user} do
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Req.Test.json(&1, %{"title" => "Looked up"}))
      %{scope: scope_fixture(user)}
    end

    @claim_free %{"tier" => "free", "limit" => "0", "max" => "0", "max_tablatures" => "0"}
    @claim_pro %{"tier" => "pro", "limit" => "999", "max" => "999", "max_tablatures" => "999"}

    defp stored_tier(user),
      do: Repo.one!(from u in User, where: u.id == ^user.id, select: u.tier)

    defp set_stored_tier!(user, tier),
      do: Repo.update_all(from(u in User, where: u.id == ^user.id), set: [tier: tier])

    defp forged_clip(view, n, claim) do
      clip = %{
        "url" => "https://youtu.be/dQw4w9WgXcQ",
        "start" => "",
        "end" => "1:00",
        "name" => "C#{n}"
      }

      view |> element("#clip-form") |> render_submit(Map.put(claim, "clip", clip))
    end

    defp forged_audio(view, n, claim) do
      audio = %{
        "url" => "https://site.com/t#{n}.mp3",
        "start" => "",
        "end" => "",
        "name" => "A#{n}"
      }

      view |> element("#audio-form") |> render_submit(Map.put(claim, "audio", audio))
    end

    defp variations_json(count) do
      variations =
        for n <- 1..count do
          ~s({"label":"V#{n}","signature":"4/4","measures":2,"tempo_hint":null,"notes":[[3,1,12,null]]})
        end

      "[" <> Enum.join(variations, ",") <> "]"
    end

    defp save_variations(view, count, claim) do
      exercise = %{name: "Variations #{count}", tablatures: variations_json(count)}
      view |> element("#exercise-form") |> render_submit(Map.put(claim, "exercise", exercise))
    end

    defp rows(view, selector) do
      view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query(selector) |> Enum.count()
    end

    test "clips: a Free claim does not lower a Pro account, a Pro claim does not lift Free",
         %{conn: conn, scope: scope, user: user} do
      max = Entitlements.limit(scope, :clips_per_exercise)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..max, do: forged_clip(view, n, @claim_free)
      assert rows(view, ".clip-row") == max
      forged_clip(view, max + 1, @claim_pro)
      assert rows(view, ".clip-row") == max

      set_stored_tier!(user, :free)
      free_max = Entitlements.limit(Entitlements.for_tier(:free), :clips_per_exercise)
      {:ok, free_view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..(free_max + 2), do: forged_clip(free_view, n, @claim_pro)
      assert rows(free_view, ".clip-row") == free_max
      assert stored_tier(user) == :free
    end

    test "audio links: the stored tier decides, the claim is ignored", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      max = Entitlements.limit(scope, :audio_links_per_exercise)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..max, do: forged_audio(view, n, @claim_free)
      assert rows(view, "li.audio-row") == max
      forged_audio(view, max + 1, @claim_pro)
      assert rows(view, "li.audio-row") == max

      set_stored_tier!(user, :free)
      free_max = Entitlements.limit(Entitlements.for_tier(:free), :audio_links_per_exercise)
      {:ok, free_view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..(free_max + 1), do: forged_audio(free_view, n, @claim_pro)
      assert rows(free_view, "li.audio-row") == free_max

      expected =
        FretmonkWeb.CoreComponents.translate_error({"audio.error.limit", count: free_max})

      assert has_element?(free_view, "#audio-alert", expected)
      assert stored_tier(user) == :free
    end

    test "variations: a Pro account saves its maximum under a Free claim, one more is refused",
         %{conn: conn, scope: scope, user: user} do
      max = Entitlements.limit(scope, :tablatures_per_exercise)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      save_variations(view, max + 1, @claim_pro)
      assert has_element?(view, "#tablature-error")
      assert Exercises.list_exercises(scope) == []

      save_variations(view, max, @claim_free)
      assert_push_event(view, "exercise:save_result", %{status: "saved"})
      assert [exercise] = Exercises.list_exercises(scope)
      assert length(Exercises.get_exercise(scope, exercise.id).tablatures) == max
      assert stored_tier(user) == :pro
    end

    test "variations: a stored Free account cannot save more than its own limit", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      set_stored_tier!(user, :free)
      free_max = Entitlements.limit(Entitlements.for_tier(:free), :tablatures_per_exercise)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      save_variations(view, free_max + 1, @claim_pro)

      assert has_element?(view, "#tablature-error")
      assert Exercises.list_exercises(scope) == []
      assert stored_tier(user) == :free
    end
  end

  describe "the Free exercise limit explains itself and loses nothing (068)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_exercises: 3]

    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      set_tier(scope, :free)

      %{
        scope: scope,
        max: Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :exercises)
      }
    end

    defp submit_new(view, name, notes) do
      view
      |> form("#exercise-form", exercise: %{name: name, instructions: notes})
      |> render_submit()
    end

    test "a refused Save shows the notice and keeps what was typed; room makes it succeed", %{
      conn: conn,
      scope: scope,
      max: max
    } do
      [first | _] = seed_exercises(scope, max, [])
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      refute has_element?(view, "#exercise-limit-notice")
      submit_new(view, "Typed name", "Typed notes")

      assert has_element?(view, "#exercise-limit-notice", Integer.to_string(max))
      assert has_element?(view, "#exercise-limit-notice[role=alert]")
      assert has_element?(view, "#exercise_name[value='Typed name']")
      assert render(view) =~ "Typed notes"
      assert Exercises.count_own_exercises(scope) == max

      :ok = Exercises.delete_exercise(scope, first.id)
      submit_new(view, "Typed name", "Typed notes")

      refute has_element?(view, "#exercise-limit-notice")
      assert Exercises.count_own_exercises(scope) == max
      assert_push_event(view, "exercise:save_result", %{status: "saved"})
    end

    test "one below the limit the Save succeeds", %{conn: conn, scope: scope, max: max} do
      seed_exercises(scope, max - 1, [])
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_new(view, "The thirtieth", "")

      refute has_element?(view, "#exercise-limit-notice")
      assert Exercises.count_own_exercises(scope) == max
    end

    test "add-clip is disabled at the clip limit with the notice; Pro sees none", %{
      conn: conn,
      scope: scope
    } do
      max =
        Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :clips_per_exercise)

      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for n <- 1..max do
        refute has_element?(view, "#clips-limit-notice")

        view
        |> element("#clip-form")
        |> render_submit(%{
          "clip" => %{
            "url" => "https://youtu.be/dQw4w9WgXcQ",
            "start" => "",
            "end" => "1:00",
            "name" => "C#{n}"
          }
        })
      end

      assert has_element?(view, "#add-clip[disabled]")
      assert has_element?(view, "#clips-limit-notice", Integer.to_string(max))

      set_tier(scope, :pro)
      {:ok, pro_view, _} = live(conn, ~p"/exercises/new")
      refute has_element?(pro_view, "#clips-limit-notice")
      refute has_element?(pro_view, "#add-clip[disabled]")
    end

    test "a stored exercise at the tablature limit shows the notice; Pro shows none", %{
      conn: conn,
      scope: scope
    } do
      max =
        Fretmonk.Entitlements.limit(
          Fretmonk.Entitlements.for_tier(:free),
          :tablatures_per_exercise
        )

      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      assert has_element?(view, "#tablatures-limit-notice") == length(exercise.tablatures) >= max

      set_tier(scope, :pro)
      {:ok, pro_view, _} = live(conn, ~p"/exercises/#{exercise.id}")
      refute has_element?(pro_view, "#tablatures-limit-notice")
    end

    test "Pro is never refused at the Free count", %{conn: conn, scope: scope, max: max} do
      seed_exercises(scope, max, [])
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      submit_new(view, "Pro extra", "")

      refute has_element?(view, "#exercise-limit-notice")
      assert Exercises.count_own_exercises(scope) == max + 1
    end
  end

  describe "a read-only exercise after a move to Free (068 US3)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_exercises: 3]

    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :exercises)
      exercises = seed_exercises(scope, max + 1, [])
      set_tier(scope, :free)
      %{scope: scope, read_only: hd(exercises), editable: List.last(exercises)}
    end

    test "opens with the notice, disabled fields, no Save and Delete kept", %{
      conn: conn,
      read_only: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert has_element?(view, "#exercise-read-only-notice[role=alert]")
      assert has_element?(view, "#exercise-fields[disabled]")
      refute has_element?(view, "#save-exercise")
      refute has_element?(view, "#save-exercise-bottom")
      assert has_element?(view, "#delete-exercise")
    end

    test "a save sent to the server is refused and stores nothing", %{
      conn: conn,
      read_only: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      render_hook(view, "save", %{"exercise" => %{"name" => "Changed", "category" => "technique"}})

      assert Fretmonk.Repo.get!(Fretmonk.Exercises.Exercise, exercise.id).name == exercise.name
    end

    test "an editable exercise has no notice, fields enabled and a Save", %{
      conn: conn,
      editable: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      refute has_element?(view, "#exercise-read-only-notice")
      refute has_element?(view, "#exercise-fields[disabled]")
      assert has_element?(view, "#save-exercise")
    end

    test "Pro: no notice", %{conn: conn, scope: scope, read_only: exercise} do
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      refute has_element?(view, "#exercise-read-only-notice")
      assert has_element?(view, "#save-exercise")
    end
  end

  describe "extras above the Free limit are kept, listed and removable (068)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_exercises: 3]

    alias Fretmonk.Entitlements
    alias Fretmonk.Exercises.{TabVariation, VideoClip}

    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      set_tier(scope, :free)
      free = Entitlements.for_tier(:free)
      clips = Entitlements.limit(free, :clips_per_exercise) + 3
      tablatures = Entitlements.limit(free, :tablatures_per_exercise) + 1

      [exercise] = seed_exercises(scope, 1, [])

      for position <- 0..(clips - 1) do
        Repo.insert!(%VideoClip{
          exercise_id: exercise.id,
          position: position,
          video_id: "dQw4w9WgXc#{position}",
          name: "Kept #{position}"
        })
      end

      Repo.update_all(from(e in Fretmonk.Exercises.Exercise, where: e.id == ^exercise.id),
        set: [tablatures: for(n <- 1..tablatures, do: %TabVariation{label: "V#{n}"})]
      )

      %{scope: scope, exercise: exercise, clips: clips, tablatures: tablatures}
    end

    test "every stored clip is listed, adding is disabled, removing works", %{
      conn: conn,
      exercise: exercise,
      clips: clips
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(".clip-row")
             |> Enum.count() ==
               clips

      assert has_element?(view, "#add-clip[disabled]")
      assert has_element?(view, "#clips-limit-notice")

      [first | _] =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query(".clip-row")
        |> Enum.to_list()

      [id] = LazyHTML.attribute(first, "id")
      key = String.replace_prefix(id, "clip-row-", "")

      view |> element("#clip-remove-#{key}") |> render_click()

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query(".clip-row")
             |> Enum.count() ==
               clips - 1
    end

    test "a name edit saves the exercise with every clip and tablature kept", %{
      conn: conn,
      scope: scope,
      exercise: exercise,
      clips: clips,
      tablatures: tablatures
    } do
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      view |> form("#exercise-form", exercise: %{name: "Renamed"}) |> render_submit()

      assert_push_event(view, "exercise:save_result", %{status: "saved"})
      stored = Exercises.get_exercise(scope, exercise.id)
      assert stored.name == "Renamed"
      assert length(stored.clips) == clips
      assert length(stored.tablatures) == tablatures
    end
  end
end
