defmodule GuitarRitualWeb.PlanLiveTest do
  # The fault-injection seam is global, so this file does not run concurrently.
  use GuitarRitualWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import GuitarRitual.ExercisesFixtures
  import GuitarRitual.TemplatesFixtures
  import GuitarRitual.PlansFixtures, except: [change: 1, change: 2]

  alias GuitarRitual.Exercises.FaultInjection
  alias GuitarRitual.Plans
  alias GuitarRitual.PlansFixtures

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  defp add_change(exercise, day \\ 3) do
    PlansFixtures.change("add", %{
      "block_id" => Ecto.UUID.generate(),
      "exercise_id" => exercise.id,
      "day" => day
    })
  end

  test "signed-out visitors are redirected to sign in" do
    assert {:error, {:redirect, %{to: "/sign-in?return_to=%2Fplan"}}} =
             live(Phoenix.ConnTest.build_conn(), ~p"/plan")
  end

  describe "empty state" do
    test "offers to create the plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#plan-empty")
      assert has_element?(view, "#create-plan")
      refute has_element?(view, "#plan-board")
    end

    test "the library is shown after creating the plan", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#create-plan") |> render_click()
      assert has_element?(view, "#library-exercise-#{exercise.id}")
    end

    test "creating twice leaves one plan and shows the board", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#create-plan") |> render_click()
      assert has_element?(view, "#plan-board[phx-hook='PlanBoard'][phx-update='ignore']")
      refute has_element?(view, "#plan-empty")

      # A second tab still on the empty state creates again: same plan.
      {:ok, stale, _} = live(conn, ~p"/plan")
      assert has_element?(stale, "#plan-board")
      render_click(view, "create_plan", %{})
      assert {:ok, plan} = Plans.create_plan(scope)
      assert Plans.get_plan(scope).id == plan.id
    end
  end

  describe "with a plan" do
    setup %{scope: scope} do
      %{plan: plan_fixture(scope)}
    end

    test "renders header, summary, board, library and leave dialog", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#plan-header")
      assert has_element?(view, "#plan-heading")
      assert has_element?(view, "#plan-intro")

      assert has_element?(
               view,
               "#plan-header .page-header-aside #practice-today[href='/practice']"
             )

      assert has_element?(view, "dl#plan-summary .inline-stat dt")
      assert has_element?(view, "dl#plan-summary dd#week-total[phx-update='ignore']")
      assert has_element?(view, "dl#plan-summary dd#study-days[phx-update='ignore']")
      assert has_element?(view, "#plan-main #plan-board")
      assert has_element?(view, "#plan-library")
      assert has_element?(view, "#plan-save-indicator[role='status']")
      refute has_element?(view, "#plan-status")
      assert has_element?(view, "#plan-alert[role='alert']")
      assert has_element?(view, "#plan-leave-dialog #plan-leave-stay")
      assert has_element?(view, "#plan-leave-dialog #plan-leave-discard")
      assert has_element?(view, "nav a[aria-current='page'][href='/plan']")
    end

    test "puts the library before the week and has no link to other plans", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")
      html = render(view)

      {library, _} = :binary.match(html, ~s(id="plan-library"))
      {main, _} = :binary.match(html, ~s(id="plan-main"))
      assert library < main
      refute html =~ "Meus planos"
      refute has_element?(view, "a[href='/plans']")
    end

    test "load replies retry once when the load seam is armed, then ok", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")

      FaultInjection.fail_next!({:load, "plan"})
      render_hook(view, "load", %{})
      assert_reply(view, %{status: "retry"})

      render_hook(view, "load", %{})
      assert_reply(view, %{status: "ok"})
    end

    test "load replies with the snapshot", %{conn: conn, scope: scope, plan: plan} do
      exercise = exercise_fixture(scope, %{name: "Escalas"})
      block = block_fixture(scope, plan, exercise, %{day: 3})
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "load", %{})

      assert_reply(view, %{
        status: "ok",
        plan: %{id: plan_id, blocks: [%{id: block_id, exercise_name: "Escalas", day: 3}]}
      })

      assert plan_id == plan.id
      assert block_id == block.id
    end

    test "change replies ok with the canonical block", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")
      change = add_change(exercise)

      render_hook(view, "change", change)
      assert_reply(view, %{status: "ok", block: %{day: 3, position: 0}})

      render_hook(view, "change", change)
      assert_reply(view, %{status: "ok", duplicate: true})
      assert length(Plans.snapshot(scope).blocks) == 1
    end

    test "change replies invalid, full, gone and retry", %{conn: conn, scope: scope, plan: plan} do
      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "change", add_change(exercise, 9))
      assert_reply(view, %{status: "invalid", errors: %{day: message}})
      assert is_binary(message)
      refute message =~ "plan.error"

      seed_blocks(scope, plan, 5, 30)
      render_hook(view, "change", add_change(exercise, 5))
      assert_reply(view, %{status: "full", day: 5, message: full})
      refute full =~ "plan.error"

      render_hook(view, "change", add_change(%{id: Ecto.UUID.generate()}))
      assert_reply(view, %{status: "gone", message: _})

      FaultInjection.fail_next!(:plan_change)
      render_hook(view, "change", add_change(exercise, 1))
      assert_reply(view, %{status: "retry", message: _})

      # The seam fires once: the same change then succeeds.
      render_hook(view, "change", add_change(exercise, 1))
      assert_reply(view, %{status: "ok"})
    end
  end

  describe "block edits" do
    setup %{scope: scope} do
      plan = plan_fixture(scope)
      block = block_fixture(scope, plan, exercise_fixture(scope), %{day: 2})
      %{block: block}
    end

    test "update replies ok and stores the value", %{conn: conn, scope: scope, block: block} do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change("update", %{
          "block_id" => block.id,
          "field" => "duration_minutes",
          "value" => 45
        })
      )

      assert_reply(view, %{status: "ok"})
      assert [%{duration_minutes: 45}] = Plans.snapshot(scope).blocks
    end

    test "update replies invalid with a translated message", %{conn: conn, block: block} do
      {:ok, view, _} = live(conn, ~p"/plan")

      for {field, value} <- [
            {"duration_minutes", 7},
            {"start_bpm", 39},
            {"notes", String.duplicate("a", 2001)}
          ] do
        render_hook(
          view,
          "change",
          PlansFixtures.change("update", %{
            "block_id" => block.id,
            "field" => field,
            "value" => value
          })
        )

        key = String.to_existing_atom(field)
        assert_reply(view, %{status: "invalid", errors: %{^key => message}})
        assert is_binary(message)
        refute message =~ "error."
      end
    end

    test "set_tool replies ok, then invalid for other tools", %{
      conn: conn,
      scope: scope,
      block: block
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change("set_tool", %{
          "block_id" => block.id,
          "tool" => "metronome",
          "on" => true
        })
      )

      assert_reply(view, %{status: "ok"})
      assert [%{tools: [:metronome]}] = Plans.snapshot(scope).blocks

      render_hook(
        view,
        "change",
        PlansFixtures.change("set_tool", %{
          "block_id" => block.id,
          "tool" => "tuner",
          "on" => true
        })
      )

      assert_reply(view, %{status: "invalid", errors: %{tool: message}})
      refute message =~ "plan.error"
    end

    test "editing a removed block replies gone", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change("update", %{
          "block_id" => Ecto.UUID.generate(),
          "field" => "notes",
          "value" => "x"
        })
      )

      assert_reply(view, %{status: "gone", message: _})
    end
  end

  describe "move, duplicate and remove" do
    setup %{scope: scope} do
      plan = plan_fixture(scope)
      %{plan: plan, block: block_fixture(scope, plan, exercise_fixture(scope), %{day: 2})}
    end

    test "move replies ok, then unavailable at the edge", %{conn: conn, block: block} do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change("move", %{"block_id" => block.id, "direction" => "next_day"})
      )

      assert_reply(view, %{status: "ok"})

      render_hook(
        view,
        "change",
        PlansFixtures.change("move", %{"block_id" => block.id, "direction" => "up"})
      )

      assert_reply(view, %{status: "unavailable", message: message})
      assert is_binary(message)
    end

    test "move into a full day replies full", %{
      conn: conn,
      scope: scope,
      plan: plan,
      block: block
    } do
      seed_blocks(scope, plan, 3, 30)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change("move", %{"block_id" => block.id, "direction" => "next_day"})
      )

      assert_reply(view, %{status: "full", day: 3, message: _})
    end

    test "duplicate replies with the canonical copy and refuses a full day",
         %{conn: conn, scope: scope, plan: plan, block: block} do
      {:ok, view, _} = live(conn, ~p"/plan")
      new_id = Ecto.UUID.generate()

      render_hook(
        view,
        "change",
        PlansFixtures.change("duplicate", %{"block_id" => block.id, "new_block_id" => new_id})
      )

      assert_reply(view, %{status: "ok", block: %{id: ^new_id, position: 1}})

      seed_blocks(scope, plan, 4, 30)
      [full | _] = Enum.filter(Plans.snapshot(scope).blocks, &(&1.day == 4))

      render_hook(
        view,
        "change",
        PlansFixtures.change("duplicate", %{
          "block_id" => full.id,
          "new_block_id" => Ecto.UUID.generate()
        })
      )

      assert_reply(view, %{status: "full", day: 4, message: _})
    end

    test "remove replies ok, then gone for the same block", %{
      conn: conn,
      scope: scope,
      block: block
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "change", PlansFixtures.change("remove", %{"block_id" => block.id}))
      assert_reply(view, %{status: "ok"})
      assert Plans.snapshot(scope).blocks == []

      render_hook(view, "change", PlansFixtures.change("remove", %{"block_id" => block.id}))
      assert_reply(view, %{status: "gone", message: _})
    end
  end

  describe "library" do
    setup %{scope: scope} do
      plan_fixture(scope)
      :ok
    end

    test "lists exercises as add buttons with their defaults", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Arpejos", default_duration_minutes: 25})
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(
               view,
               "#library-items #library-exercise-#{exercise.id}[data-exercise-id='#{exercise.id}'][data-duration='25']"
             )

      assert has_element?(view, "#library-items[phx-hook='PlanLibrary']")
      assert has_element?(view, "#library-new-exercise[href='/exercises/new?from=plan']")
      refute has_element?(view, "#library-empty")
    end

    test "filters by search and category like the Exercises screen", %{conn: conn, scope: scope} do
      scales = exercise_fixture(scope, %{name: "Escalas maiores", category: :technique})
      chords = exercise_fixture(scope, %{name: "Acordes", category: :theory})
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> form("#library-filter", %{"q" => "escal"}) |> render_change()
      assert has_element?(view, "#library-exercise-#{scales.id}")
      refute has_element?(view, "#library-exercise-#{chords.id}")

      view |> form("#library-filter", %{"q" => ""}) |> render_change()
      view |> element("#library-category-theory") |> render_click()
      refute has_element?(view, "#library-exercise-#{scales.id}")
      assert has_element?(view, "#library-exercise-#{chords.id}")
    end

    test "renders the search placeholder, the add-to line and compact category chips", %{
      conn: conn,
      scope: scope
    } do
      exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#library-new-exercise.outline-button", "Criar novo exercício")
      assert has_element?(view, "#library-add-to[phx-update='ignore']")
      assert has_element?(view, "#library-q[type='search'][placeholder]")
      assert has_element?(view, "#library-categories[role='group'] .chip-compact")
      assert has_element?(view, "#library-category-all[aria-pressed='true']")
      assert has_element?(view, "#library-category-technique[aria-pressed='false']")
      refute has_element?(view, "#library-category")
    end

    test "a category chip is exclusive, keeps the search and unknown values mean all", %{
      conn: conn,
      scope: scope
    } do
      scales = exercise_fixture(scope, %{name: "Escalas maiores", category: :technique})
      chords = exercise_fixture(scope, %{name: "Acordes", category: :theory})
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#library-category-theory") |> render_click()
      assert has_element?(view, "#library-category-theory[aria-pressed='true']")
      assert has_element?(view, "#library-category-all[aria-pressed='false']")
      refute has_element?(view, "#library-exercise-#{scales.id}")

      # The search keeps the chosen category.
      view |> form("#library-filter", %{"q" => "acor"}) |> render_change()
      assert has_element?(view, "#library-category-theory[aria-pressed='true']")
      assert has_element?(view, "#library-exercise-#{chords.id}")

      view |> form("#library-filter", %{"q" => "escal"}) |> render_change()
      assert has_element?(view, "#library-no-results")

      render_click(view, "library_category", %{"category" => "bogus"})
      assert has_element?(view, "#library-category-all[aria-pressed='true']")
      assert has_element?(view, "#library-exercise-#{scales.id}")
    end

    test "an item shows its category and duration as meta, with no origin badge", %{
      conn: conn,
      scope: scope
    } do
      exercise =
        exercise_fixture(scope, %{category: :technique, default_duration_minutes: 15})

      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(
               view,
               "#library-exercise-#{exercise.id} .library-item-meta",
               "Técnica · 15 min"
             )

      refute has_element?(view, "#library-exercise-#{exercise.id} .origin-badge")
    end

    test "no match shows a way to clear the filters", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Escalas"})
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> form("#library-filter", %{"q" => "zzz"}) |> render_change()
      assert has_element?(view, "#library-no-results")
      refute has_element?(view, "#library-empty")

      view |> element("#library-clear-filters") |> render_click()
      refute has_element?(view, "#library-no-results")
      assert has_element?(view, "#library-exercise-#{exercise.id}")
    end

    test "without exercises invites to create one", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#library-empty")
      refute has_element?(view, "#library-no-results")
      assert has_element?(view, "#library-new-exercise")
    end
  end

  describe "templates in the library" do
    test "the picker lists templates (no badge) and an invitation while own is 0",
         %{conn: conn, scope: scope} do
      template = template_fixture()
      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      item = "#library-exercise-#{template.id}"
      assert has_element?(view, item <> "[data-origin='template']")
      refute has_element?(view, "#{item} [data-role=origin-badge]")
      assert has_element?(view, "#library-invitation")

      assert has_element?(
               view,
               "#library-invitation-new-exercise[href='/exercises/new?from=plan']"
             )

      refute has_element?(view, "#library-empty")
    end

    test "no invitation once the user has an own exercise", %{conn: conn, scope: scope} do
      template_fixture()
      exercise = exercise_fixture(scope)
      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      refute has_element?(view, "#library-invitation")
      assert has_element?(view, "#library-exercise-#{exercise.id}[data-origin='own']")
    end

    test "hidden templates are not offered", %{conn: conn, scope: scope} do
      hidden = hidden_template_fixture()
      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      refute has_element?(view, "#library-exercise-#{hidden.id}")
      assert has_element?(view, "#library-empty")
    end

    test "a template added to a day appears in the snapshot with origin and name",
         %{conn: conn, scope: scope} do
      template = template_fixture()
      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "change", add_change(template))
      assert_reply(view, %{status: "ok", block: %{origin: "template"}})

      render_hook(view, "load", %{})
      assert_reply(view, %{status: "ok", plan: %{blocks: [block]}})

      assert block.origin == "template"
      assert block.exercise_name == template.name
    end
  end
end
