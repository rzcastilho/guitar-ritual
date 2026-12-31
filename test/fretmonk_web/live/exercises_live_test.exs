defmodule FretmonkWeb.ExercisesLiveTest do
  # async: false: the load-failure tests arm the global fault-injection seam.
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Exercises.FaultInjection

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  defp item_ids(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#exercises-region li.exercise-row")
    |> Enum.count()
  end

  defp names(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#exercises-region .exercise-row-name")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  defp primary_count(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("main .primary-button")
    |> Enum.count()
  end

  describe "empty library" do
    test "shows the empty state with a way to create, and no count", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercises-heading")
      assert has_element?(view, "#exercises-empty")
      assert has_element?(view, "#empty-new-exercise[href^='/exercises/new']")
      assert has_element?(view, "#new-exercise[href^='/exercises/new']")
      assert has_element?(view, "#new-exercise .hero-plus[aria-hidden='true']")
      assert primary_count(view) == 1
      refute has_element?(view, "#exercises-count")
      refute has_element?(view, "#exercises-no-results")
    end
  end

  describe "items" do
    test "show their fields", %{conn: conn, scope: scope} do
      ex =
        exercise_fixture(scope, %{
          name: "Spider walk",
          category: :warm_up,
          default_duration_minutes: 20,
          default_start_bpm: 50,
          default_target_bpm: 90
        })

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#edit-#{ex.id}[href='/exercises/#{ex.id}']")
      assert has_element?(view, "#exercises-#{ex.id} .exercise-row-name", "Spider walk")
      assert has_element?(view, "#exercises-#{ex.id} .category-marker")
      assert has_element?(view, "#exercises-#{ex.id} .exercise-row-meta", "Aquecimento")
      assert has_element?(view, "#exercises-#{ex.id} .exercise-row-defaults", "20 min")
      assert has_element?(view, "#exercises-#{ex.id} .exercise-row-defaults", "50→90 bpm")
      assert has_element?(view, "#exercises-#{ex.id} .exercise-row-material")
      refute has_element?(view, "#exercises-#{ex.id} a.exercise-link")
      refute has_element?(view, "#exercises-empty")
    end

    test "are ordered ignoring case", %{conn: conn, scope: scope} do
      for name <- ["b", "A", "c"], do: exercise_fixture(scope, %{name: name})
      {:ok, view, _} = live(conn, ~p"/exercises")
      assert names(view) == ["A", "b", "c"]
    end

    test "show only the user's own", %{conn: conn, scope: scope} do
      exercise_fixture(scope, %{name: "Mine"})
      exercise_fixture(scope_fixture(), %{name: "Theirs"})

      {:ok, view, _} = live(conn, ~p"/exercises")
      assert names(view) == ["Mine"]
      assert has_element?(view, "#exercises-count", "1 exercício: 1 seu, 0 modelos")
    end

    test "render names literally", %{conn: conn, scope: scope} do
      exercise_fixture(scope, %{name: "<img src=x onerror=alert(1)>"})
      {:ok, view, _} = live(conn, ~p"/exercises")
      refute has_element?(view, "#exercises-region img")
      assert names(view) == ["<img src=x onerror=alert(1)>"]
    end
  end

  describe "category names (pt-BR design copy)" do
    test "rows show Improviso and Ouvido, each beside its marker dot", %{conn: conn, scope: scope} do
      imp = exercise_fixture(scope, %{name: "Blues solo", category: :improvisation})
      ear = exercise_fixture(scope, %{name: "Intervals", category: :ear_training})

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercises-#{imp.id} .category-marker")
      assert has_element?(view, "#exercises-#{imp.id} .exercise-row-meta", "Improviso")
      assert has_element?(view, "#exercises-#{ear.id} .category-marker")
      assert has_element?(view, "#exercises-#{ear.id} .exercise-row-meta", "Ouvido")
    end
  end

  describe "search and filter" do
    setup %{scope: scope} do
      for n <- 1..3, do: exercise_fixture(scope, %{name: "Scale #{n}", category: :theory})
      for n <- 1..8, do: exercise_fixture(scope, %{name: "Picking #{n}", category: :technique})
      :ok
    end

    test "renders the intro, a labelled search and a filter row of dotless chips", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercises-header p#exercises-intro")
      assert has_element?(view, "#exercise-filter-form label.field-label[for='exercise-search']")
      refute has_element?(view, "#exercise-filter-form label.sr-only")
      refute has_element?(view, "#exercise-filter-form .search-field-icon")
      refute has_element?(view, "#exercise-category-label")
      assert has_element?(view, "#exercise-category-chips[role='group'][aria-label]")
      assert has_element?(view, "#exercise-category-chips #category-chip-theory .category-name")
      refute has_element?(view, "#exercise-category-chips .category-marker")
      refute has_element?(view, "#exercise-filter-form .category-marker")
    end

    test "states the split and updates it", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")
      assert has_element?(view, "#exercises-count", "11 exercícios: 11 seus, 0 modelos")
      assert item_ids(view) == 11

      assert has_element?(view, "#category-chip-all[aria-pressed=true]")

      view |> element("#category-chip-theory") |> render_click()

      assert_patch(view, ~p"/exercises?#{%{category: "theory"}}")
      assert has_element?(view, "#exercises-count", "3 exercícios: 3 seus, 0 modelos")
      assert has_element?(view, "#category-chip-theory[aria-pressed=true]")
      assert has_element?(view, "#category-chip-all[aria-pressed=false]")
      assert item_ids(view) == 3

      view |> element("#category-chip-all") |> render_click()
      assert_patch(view, ~p"/exercises")
      assert has_element?(view, "#exercises-count", "11 exercícios: 11 seus, 0 modelos")
    end

    test "pressing the selected chip clears the category", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises?category=theory")

      view |> element("#category-chip-theory") |> render_click()

      assert_patch(view, ~p"/exercises")
      assert has_element?(view, "#exercises-count", "11 exercícios: 11 seus, 0 modelos")
    end

    test "search keeps q in the address", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")

      view
      |> form("#exercise-filter-form", %{"q" => "pick"})
      |> render_change()

      assert_patch(view, ~p"/exercises?#{%{q: "pick"}}")
      assert has_element?(view, "#exercises-count", "8 exercícios: 8 seus, 0 modelos")
      assert has_element?(view, "#exercise-search[value='pick']")
    end

    test "search and category combine and are carried by item links", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises?category=theory&q=scale")

      assert has_element?(view, "#exercises-count", "3 exercícios: 3 seus, 0 modelos")
      assert has_element?(view, "#category-chip-theory[aria-pressed=true]")
      refute has_element?(view, "#exercise-category-filter")
      assert has_element?(view, "#exercises-mine a[id^=edit-][href$='?category=theory&q=scale']")
      assert has_element?(view, "#new-exercise[href='/exercises/new?category=theory&q=scale']")
    end

    test "an invalid category falls back to all", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises?category=bogus")
      assert has_element?(view, "#exercises-count", "11 exercícios: 11 seus, 0 modelos")
      assert has_element?(view, "#category-chip-all[aria-pressed=true]")
    end

    test "no results shows the group's sentence and offers to clear, with one primary button",
         %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises?q=zzz&origin=mine")

      assert has_element?(view, "#exercises-mine-empty", "Nenhum exercício seu com esse filtro.")
      refute has_element?(view, "#exercises-templates")
      assert has_element?(view, "#exercises-count", "0 exercícios: 0 seus")
      assert has_element?(view, "#clear-filters.outline-button")
      assert primary_count(view) == 1
      refute has_element?(view, "#exercises-empty")
      assert item_ids(view) == 0

      view |> element("#clear-filters") |> render_click()
      assert_patch(view, ~p"/exercises")
      refute has_element?(view, "#exercises-mine-empty")
      refute has_element?(view, "#clear-filters")
      assert has_element?(view, "#origin-option-all[aria-pressed=true]")
      assert item_ids(view) == 11
    end

    test "with no filter there is no clear button", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")
      refute has_element?(view, "#clear-filters")
    end
  end

  describe "material text" do
    defp material(view, ex),
      do:
        view
        |> element("#exercises-#{ex.id} .exercise-row-material")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.text()
        |> String.trim()

    defp videos(n),
      do:
        Gettext.ngettext(
          FretmonkWeb.Gettext,
          "exercise.material.part.videos.one",
          "exercise.material.part.videos.other",
          n,
          count: n
        )

    defp with_clips(scope, count, attrs) do
      {:ok, ex, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_clips(count, attrs)
        )

      ex
    end

    test "shows instructions only, 1 video and 3 videos", %{conn: conn, scope: scope} do
      none = exercise_fixture(scope, %{name: "None"})
      one = with_clips(scope, 1, %{name: "One"})
      three = with_clips(scope, 3, %{name: "Three"})
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert material(view, none) ==
               Gettext.gettext(FretmonkWeb.Gettext, "exercise.material.instructions_only")

      assert material(view, one) == videos(1)
      assert material(view, three) == videos(3)
      assert videos(1) != videos(3)
    end

    test "two clips from one video count twice", %{conn: conn, scope: scope} do
      attrs =
        exercise_attrs_with_clips(2, %{name: "Same"})
        |> Map.update!("clips", fn clips ->
          Map.new(clips, fn {k, c} -> {k, Map.put(c, "video_id", "vid00000001")} end)
        end)

      {:ok, ex, _} = Fretmonk.Exercises.create_exercise(scope, attrs)
      {:ok, view, _} = live(conn, ~p"/exercises")
      assert material(view, ex) == videos(2)
    end

    test "tablature alone, and with videos", %{conn: conn, scope: scope} do
      {:ok, only, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(notes: [[1, 1, 3, nil]], name: "Tab only")
        )

      {:ok, both, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_clips(2, %{name: "Tab and clips"})
          |> Map.merge(exercise_attrs_with_tablature(notes: [[1, 1, 3, nil]]))
          |> Map.put("name", "Tab and clips")
          |> Map.update!("clips", fn clips ->
            Map.new(clips, fn {k, c} -> {k, Map.put(c, "video_id", "vid00000001")} end)
          end)
        )

      blank = exercise_fixture(scope, %{name: "Blank staff"})
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert material(view, only) == "tablatura"
      assert material(view, both) == "2 vídeos · tablatura"
      assert material(view, blank) == "Só instruções"
    end

    test "fretboard variants", %{conn: conn, scope: scope} do
      clips = &exercise_attrs_with_clips(&1, %{name: "Clips #{&1}"})

      with_clips = fn n, name, extra ->
        attrs =
          n
          |> clips.()
          |> Map.merge(extra)
          |> Map.put("name", name)
          |> Map.update!("clips", fn clips ->
            Map.new(clips, fn {k, c} -> {k, Map.put(c, "video_id", "vid00000001")} end)
          end)

        {:ok, ex, _} = Fretmonk.Exercises.create_exercise(scope, attrs)
        ex
      end

      fretboard = %{"fretboard" => Jason.encode!(fretboard_config())}

      all =
        with_clips.(
          1,
          "All",
          Map.merge(fretboard, exercise_attrs_with_tablature(notes: [[1, 1, 3, nil]]))
        )

      two = with_clips.(2, "Two", fretboard)

      {:ok, only, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_fretboard(%{}, [], %{name: "Only"})
        )

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert material(view, all) == "1 vídeo · tablatura · braço"
      assert material(view, only) == "braço"
      assert material(view, two) == "2 vídeos · braço"
    end

    test "the chord count shows in the list", %{conn: conn, scope: scope} do
      attrs = exercise_attrs_with_chords([chord_fixture(), chord_fixture()], %{name: "Chords"})
      {:ok, ex, _} = Fretmonk.Exercises.create_exercise(scope, attrs)

      {:ok, view, _} = live(conn, ~p"/exercises")
      assert material(view, ex) == "2 acordes"
    end

    test "a manual drawing with no marks lists as fretboard", %{conn: conn, scope: scope} do
      {:ok, empty, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_fretboard(%{"mode" => "manual", "marks" => [], "name" => ""}, [], %{
            name: "Empty manual"
          })
        )

      {:ok, view, _} = live(conn, ~p"/exercises")
      assert material(view, empty) == "braço"
    end

    test "pt-BR plural", %{scope: scope} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      _ = scope

      text = &FretmonkWeb.ExerciseComponents.material_text(%{clips: &1})
      assert text.(1) == "1 vídeo"
      assert text.(2) == "2 vídeos"

      assert text.(0) ==
               Gettext.gettext(FretmonkWeb.Gettext, "exercise.material.instructions_only")
    end
  end

  test "the count uses the singular for one exercise", %{conn: conn, scope: scope} do
    exercise_fixture(scope, %{name: "Only"})
    {:ok, view, _} = live(conn, ~p"/exercises")
    assert has_element?(view, "#exercises-count", "1 exercício: 1 seu, 0 modelos")
    refute has_element?(view, "#exercises-count", "exercícios")
  end

  test "the count uses the plural from two exercises", %{conn: conn, scope: scope} do
    exercise_fixture(scope, %{name: "Um"})
    exercise_fixture(scope, %{name: "Dois"})

    Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")

    for {key, one, other} <- [
          {"exercises.count_total", "1 exercício", "11 exercícios"},
          {"exercises.count_mine", "1 seu", "11 seus"},
          {"exercises.count_templates", "1 modelo", "11 modelos"}
        ] do
      assert Gettext.ngettext(FretmonkWeb.Gettext, "#{key}.one", "#{key}.other", 1) == one
      assert Gettext.ngettext(FretmonkWeb.Gettext, "#{key}.one", "#{key}.other", 11) == other
    end

    {:ok, view, _} = live(conn, ~p"/exercises")
    assert has_element?(view, "#exercises-count", "2 exercícios: 2 seus, 0 modelos")
  end

  test "signed-out visitors are redirected" do
    conn = Phoenix.ConnTest.build_conn() |> get(~p"/exercises")
    assert redirected_to(conn) =~ "/sign-in?return_to="
  end

  describe "templates" do
    test "a new user sees the templates group and the empty own group", %{conn: conn} do
      t = template_fixture(%{texts: %{"pt" => %{"name" => "Cromático", "instructions" => "x"}}})

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercises-templates #exercises-#{t.id}[data-origin=template]")
      assert has_element?(view, "#exercises-#{t.id} .exercise-row-meta", "Time Fretmonk")
      assert has_element?(view, "#exercises-#{t.id} .origin-tag", "Modelo")
      assert has_element?(view, "#exercises-#{t.id} .exercise-row-material", "Só instruções")
      assert has_element?(view, "#customize-#{t.id}[href^='/exercises/new?template=#{t.id}']")
      refute has_element?(view, "#edit-#{t.id}")
      refute has_element?(view, "#delete-#{t.id}")

      assert has_element?(
               view,
               "#exercises-mine-empty",
               "Você ainda não tem exercícios seus. Crie um novo ou personalize um modelo."
             )

      refute has_element?(view, "#exercises-invitation")
      assert primary_count(view) == 1
      assert has_element?(view, "#exercises-count", "1 exercício: 0 seus, 1 modelo")
      refute has_element?(view, "#exercises-empty")
    end

    test "own rows get the own tag in the first group", %{conn: conn, scope: scope} do
      t = template_fixture()
      own = exercise_fixture(scope)

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercises-mine #exercises-#{own.id}[data-origin=own]")
      assert has_element?(view, "#exercises-#{own.id} .origin-tag", "Seu")
      assert has_element?(view, "#exercises-#{own.id} .exercise-row-meta", "criado por você")
      assert has_element?(view, "#edit-#{own.id}")
      assert has_element?(view, "#exercises-templates #exercises-#{t.id}[data-origin=template]")
      refute has_element?(view, "#exercises-mine-empty")
      assert has_element?(view, "#exercises-count", "2 exercícios: 1 seu, 1 modelo")

      html = render(view)
      {mine, _} = :binary.match(html, "exercises-mine-heading")
      {templates, _} = :binary.match(html, "exercises-templates-heading")
      assert mine < templates
    end

    test "the count is own plus templates and follows search", %{conn: conn, scope: scope} do
      template_fixture(%{texts: %{"pt" => %{"name" => "Escala A", "instructions" => ""}}})
      template_fixture(%{texts: %{"pt" => %{"name" => "Arpejo B", "instructions" => ""}}})
      exercise_fixture(scope, %{name: "Escala minha"})

      {:ok, view, _} = live(conn, ~p"/exercises")
      assert has_element?(view, "#exercises-count", "3 exercícios: 1 seu, 2 modelos")
      assert has_element?(view, "#origin-option-all .segmented-count", "3")
      assert has_element?(view, "#origin-option-mine .segmented-count", "1")
      assert has_element?(view, "#origin-option-templates .segmented-count", "2")

      view |> form("#exercise-filter-form", %{"q" => "escala"}) |> render_change()
      assert has_element?(view, "#exercises-count", "2 exercícios: 1 seu, 1 modelo")
      assert has_element?(view, "#origin-option-all .segmented-count", "2")
      assert has_element?(view, "#origin-option-templates .segmented-count", "1")
      assert names(view) == ["Escala minha", "Escala A"]
    end

    test "the empty state shows only when there are no exercises and no templates", %{conn: conn} do
      hidden_template_fixture()

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercises-empty")
      refute has_element?(view, "#exercises-invitation")
      assert primary_count(view) == 1
      assert has_element?(view, "#empty-new-exercise.outline-button")
      refute has_element?(view, "#exercises-count")
    end
  end

  describe "load failure" do
    setup %{scope: scope}, do: %{exercise: exercise_fixture(scope, %{name: "Escalas"})}

    test "a failed load shows the failure block in the frame and retry loads again", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")
      assert_push_event(view, "exercises:loaded", %{status: "ok"})
      assert has_element?(view, "#exercises-region #exercises-mine-list")

      FaultInjection.fail_next!({:load, "exercises"})
      view |> form("#exercise-filter-form", %{q: "esc"}) |> render_change()
      assert_patch(view)

      assert_push_event(view, "exercises:loaded", %{status: "failed"})
      assert has_element?(view, "#exercises-load-failed")
      assert has_element?(view, "#exercises-load-retry")
      assert has_element?(view, "#top-bar")
      refute has_element?(view, "#exercises")
      refute has_element?(view, "#exercises-empty")
      refute has_element?(view, ".exercise-group-empty")

      view |> element("#exercises-load-retry") |> render_click()

      assert_push_event(view, "exercises:loaded", %{status: "ok"})
      refute has_element?(view, "#exercises-load-failed")
      assert has_element?(view, "#exercises-mine .exercise-row-name", "Escalas")
    end

    test "the retry_load event reruns the query", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/exercises")
      FaultInjection.fail_next!({:load, "exercises"})
      view |> form("#exercise-filter-form", %{q: "e"}) |> render_change()
      assert has_element?(view, "#exercises-load-failed")

      render_hook(view, "retry_load", %{})

      assert_push_event(view, "exercises:loaded", %{status: "ok"})
      refute has_element?(view, "#exercises-load-failed")
    end
  end

  describe "two-press delete" do
    import Fretmonk.PlansFixtures

    alias Fretmonk.Exercises

    test "own rows render the delete button with its impact and alert slots", %{
      conn: conn,
      scope: scope
    } do
      e = exercise_fixture(scope, %{name: "Escalas"})
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(
               view,
               "#delete-#{e.id}[data-two-press-delete][data-state=idle][data-exercise-id='#{e.id}']"
             )

      assert has_element?(view, "#delete-impact-#{e.id}")
      assert has_element?(view, "#delete-error-#{e.id}[role=alert]")
    end

    test "row buttons are compact outline pills; delete is danger only when armed", %{
      conn: conn,
      scope: scope
    } do
      e = exercise_fixture(scope, %{name: "Escalas"})
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#delete-#{e.id}.outline-button.button-compact")
      refute has_element?(view, "#delete-#{e.id}.block-action-danger")
      assert has_element?(view, "#edit-#{e.id}.outline-button.button-compact")
    end

    test "delete_impact replies nil when the exercise is in no block", %{conn: conn, scope: scope} do
      e = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/exercises")

      render_hook(view, "delete_impact", %{"id" => e.id})
      assert_reply(view, %{impact: nil})
    end

    test "delete_impact replies with the plural text when blocks use it", %{
      conn: conn,
      scope: scope
    } do
      e = exercise_fixture(scope)
      plan = plan_fixture(scope)
      block_fixture(scope, plan, e, %{day: 1})
      block_fixture(scope, plan, e, %{day: 2})
      {:ok, view, _} = live(conn, ~p"/exercises")

      render_hook(view, "delete_impact", %{"id" => e.id})
      assert_reply(view, %{impact: impact})
      assert impact =~ "2"
    end

    test "delete_impact replies nil for another user's exercise", %{conn: conn} do
      other = exercise_fixture(scope_fixture(Fretmonk.AccountsFixtures.user_fixture()))
      {:ok, view, _} = live(conn, ~p"/exercises")

      render_hook(view, "delete_impact", %{"id" => other.id})
      assert_reply(view, %{impact: nil})
    end

    test "delete_exercise removes the row, updates the counts and the plan blocks", %{
      conn: conn,
      scope: scope
    } do
      doomed = exercise_fixture(scope, %{name: "Doomed"})
      keep = exercise_fixture(scope, %{name: "Keep"})
      plan = plan_fixture(scope)
      block_fixture(scope, plan, doomed, %{day: 1})
      {:ok, view, _} = live(conn, ~p"/exercises")
      assert has_element?(view, "#exercises-count", "2 exercícios: 2 seus, 0 modelos")

      render_hook(view, "delete_exercise", %{"id" => doomed.id})
      assert_reply(view, %{status: "deleted", message: message})
      assert message =~ "excluído"

      refute has_element?(view, "#exercises-#{doomed.id}")
      assert has_element?(view, "#exercises-#{keep.id}")
      assert has_element?(view, "#exercises-count", "1 exercício: 1 seu, 0 modelos")
      assert has_element?(view, "#origin-option-mine .segmented-count", "1")
      assert Exercises.get_exercise(scope, doomed.id) == nil
      assert Fretmonk.Plans.count_blocks_using_exercise(scope, doomed.id) == 0
    end

    test "deleting the last own exercise shows the empty own group", %{conn: conn, scope: scope} do
      template_fixture()
      e = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/exercises")
      refute has_element?(view, "#exercises-mine-empty")

      render_hook(view, "delete_exercise", %{"id" => e.id})
      assert_reply(view, %{status: "deleted"})
      assert has_element?(view, "#exercises-mine-empty", "Você ainda não tem exercícios seus")
    end

    test "deleting the copy of a template drops the template's own-version note", %{
      conn: conn,
      scope: scope
    } do
      t = template_fixture()
      {:ok, copy, _} = Exercises.create_exercise(scope, valid_exercise_attrs(), template_id: t.id)

      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(
               view,
               "#exercises-#{t.id} .exercise-row-meta",
               "você tem uma versão sua"
             )

      render_hook(view, "delete_exercise", %{"id" => copy.id})
      assert_reply(view, %{status: "deleted"})
      refute has_element?(view, "#exercises-#{t.id} .exercise-row-meta", "versão sua")
      assert has_element?(view, "#exercises-#{t.id}")
    end

    test "an exercise already deleted elsewhere also replies deleted", %{
      conn: conn,
      scope: scope
    } do
      e = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/exercises")
      :ok = Exercises.delete_exercise(scope, e.id)

      render_hook(view, "delete_exercise", %{"id" => e.id})
      assert_reply(view, %{status: "deleted"})
      refute has_element?(view, "#exercises-#{e.id}")
    end

    test "a template is refused and nothing is deleted", %{conn: conn} do
      t = template_fixture()
      {:ok, view, _} = live(conn, ~p"/exercises")

      render_hook(view, "delete_exercise", %{"id" => t.id})
      assert_reply(view, %{status: "refused"})
      assert has_element?(view, "#exercises-#{t.id}")
    end

    test "another user's exercise is not deleted", %{conn: conn} do
      other_scope = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())
      other = exercise_fixture(other_scope)
      {:ok, view, _} = live(conn, ~p"/exercises")

      render_hook(view, "delete_exercise", %{"id" => other.id})
      assert_reply(view, %{status: "deleted"})
      assert Exercises.get_exercise(other_scope, other.id)
    end

    test "an armed delete seam replies failed and keeps the row", %{conn: conn, scope: scope} do
      e = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/exercises")
      FaultInjection.fail_next!(:exercise_delete)

      render_hook(view, "delete_exercise", %{"id" => e.id})
      assert_reply(view, %{status: "failed", message: message})
      assert message =~ "não foi excluído"
      assert has_element?(view, "#exercises-#{e.id}")
      assert Exercises.get_exercise(scope, e.id)
    end
  end

  describe "toolbar (018)" do
    test "groups the origin filter, the filter form and the count, with a placeholder on the search",
         %{conn: conn, scope: scope} do
      exercise_fixture(scope, %{name: "Spider walk"})
      {:ok, view, _} = live(conn, ~p"/exercises")

      assert has_element?(view, "#exercise-toolbar #exercise-origin-filter")
      assert has_element?(view, "#exercise-toolbar #exercise-filter-form")
      assert has_element?(view, "#exercise-toolbar #exercises-count")
      assert has_element?(view, "#exercise-search[placeholder='Nome do exercício']")
    end
  end

  defp copied_plan!(scope) do
    source = Fretmonk.GalleryFixtures.shared_template_plan!()

    {:ok, %{plan: plan}} =
      Fretmonk.Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

    {plan, source}
  end

  describe "origin of copied exercises" do
    test "says copied exercises were customized from a template, and own ones created", %{
      conn: conn,
      scope: scope
    } do
      copied_plan!(scope)
      exercise_fixture(scope, %{name: "Meu exercício"})

      {:ok, view, _} = live(conn, ~p"/exercises")

      metas =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#exercises-mine .exercise-row-meta")
        |> Enum.map(&LazyHTML.text/1)

      assert Enum.count(metas, &(&1 =~ "personalizado a partir de um modelo")) == 2
      assert Enum.count(metas, &(&1 =~ "criado por você")) == 1
    end
  end

  test "the material line counts audio", %{conn: conn, scope: scope} do
    {:ok, two, _} =
      Fretmonk.Exercises.create_exercise(
        scope,
        Fretmonk.ExercisesFixtures.exercise_attrs_with_audio(2, %{name: "Com áudio"})
      )

    {:ok, view, _} = live(conn, ~p"/exercises")

    assert view |> element("#exercises-#{two.id} .exercise-row-material") |> render() =~
             "2 áudios"
  end

  describe "read-only own exercises after a move to Free (068 US3)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_exercises: 3]

    setup %{scope: scope} do
      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :exercises)
      exercises = seed_exercises(scope, max + 2, [])
      set_tier(scope, :free)
      %{exercises: exercises, max: max}
    end

    test "the Tag is on the two least recently changed exercises only", %{
      conn: conn,
      exercises: exercises
    } do
      {:ok, view, _} = live(conn, ~p"/exercises")
      {read_only, editable} = Enum.split(exercises, 2)

      for exercise <- read_only do
        assert has_element?(view, "#exercise-read-only-tag-#{exercise.id}")
        # Open and delete stay on a read-only exercise.
        assert has_element?(view, "#edit-#{exercise.id}")
        assert has_element?(view, "#delete-#{exercise.id}")
      end

      for exercise <- editable,
          do: refute(has_element?(view, "#exercise-read-only-tag-#{exercise.id}"))
    end

    test "deleting an editable exercise promotes the next read-only one", %{
      conn: conn,
      scope: scope,
      exercises: exercises
    } do
      {:ok, view, _} = live(conn, ~p"/exercises")
      [_oldest, second | _] = exercises
      assert has_element?(view, "#exercise-read-only-tag-#{second.id}")

      render_hook(view, "delete_exercise", %{"id" => List.last(exercises).id})
      refute Fretmonk.Exercises.get_exercise(scope, List.last(exercises).id)

      refute has_element?(view, "#exercise-read-only-tag-#{second.id}")
    end

    test "a copied exercise is never marked", %{conn: conn, scope: scope} do
      # Created while the account was Pro, then turned into a gallery copy.
      set_tier(scope, :pro)
      copied = exercise_fixture(scope, %{name: "Copied"}) |> make_copy()
      set_tier(scope, :free)
      {:ok, view, _} = live(conn, ~p"/exercises")

      refute has_element?(view, "#exercise-read-only-tag-#{copied.id}")
    end

    test "Pro shows no Tag", %{conn: conn, scope: scope, exercises: exercises} do
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/exercises")

      for exercise <- exercises,
          do: refute(has_element?(view, "#exercise-read-only-tag-#{exercise.id}"))
    end

    defp make_copy(exercise) do
      {1, _} =
        Fretmonk.Repo.update_all(
          from(e in Fretmonk.Exercises.Exercise, where: e.id == ^exercise.id),
          set: [
            source_key: "team/plan",
            source_title: "A plan",
            source_author: "team",
            updated_at: DateTime.add(DateTime.utc_now(), -3600)
          ]
        )

      exercise
    end
  end
end
