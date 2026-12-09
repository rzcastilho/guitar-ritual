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

  defp add_change(scope, exercise, day \\ 3) do
    PlansFixtures.change(scope, "add", %{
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
      refute has_element?(view, ".plan-board")
    end

    test "offers the gallery's team area next to creating an empty plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#plan-empty a#plan-empty-gallery[href='/gallery#gallery-team']")
      assert has_element?(view, "#plan-empty button#create-plan[phx-click='create_plan']")
    end

    test "the gallery path is offered even when the gallery has no plans", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")
      assert has_element?(view, "#plan-empty-gallery")
    end

    test "a user with a plan never sees the empty state", %{conn: conn, scope: scope} do
      PlansFixtures.plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      refute has_element?(view, "#plan-empty")
      refute has_element?(view, "#plan-empty-gallery")
    end

    test "the library is shown after creating the plan", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#create-plan") |> render_click()
      assert has_element?(view, "#library-exercise-#{exercise.id}")
    end

    test "creating the first plan makes it active and shows the board", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#create-plan") |> render_click()
      assert_patch(view)

      assert has_element?(
               view,
               "#plan-board-#{Plans.get_active_plan(scope).id}[phx-hook='PlanBoard'][phx-update='ignore']"
             )

      refute has_element?(view, "#plan-empty")
    end
  end

  describe "selection by id" do
    test "/plan/:id shows that plan, /plan the active one", %{conn: conn, scope: scope} do
      active = plan_fixture(scope, name: "Active one", active: true)
      other = plan_fixture(scope, name: "Other one", active: false)

      {:ok, view, _} = live(conn, ~p"/plan/#{other.id}")
      assert has_element?(view, "#plan-board-#{other.id}[data-plan-id='#{other.id}']")
      assert has_element?(view, "#plan-heading", "Other one")

      {:ok, view, _} = live(conn, ~p"/plan")
      assert has_element?(view, "#plan-board-#{active.id}")
    end

    test "foreign, missing and malformed ids fall back to /plan with a flash", %{conn: conn} do
      foreign = plan_fixture(scope_fixture(), [])

      for id <- [foreign.id, Ecto.UUID.generate(), "malformed"] do
        assert {:error, {:live_redirect, %{to: "/plan", flash: %{"error" => _}}}} =
                 live(conn, ~p"/plan/#{id}")
      end
    end
  end

  describe "with a plan" do
    setup %{scope: scope} do
      %{plan: plan_fixture(scope)}
    end

    test "renders header, summary, board, library and leave dialog", %{conn: conn, plan: plan} do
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
      assert has_element?(view, "#plan-main #plan-board-#{plan.id}[data-plan-id='#{plan.id}']")
      assert has_element?(view, "#plan-library")
      assert has_element?(view, "#plan-save-indicator[role='status']")
      refute has_element?(view, "#plan-status")
      assert has_element?(view, "#plan-alert[role='alert']")
      assert has_element?(view, "#plan-leave-dialog #plan-leave-stay")
      assert has_element?(view, "#plan-leave-dialog #plan-leave-discard")
      assert has_element?(view, "nav a[aria-current='page'][href='/plan']")
    end

    test "puts the week before the library and has no link to other plans", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")
      html = render(view)

      {library, _} = :binary.match(html, ~s(id="plan-library"))
      {main, _} = :binary.match(html, ~s(id="plan-main"))
      assert main < library
      refute html =~ "Meus planos"
      refute has_element?(view, "a[href='/plans']")
    end

    test "load replies retry once when the load seam is armed, then ok", %{conn: conn, plan: plan} do
      {:ok, view, _} = live(conn, ~p"/plan")

      FaultInjection.fail_next!({:load, "plan"})
      render_hook(view, "load", %{"plan_id" => plan.id})
      assert_reply(view, %{status: "retry"})

      render_hook(view, "load", %{"plan_id" => plan.id})
      assert_reply(view, %{status: "ok"})
    end

    test "load replies with the snapshot", %{conn: conn, scope: scope, plan: plan} do
      exercise = exercise_fixture(scope, %{name: "Escalas"})
      block = block_fixture(scope, plan, exercise, %{day: 3})
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "load", %{"plan_id" => plan.id})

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
      change = add_change(scope, exercise)

      render_hook(view, "change", change)
      assert_reply(view, %{status: "ok", block: %{day: 3, position: 0}})

      render_hook(view, "change", change)
      assert_reply(view, %{status: "ok", duplicate: true})
      assert length(PlansFixtures.active_snapshot(scope).blocks) == 1
    end

    test "change replies invalid, full, gone and retry", %{conn: conn, scope: scope, plan: plan} do
      exercise = exercise_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "change", add_change(scope, exercise, 9))
      assert_reply(view, %{status: "invalid", errors: %{day: message}})
      assert is_binary(message)
      refute message =~ "plan.error"

      seed_blocks(scope, plan, 5, 30)
      render_hook(view, "change", add_change(scope, exercise, 5))
      assert_reply(view, %{status: "full", day: 5, message: full})
      refute full =~ "plan.error"

      render_hook(view, "change", add_change(scope, %{id: Ecto.UUID.generate()}))
      assert_reply(view, %{status: "gone", message: _})

      FaultInjection.fail_next!(:plan_change)
      render_hook(view, "change", add_change(scope, exercise, 1))
      assert_reply(view, %{status: "retry", message: _})

      # The seam fires once: the same change then succeeds.
      render_hook(view, "change", add_change(scope, exercise, 1))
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
        PlansFixtures.change(scope, "update", %{
          "block_id" => block.id,
          "field" => "duration_minutes",
          "value" => 45
        })
      )

      assert_reply(view, %{status: "ok"})
      assert [%{duration_minutes: 45}] = PlansFixtures.active_snapshot(scope).blocks
    end

    test "update replies invalid with a translated message", %{
      conn: conn,
      scope: scope,
      block: block
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      for {field, value} <- [
            {"duration_minutes", 7},
            {"start_bpm", 39},
            {"notes", String.duplicate("a", 2001)}
          ] do
        render_hook(
          view,
          "change",
          PlansFixtures.change(scope, "update", %{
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
        PlansFixtures.change(scope, "set_tool", %{
          "block_id" => block.id,
          "tool" => "metronome",
          "on" => true
        })
      )

      assert_reply(view, %{status: "ok"})
      assert [%{tools: [:metronome]}] = PlansFixtures.active_snapshot(scope).blocks

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "set_tool", %{
          "block_id" => block.id,
          "tool" => "tuner",
          "on" => true
        })
      )

      assert_reply(view, %{status: "invalid", errors: %{tool: message}})
      refute message =~ "plan.error"
    end

    test "editing a removed block replies gone", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "update", %{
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

    test "move replies ok, then unavailable at the edge", %{
      conn: conn,
      scope: scope,
      block: block
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "move", %{"block_id" => block.id, "direction" => "next_day"})
      )

      assert_reply(view, %{status: "ok"})

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "move", %{"block_id" => block.id, "direction" => "up"})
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
        PlansFixtures.change(scope, "move", %{"block_id" => block.id, "direction" => "next_day"})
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
        PlansFixtures.change(scope, "duplicate", %{
          "block_id" => block.id,
          "new_block_id" => new_id
        })
      )

      assert_reply(view, %{status: "ok", block: %{id: ^new_id, position: 1}})

      seed_blocks(scope, plan, 4, 30)
      [full | _] = Enum.filter(PlansFixtures.active_snapshot(scope).blocks, &(&1.day == 4))

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "duplicate", %{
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

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "remove", %{"block_id" => block.id})
      )

      assert_reply(view, %{status: "ok"})
      assert PlansFixtures.active_snapshot(scope).blocks == []

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "remove", %{"block_id" => block.id})
      )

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
      plan = plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(view, "change", add_change(scope, template))
      assert_reply(view, %{status: "ok", block: %{origin: "template"}})

      render_hook(view, "load", %{"plan_id" => plan.id})
      assert_reply(view, %{status: "ok", plan: %{blocks: [block]}})

      assert block.origin == "template"
      assert block.exercise_name == template.name
    end
  end

  describe "plan list and activation" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: false)
      %{first: first, second: second}
    end

    test "lists the plans with the badge only on the active one", %{
      conn: conn,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#plan-items #plans-#{first.id}")
      assert has_element?(view, "#plan-items #plans-#{second.id}")
      assert has_element?(view, "#plan-active-badge-#{first.id}")
      refute has_element?(view, "#plan-active-badge-#{second.id}")
      refute has_element?(view, "#plan-activate-#{first.id}")
      assert has_element?(view, "#plan-activate-#{second.id}")
      refute has_element?(view, "#plan-no-active-notice")
    end

    test "the selected plan carries aria-current and the header states", %{
      conn: conn,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      assert has_element?(view, "#plan-select-#{first.id}[aria-current='page']")
      refute has_element?(view, "#plan-select-#{second.id}[aria-current]")
      assert has_element?(view, "#plan-active-state")
      refute has_element?(view, "#plan-make-active")
      assert has_element?(view, "#practice-today[href='/practice']")

      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      assert has_element?(view, "#plan-select-#{second.id}[aria-current='page']")
      assert has_element?(view, "#plan-make-active")
      assert has_element?(view, "#practice-today", "Alpha")
    end

    test "selecting a plan does not change the active one", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#plan-select-#{second.id}") |> render_click()
      assert_patch(view, ~p"/plan/#{second.id}")
      assert has_element?(view, "#plan-board-#{second.id}")
      assert Plans.get_active_plan(scope).id == first.id
    end

    test "#plan-activate-<id> moves the badge and keeps the selection", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      view |> element("#plan-activate-#{second.id}") |> render_click()

      assert Plans.get_active_plan(scope).id == second.id
      assert has_element?(view, "#plan-active-badge-#{second.id}")
      refute has_element?(view, "#plan-active-badge-#{first.id}")
      assert has_element?(view, "#plan-activate-#{first.id}")
      assert has_element?(view, "#plan-action-status")
      assert has_element?(view, "#plan-select-#{first.id}[aria-current='page']")
    end

    test "#plan-make-active activates the selected plan", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")

      view |> element("#plan-make-active") |> render_click()

      assert Plans.get_active_plan(scope).id == second.id
      refute has_element?(view, "#plan-make-active")
      assert has_element?(view, "#plan-active-state")
    end

    test "selection survives a reload", %{conn: conn, second: second} do
      {:ok, _view, _} = live(conn, ~p"/plan/#{second.id}")
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      assert has_element?(view, "#plan-select-#{second.id}[aria-current='page']")
    end

    test "a plan deleted elsewhere is the not-found flow", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      GuitarRitual.Repo.delete!(second)

      render_click(view, "activate_plan", %{
        "plan_id" => second.id,
        "request_id" => Ecto.UUID.generate()
      })

      refute has_element?(view, "#plans-#{second.id}")
      assert Plans.get_active_plan(scope)
      assert render(view) =~ "plan-list"
    end

    test "a foreign plan id cannot be activated", %{conn: conn, scope: scope, first: first} do
      foreign = plan_fixture(scope_fixture(), name: "Theirs")
      {:ok, view, _} = live(conn, ~p"/plan")

      render_click(view, "activate_plan", %{
        "plan_id" => foreign.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert Plans.get_active_plan(scope).id == first.id
      assert Plans.get_plan(scope, foreign.id) == nil
    end

    test "with no active plan the notice and the choose label show", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      GuitarRitual.Repo.update_all(GuitarRitual.Plans.Plan, set: [active: false])
      {:ok, view, _} = live(conn, ~p"/plan/#{first.id}")

      assert has_element?(view, "#plan-no-active-notice[role='status']")
      assert has_element?(view, "#plan-make-active")
      assert has_element?(view, "#practice-today")
      assert Plans.get_active_plan(scope) == nil
    end
  end

  describe "create and rename plans" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      %{first: first}
    end

    defp plan_names(scope), do: Enum.map(Plans.list_plans(scope), & &1.name)

    test "#plan-new opens the form, submitting creates an inactive plan and selects it", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      refute has_element?(view, "#plan-new-form")

      view |> element("#plan-new") |> render_click()
      assert has_element?(view, "#plan-new-form")

      view |> form("#plan-new-form", plan: %{name: " Gigs "}) |> render_submit()
      new = Enum.find(Plans.list_plans(scope), &(&1.name == "Gigs"))
      assert_patch(view, ~p"/plan/#{new.id}")

      refute has_element?(view, "#plan-new-form")
      assert has_element?(view, "#plan-heading", "Gigs")
      assert has_element?(view, "#plan-action-status")
      assert has_element?(view, "#plan-select-#{new.id}[aria-current='page']")
      assert has_element?(view, "#plan-make-active")
      assert Plans.get_active_plan(scope).id == first.id
      assert Plans.snapshot(scope, new.id).blocks == []
    end

    test "blank and too-long names show inline errors and create nothing", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-new") |> render_click()

      view |> form("#plan-new-form", plan: %{name: "   "}) |> render_submit()
      assert has_element?(view, "#plan-new-form .field-error")

      view |> form("#plan-new-form", plan: %{name: String.duplicate("a", 101)}) |> render_change()
      assert has_element?(view, "#plan-new-form .field-error")

      view |> form("#plan-new-form", plan: %{name: String.duplicate("a", 101)}) |> render_submit()
      assert has_element?(view, "#plan-new-form .field-error")
      assert plan_names(scope) == ["Alpha"]

      view |> form("#plan-new-form", plan: %{name: "Fine"}) |> render_change()
      refute has_element?(view, "#plan-new-form .field-error")
    end

    test "the limit shows a flash and creates nothing", %{conn: conn, scope: scope} do
      for n <- 1..99, do: plan_fixture(scope, name: "P#{n}")
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-new") |> render_click()
      view |> form("#plan-new-form", plan: %{name: "Too many"}) |> render_submit()

      assert has_element?(view, "#flash-error")
      assert length(Plans.list_plans(scope)) == 100
      refute "Too many" in plan_names(scope)
    end

    test "Escape and cancel close the form", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-new") |> render_click()
      render_keydown(view, "close_plan_form", %{"key" => "Escape"})
      refute has_element?(view, "#plan-new-form")
      assert has_element?(view, "#plan-new")
    end

    test "the empty state creates the default plan once, even on a double submit", %{
      conn: conn,
      scope: scope
    } do
      Plans.list_plans(scope)
      |> Enum.each(&GuitarRitual.Repo.delete!(Plans.get_plan(scope, &1.id)))

      {:ok, view, _} = live(conn, ~p"/plan")
      request_id = Ecto.UUID.generate()

      render_click(view, "create_plan", %{"request_id" => request_id})
      render_click(view, "create_plan", %{"request_id" => request_id})

      assert [%{active: true}] = Plans.list_plans(scope)
    end

    test "a malformed request id in the empty state shows the failure flash", %{
      conn: conn,
      scope: scope
    } do
      Plans.list_plans(scope)
      |> Enum.each(&GuitarRitual.Repo.delete!(Plans.get_plan(scope, &1.id)))

      {:ok, view, _} = live(conn, ~p"/plan")

      render_click(view, "create_plan", %{"request_id" => "nope"})
      assert has_element?(view, "#flash-error")
      assert Plans.list_plans(scope) == []
    end

    test "rename updates the heading, the list and the header, keeping the active plan", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-rename") |> render_click()
      assert has_element?(view, "#plan-rename-form")

      view |> form("#plan-rename-form", plan: %{name: "Renamed"}) |> render_submit()

      refute has_element?(view, "#plan-rename-form")
      assert has_element?(view, "#plan-heading", "Renamed")
      assert has_element?(view, "#plans-#{first.id}", "Renamed")
      assert has_element?(view, "#plan-active-badge-#{first.id}")
      assert has_element?(view, "#plan-action-status")
      assert plan_names(scope) == ["Renamed"]
    end

    test "rename validates the name inline", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-rename") |> render_click()
      view |> form("#plan-rename-form", plan: %{name: ""}) |> render_submit()

      assert has_element?(view, "#plan-rename-form .field-error")
      assert plan_names(scope) == ["Alpha"]
    end

    test "renaming a plan deleted elsewhere follows the not-found flow", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      second = plan_fixture(scope, name: "Bravo", active: false)
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      view |> element("#plan-rename") |> render_click()
      GuitarRitual.Repo.delete!(Plans.get_plan(scope, second.id))

      view |> form("#plan-rename-form", plan: %{name: "Late"}) |> render_submit()
      assert_patch(view, ~p"/plan")
      assert has_element?(view, "#flash-error")
      assert has_element?(view, "#plan-select-#{first.id}")
    end
  end

  describe "duplicate plans" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      blocks_with_tools_and_notes_fixture(scope, first, 2, 2)
      %{first: first}
    end

    test "#plan-duplicate patches to the copy and opens the rename form", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-duplicate") |> render_click()

      copy = Enum.find(Plans.list_plans(scope), &(&1.id != first.id))
      assert_patch(view, ~p"/plan/#{copy.id}")

      assert has_element?(view, "#plan-rename-form")
      assert has_element?(view, "#plan-rename-form-name[phx-hook]")
      assert has_element?(view, "#plan-heading", copy.name)
      assert has_element?(view, "#plan-action-status")
      assert has_element?(view, "#plan-make-active")
      assert has_element?(view, "#plan-active-badge-#{first.id}")
      refute copy.active
      assert length(Plans.snapshot(scope, copy.id).blocks) == 2
    end

    test "saving the rename form names the copy", %{conn: conn, scope: scope, first: first} do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-duplicate") |> render_click()
      view |> form("#plan-rename-form", plan: %{name: "Gig copy"}) |> render_submit()

      refute has_element?(view, "#plan-rename-form")
      assert has_element?(view, "#plan-heading", "Gig copy")
      assert "Alpha" in Enum.map(Plans.list_plans(scope), & &1.name)
      assert Plans.get_plan(scope, first.id).active
    end

    test "at the limit it flashes the limit message and creates nothing", %{
      conn: conn,
      scope: scope
    } do
      for n <- 2..Plans.max_plans(), do: plan_fixture(scope, name: "P#{n}", active: false)

      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-duplicate") |> render_click()

      assert has_element?(view, "#flash-error")
      refute has_element?(view, "#plan-rename-form")
      assert length(Plans.list_plans(scope)) == 100
    end

    test "duplicating a plan deleted elsewhere follows the not-found flow", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      second = plan_fixture(scope, name: "Bravo", active: false)
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      GuitarRitual.Repo.delete!(Plans.get_plan(scope, second.id))

      view |> element("#plan-duplicate") |> render_click()

      assert_patch(view, ~p"/plan")
      assert has_element?(view, "#flash-error")
      assert has_element?(view, "#plan-select-#{first.id}")
      assert length(Plans.list_plans(scope)) == 1
    end
  end

  describe "delete plans" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: false)
      %{first: first, second: second}
    end

    test "#plan-delete offers the dialog naming the plan with the active note", %{
      conn: conn,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{first.id}")
      view |> element("#plan-delete") |> render_click()

      assert has_element?(view, "#plan-delete-dialog", "Alpha")
      assert has_element?(view, "#plan-delete-active-note")
      assert has_element?(view, "#plan-delete-confirm")
      assert has_element?(view, "#plan-delete-cancel")
    end

    test "the active note is absent for an inactive plan", %{conn: conn, second: second} do
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      view |> element("#plan-delete") |> render_click()

      assert has_element?(view, "#plan-delete-dialog", "Bravo")
      refute has_element?(view, "#plan-delete-active-note")
    end

    test "cancel changes nothing", %{conn: conn, scope: scope, first: first} do
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-delete") |> render_click()
      view |> element("#plan-delete-cancel") |> render_click()

      assert length(Plans.list_plans(scope)) == 2
      assert Plans.get_plan(scope, first.id).active
      assert has_element?(view, "#plan-select-#{first.id}")
    end

    test "deleting the active plan activates none and shows the notice", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{first.id}")
      view |> element("#plan-delete") |> render_click()
      view |> element("#plan-delete-confirm") |> render_click()

      assert_patch(view, ~p"/plan")
      assert Plans.get_active_plan(scope) == nil
      refute has_element?(view, "#plans-#{first.id}")
      assert has_element?(view, "#plans-#{second.id}")
      assert has_element?(view, "#plan-no-active-notice")
      assert has_element?(view, "#plan-action-status")
      assert has_element?(view, "#plan-make-active")
    end

    test "deleting an inactive plan keeps the active one and falls back to it", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      view |> element("#plan-delete") |> render_click()
      view |> element("#plan-delete-confirm") |> render_click()

      assert_patch(view, ~p"/plan")
      assert Plans.get_active_plan(scope).id == first.id
      refute has_element?(view, "#plans-#{second.id}")
      assert has_element?(view, "#plan-select-#{first.id}[aria-current='page']")
      refute has_element?(view, "#plan-no-active-notice")
    end

    test "deleting the last plan shows the empty state", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)
      {:ok, view, _} = live(conn, ~p"/plan")
      view |> element("#plan-delete") |> render_click()
      view |> element("#plan-delete-confirm") |> render_click()

      assert_patch(view, ~p"/plan")
      assert Plans.get_plan(scope, first.id) == nil
      assert has_element?(view, "#plan-empty")
      assert has_element?(view, "#create-plan")
      refute has_element?(view, "#plan-delete")
    end

    test "a plan already deleted elsewhere follows the not-found flow", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      view |> element("#plan-delete") |> render_click()
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)
      view |> element("#plan-delete-confirm") |> render_click()

      assert_patch(view, ~p"/plan")
      assert has_element?(view, "#flash-error")
      assert has_element?(view, "#plan-select-#{first.id}")
      refute has_element?(view, "#plans-#{second.id}")
    end
  end

  defp copied_plan!(scope) do
    source = GuitarRitual.GalleryFixtures.shared_template_plan!()

    {:ok, %{plan: plan}} =
      GuitarRitual.Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

    {plan, source}
  end

  describe "origin of a copied plan" do
    test "shows #plan-origin for a copy and not for an own plan", %{conn: conn, scope: scope} do
      {copy, source} = copied_plan!(scope)
      own = plan_fixture(scope, name: "Minha")

      {:ok, view, _} = live(conn, ~p"/plan/#{copy.id}")
      assert has_element?(view, "#plan-origin")
      assert render(element(view, "#plan-origin")) =~ source.title

      {:ok, view, _} = live(conn, ~p"/plan/#{own.id}")
      refute has_element?(view, "#plan-origin")
    end

    test "keeps the origin after a rename", %{conn: conn, scope: scope} do
      {copy, _} = copied_plan!(scope)
      {:ok, _} = Plans.rename_plan(scope, Ecto.UUID.generate(), copy.id, "Novo nome")

      {:ok, view, _} = live(conn, ~p"/plan/#{copy.id}")
      assert has_element?(view, "#plan-origin")
    end
  end
end
