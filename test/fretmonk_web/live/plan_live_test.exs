defmodule FretmonkWeb.PlanLiveTest do
  # The fault-injection seam is global, so this file does not run concurrently.
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures
  import Fretmonk.TemplatesFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Plans
  alias Fretmonk.PlansFixtures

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
               "#plan-board-#{List.first(Plans.list_active_plans(scope)).id}[phx-hook='PlanBoard'][phx-update='ignore']"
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

      assert has_element?(view, "dl#plan-summary.plan-stats .plan-stat dt")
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

    test "puts the library before the week and links to Meus planos", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plan")
      html = render(view)

      {library, _} = :binary.match(html, ~s(id="plan-library"))
      {main, _} = :binary.match(html, ~s(id="plan-main"))
      assert library < main
      assert has_element?(view, "a#plan-my-plans[href='/plans']")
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

    test "Note Reader turned on by a hand-made change on Free replies with the Pro refusal", %{
      conn: conn,
      scope: scope,
      block: block
    } do
      Fretmonk.FreeTierHelpers.set_tier(scope, :free)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "set_tool", %{
          "block_id" => block.id,
          "tool" => "note_reader",
          "on" => true
        })
      )

      assert_reply(view, %{status: "invalid", errors: %{tool: message}})
      assert message =~ "Pro"
      refute message =~ "pro.error"
      assert [%{tools: []}] = PlansFixtures.active_snapshot(scope).blocks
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

    test "set_tool accepts the tuner", %{conn: conn, scope: scope, block: block} do
      {:ok, view, _} = live(conn, ~p"/plan")

      render_hook(
        view,
        "change",
        PlansFixtures.change(scope, "set_tool", %{
          "block_id" => block.id,
          "tool" => "tuner",
          "on" => true
        })
      )

      assert_reply(view, %{status: "ok"})
      assert [%{tools: [:tuner]}] = PlansFixtures.active_snapshot(scope).blocks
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
          "tool" => "fretboard_scales",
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

    test "keeps a template listed when the user has a copy with the same name (#64)", %{
      conn: conn,
      scope: scope
    } do
      template = template_fixture()

      {:ok, copy, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          valid_exercise_attrs(%{name: template.name}),
          template_id: template.id
        )

      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#library-exercise-#{template.id}")
      assert has_element?(view, "#library-exercise-#{copy.id}")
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
    test "the picker lists templates (tagged Modelo) and an invitation while own is 0",
         %{conn: conn, scope: scope} do
      template = template_fixture()
      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      item = "#library-exercise-#{template.id}"
      assert has_element?(view, item <> "[data-origin='template']")
      assert has_element?(view, "#library-origin-#{template.id}[data-origin='template']")
      refute has_element?(view, "#{item} [data-role=origin-note]")
      assert has_element?(view, "#library-invitation")

      assert has_element?(
               view,
               "#library-invitation-new-exercise[href='/exercises/new?from=plan']"
             )

      refute has_element?(view, "#library-empty")
    end

    test "a team template and the user's copy of it are told apart in the picker",
         %{conn: conn, scope: scope} do
      template = template_fixture()
      copy = exercise_fixture(scope, %{name: template.name})

      Fretmonk.Repo.update_all(from(e in Fretmonk.Exercises.Exercise, where: e.id == ^copy.id),
        set: [
          source_key: Ecto.UUID.generate(),
          source_title: "Plano",
          source_author: "team",
          template_id: template.id
        ]
      )

      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#library-origin-#{template.id}[data-origin='template']")
      assert has_element?(view, "#library-origin-#{copy.id}[data-origin='own']")
      refute has_element?(view, "#library-exercise-#{template.id} [data-role=origin-note]")

      assert has_element?(
               view,
               "#library-exercise-#{copy.id} [data-role=origin-note][data-provenance=team_copy]"
             )
    end

    test "a copy from a community plan is tagged own and names the gallery and author",
         %{conn: conn, scope: scope} do
      copy = exercise_fixture(scope)
      created = exercise_fixture(scope, %{name: "Criado por mim"})

      Fretmonk.Repo.update_all(from(e in Fretmonk.Exercises.Exercise, where: e.id == ^copy.id),
        set: [
          source_key: Ecto.UUID.generate(),
          source_title: "Plano",
          source_author: "<b>Ana</b>"
        ]
      )

      plan_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#library-origin-#{copy.id}[data-origin='own']")

      assert has_element?(
               view,
               "#library-exercise-#{copy.id} [data-role=origin-note][data-provenance=community_copy]",
               "<b>Ana</b>"
             )

      refute has_element?(view, "#library-exercise-#{copy.id} b")
      refute has_element?(view, "#library-exercise-#{created.id} [data-role=origin-note]")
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

  describe "plan management moved to /plans" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: false)
      %{first: first, second: second}
    end

    test "no sidebar, header bar or delete dialog, and a link to Meus planos", %{
      conn: conn,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plan")

      refute has_element?(view, "#plan-list")
      refute has_element?(view, "#plan-items")
      refute has_element?(view, "#plan-new")
      refute has_element?(view, ".plan-header-bar")
      refute has_element?(view, "#plan-delete-dialog")
      refute has_element?(view, "#plan-no-active-notice")
      refute has_element?(view, "#plan-select-#{first.id}")
      assert has_element?(view, "a#plan-my-plans[href='/plans']")
    end

    test "the selected plan shows its own heading and the practice link labelled per the active one",
         %{conn: conn, second: second} do
      {:ok, view, _} = live(conn, ~p"/plan")
      assert has_element?(view, "#plan-heading", "Alpha")
      assert has_element?(view, "#practice-today[href='/practice']")

      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      assert has_element?(view, "#plan-heading", "Bravo")
      assert has_element?(view, "#practice-today", "Alpha")
    end

    test "the header shows the plan's state and activates and deactivates it", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")

      assert has_element?(view, "#plan-active-state[data-active=false]")
      assert has_element?(view, "#plan-activate")
      refute has_element?(view, "#plan-deactivate")

      view |> element("#plan-activate") |> render_click()

      assert has_element?(view, "#plan-active-state[data-active=true]")
      assert has_element?(view, "#plan-deactivate")
      refute has_element?(view, "#plan-activate")
      assert has_element?(view, "#plan-action-status")
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [first.id, second.id]

      view |> element("#plan-deactivate") |> render_click()

      assert has_element?(view, "#plan-active-state[data-active=false]")
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [first.id]
    end

    test "the header refuses a fourth active plan with the limit notice", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      plan_fixture(scope, name: "Charlie", active: true)
      plan_fixture(scope, name: "Delta", active: true)
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")

      view |> element("#plan-activate") |> render_click()

      max_active = Fretmonk.Entitlements.limit(scope, :active_plans)
      assert has_element?(view, "#flash-error", Integer.to_string(max_active))
      assert has_element?(view, "#plan-active-state[data-active=false]")
      assert length(Plans.list_active_plans(scope)) == max_active
    end

    test "/plan opens the first active plan in plan order", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)
      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#plan-heading", "Alpha")
    end

    test "a plan deleted elsewhere is the not-found flow on refresh", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")
      Fretmonk.Repo.delete!(second)

      render_click(view, "refresh_plans", %{})

      assert_patch(view, ~p"/plan")
      assert has_element?(view, "#flash-error")
      assert List.first(Plans.list_active_plans(scope))
    end

    test "with no active plan the practice link asks to choose one", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      Fretmonk.Repo.update_all(Fretmonk.Plans.Plan, set: [active: false])
      {:ok, view, _} = live(conn, ~p"/plan/#{first.id}")

      assert has_element?(view, "#practice-today")
      assert List.first(Plans.list_active_plans(scope)) == nil
    end
  end

  describe "creating from the empty state" do
    setup %{scope: scope} do
      plan_fixture(scope, name: "Alpha", active: true)
      :ok
    end

    test "creates the default plan once, even on a double submit", %{conn: conn, scope: scope} do
      Plans.list_plans(scope)
      |> Enum.each(&Fretmonk.Repo.delete!(Plans.get_plan(scope, &1.id)))

      {:ok, view, _} = live(conn, ~p"/plan")
      request_id = Ecto.UUID.generate()

      render_click(view, "create_plan", %{"request_id" => request_id})
      render_click(view, "create_plan", %{"request_id" => request_id})

      assert [%{active: true}] = Plans.list_plans(scope)
    end

    test "a malformed request id shows the failure flash", %{conn: conn, scope: scope} do
      Plans.list_plans(scope)
      |> Enum.each(&Fretmonk.Repo.delete!(Plans.get_plan(scope, &1.id)))

      {:ok, view, _} = live(conn, ~p"/plan")

      render_click(view, "create_plan", %{"request_id" => "nope"})
      assert has_element?(view, "#flash-error")
      assert Plans.list_plans(scope) == []
    end
  end

  defp copied_plan!(scope) do
    source = Fretmonk.GalleryFixtures.shared_template_plan!()

    {:ok, %{plan: plan}} =
      Fretmonk.Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

    {plan, source}
  end

  describe "origin of a copied plan" do
    test "shows #plan-origin for a copy and not for an own plan", %{conn: conn, scope: scope} do
      {copy, source} = copied_plan!(scope)
      own = plan_fixture(scope, name: "Minha")

      {:ok, view, _} = live(conn, ~p"/plan/#{copy.id}")
      assert has_element?(view, "#plan-origin")
      origin = render(element(view, "#plan-origin"))
      assert origin =~ "Copiado do time Fretmonk"
      refute origin =~ source.title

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

  describe "publishing" do
    test "offers the publish page once the plan has blocks", %{conn: conn, scope: scope} do
      plan = plan_fixture(scope, name: "Fresh")

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      assert has_element?(view, "#plan-publish[disabled][aria-describedby='plan-publish-hint']")
      assert has_element?(view, "#plan-publish-hint")
      refute has_element?(view, "#plan-publish[href]")
      refute has_element?(view, "#plan-published")

      Fretmonk.PlansFixtures.block_fixture(scope, plan, exercise_fixture(scope), %{day: 2})

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      assert has_element?(view, "#plan-publish[href='/plan/#{plan.id}/publish']")
      refute has_element?(view, "#plan-publish-hint")
      refute has_element?(view, "#plan-published")
    end

    test "marks a published plan and links to its publication", %{conn: conn, scope: scope} do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      publication = Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      assert has_element?(view, "#plan-published")

      assert has_element?(
               view,
               "#plan-published-link[href='/gallery/publications/#{publication.id}']"
             )

      refute has_element?(view, "#plan-publish")
      refute has_element?(view, "#plan-action-status")
    end

    test "offers update and withdraw, and flags unpublished changes", %{
      conn: conn,
      scope: scope
    } do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      assert has_element?(
               view,
               "#plan-update-publication[href='/plan/#{plan.id}/publish/update']"
             )

      assert has_element?(view, "#plan-withdraw")
      refute has_element?(view, "#plan-unpublished-changes")

      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      assert has_element?(view, "#plan-unpublished-changes")
    end

    test "a withdrawn publication offers publishing again", %{conn: conn, scope: scope} do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      publication = Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)

      Fretmonk.Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [status: :withdrawn_by_author, withdrawn_at: DateTime.utc_now()]
      )

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      assert has_element?(view, "#plan-publish[href='/plan/#{plan.id}/publish']")
      refute has_element?(view, "#plan-published")
      refute has_element?(view, "#plan-update-publication")
      refute has_element?(view, "#plan-withdraw")
    end

    test "a publication withdrawn by the team shows no publication elements", %{
      conn: conn,
      scope: scope
    } do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      publication = Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)

      Fretmonk.Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [
          status: :withdrawn_by_team,
          team_prior_status: :published,
          withdrawn_at: DateTime.utc_now()
        ]
      )

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      for id <- ~w(plan-published plan-unpublished-changes plan-published-link
                   plan-update-publication plan-withdraw plan-publish) do
        refute has_element?(view, "##{id}")
      end
    end

    test "shows the status the publish page leaves behind", %{conn: conn, scope: scope} do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      conn = Phoenix.ConnTest.init_test_session(conn, %{})

      conn =
        conn
        |> Phoenix.ConnTest.fetch_flash()
        |> Phoenix.Controller.put_flash(:publish_status, "Your plan is live in the gallery.")

      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      assert has_element?(view, "#plan-action-status", "live in the gallery")
    end
  end

  describe "withdrawing the publication" do
    setup %{scope: scope} do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      publication = Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)
      %{plan: plan, publication: publication}
    end

    test "the button opens the panel with the heading and the statement", %{
      conn: conn,
      plan: plan
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      refute has_element?(view, "#plan-withdraw-panel")

      view |> element("#plan-withdraw") |> render_click()

      assert has_element?(
               view,
               "#plan-withdraw-panel[role=region][aria-labelledby=plan-withdraw-heading]"
             )

      assert has_element?(view, "#plan-withdraw-heading")
      assert has_element?(view, "#plan-withdraw-body")
      assert has_element?(view, "#plan-withdraw-cancel")
      assert has_element?(view, "#plan-withdraw-confirm")
    end

    test "cancel closes the panel and writes nothing", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      view |> element("#plan-withdraw") |> render_click()
      view |> element("#plan-withdraw-cancel") |> render_click()

      refute has_element?(view, "#plan-withdraw-panel")
      assert has_element?(view, "#plan-withdraw")

      assert Fretmonk.Repo.get!(Fretmonk.Publications.Publication, publication.id).status ==
               :published
    end

    test "confirm withdraws, shows the status and offers publishing again", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      view |> element("#plan-withdraw") |> render_click()
      view |> element("#plan-withdraw-confirm") |> render_click()

      refute has_element?(view, "#plan-withdraw-panel")
      assert has_element?(view, "#plan-action-status[role=status]")
      refute has_element?(view, "#plan-published")
      refute has_element?(view, "#plan-withdraw")
      assert has_element?(view, "#plan-publish[href='/plan/#{plan.id}/publish']")

      row = Fretmonk.Repo.get!(Fretmonk.Publications.Publication, publication.id)
      assert row.status == :withdrawn_by_author
    end

    test "a publication already withdrawn elsewhere says so", %{
      conn: conn,
      scope: scope,
      plan: plan
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      view |> element("#plan-withdraw") |> render_click()
      {:ok, _} = Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
      view |> element("#plan-withdraw-confirm") |> render_click()

      assert has_element?(view, "#plan-action-status")
      assert has_element?(view, "#plan-publish")
      refute has_element?(view, "#plan-withdraw-panel")
    end

    test "confirm without opening the panel is ignored", %{conn: conn, plan: plan} do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      render_hook(view, "withdraw_confirm", %{})
      assert has_element?(view, "#plan-published")
    end
  end

  describe "\"Practice today\" header by number of active plans (SC-008)" do
    for {user_locale, gettext_locale} <- [{"en-US", "en"}, {"pt-BR", "pt_BR"}] do
      test "reads right with 0, 1 and 2 active plans (#{user_locale})", %{
        conn: conn,
        scope: scope
      } do
        {:ok, _} = Fretmonk.Accounts.update_locale(scope, unquote(user_locale))

        text = fn msgid, bindings ->
          Gettext.with_locale(FretmonkWeb.Gettext, unquote(gettext_locale), fn ->
            Gettext.gettext(FretmonkWeb.Gettext, msgid, bindings)
          end)
        end

        count_text = fn n ->
          Gettext.with_locale(FretmonkWeb.Gettext, unquote(gettext_locale), fn ->
            Gettext.ngettext(
              FretmonkWeb.Gettext,
              "plan.practice_today_count",
              "plan.practice_today_count.other",
              n,
              count: n
            )
          end)
        end

        alpha = plan_fixture(scope, name: "Alpha", active: false)
        bravo = plan_fixture(scope, name: "Bravo", active: false)

        {:ok, view, _} = live(conn, ~p"/plan/#{alpha.id}")
        assert has_element?(view, "#practice-today[href='/practice']")

        assert element(view, "#practice-today") |> render() =~
                 text.("plan.practice_today_choose", [])

        {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), alpha.id)

        {:ok, view, _} = live(conn, ~p"/plan/#{alpha.id}")
        assert element(view, "#practice-today") |> render() =~ text.("plan.practice_today", [])

        {:ok, view, _} = live(conn, ~p"/plan/#{bravo.id}")

        assert element(view, "#practice-today") |> render() =~
                 text.("plan.practice_today_active", name: "Alpha")

        {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), bravo.id)

        for plan <- [alpha, bravo] do
          {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
          assert has_element?(view, "#practice-today[href='/practice']")
          assert element(view, "#practice-today") |> render() =~ count_text.(2)
        end
      end
    end

    test "three active plans read as a count", %{conn: conn, scope: scope} do
      plans = for name <- ~w(A B C), do: plan_fixture(scope, name: name, active: true)
      {:ok, view, _} = live(conn, ~p"/plan/#{hd(plans).id}")
      assert has_element?(view, "#practice-today", "3")
    end
  end

  describe "plan switcher (US1)" do
    test "lists two and three active plans in order and marks the shown one", %{
      conn: conn,
      scope: scope
    } do
      [a, b] = active_plans_fixture(scope, 2)
      {:ok, view, _} = live(conn, ~p"/plan/#{a.id}")

      assert has_element?(view, "nav#plan-switcher ul#plan-switcher-list")
      assert has_element?(view, "#plan-switcher-#{a.id}[aria-current='page']")
      assert has_element?(view, "#plan-switcher-#{a.id} #plan-switcher-current")
      assert has_element?(view, "#plan-switcher-#{b.id}")
      refute has_element?(view, "#plan-switcher-#{b.id}[aria-current]")
      refute has_element?(view, "#plan-switcher-#{b.id} #plan-switcher-current")

      c = plan_fixture(scope, name: "Plan C", active: true)
      {:ok, view, _} = live(conn, ~p"/plan/#{b.id}")

      assert has_element?(view, "#plan-switcher-#{b.id}[aria-current='page']")
      assert has_element?(view, "#plan-switcher-#{c.id}")

      ids =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#plan-switcher-list a")
        |> LazyHTML.attribute("id")

      assert ids == Enum.map([a, b, c], &"plan-switcher-#{&1.id}")
    end

    test "is absent with no active plan and with the shown plan the only active one", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/plan")
      refute has_element?(view, "#plan-switcher")

      plan = plan_fixture(scope, active: true)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      refute has_element?(view, "#plan-switcher")
    end

    test "is present for an inactive shown plan with one active plan, none current", %{
      conn: conn,
      scope: scope
    } do
      active = plan_fixture(scope, name: "Active", active: true)
      inactive = plan_fixture(scope, name: "Inactive", active: false)
      {:ok, view, _} = live(conn, ~p"/plan/#{inactive.id}")

      assert has_element?(view, "#plan-switcher-#{active.id}")
      refute has_element?(view, "#plan-switcher-#{inactive.id}")
      refute has_element?(view, "#plan-switcher [aria-current]")
      refute has_element?(view, "#plan-switcher-current")
    end

    test "entries link to the plan page", %{conn: conn, scope: scope} do
      [a, b] = active_plans_fixture(scope, 2)
      {:ok, view, _} = live(conn, ~p"/plan/#{a.id}")

      assert has_element?(view, "#plan-switcher-#{b.id}[href='/plan/#{b.id}']")

      assert {:ok, view, _} =
               view
               |> element("#plan-switcher-#{b.id}")
               |> render_click()
               |> follow_redirect(conn)

      assert has_element?(view, "#plan-switcher-#{b.id}[aria-current='page']")
    end

    test "never lists a foreign or deleted plan", %{conn: conn, scope: scope} do
      [a, b] = active_plans_fixture(scope, 2)
      other = Fretmonk.AccountsFixtures.user_fixture()
      foreign = plan_fixture(scope_fixture(other), name: "Foreign", active: true)
      {:ok, view, _} = live(conn, ~p"/plan/#{a.id}")
      refute has_element?(view, "#plan-switcher-#{foreign.id}")

      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), b.id)
      {:ok, view, _} = live(conn, ~p"/plan/#{a.id}")
      refute has_element?(view, "#plan-switcher-#{b.id}")
      refute has_element?(view, "#plan-switcher")
    end

    test "/plan with no id shows the first plan of the saved order and the switcher follows it",
         %{conn: conn, scope: scope} do
      [a, b, c] = active_plans_fixture(scope, 3)
      {:ok, _} = Plans.move_plan(scope, Ecto.UUID.generate(), c.id, "up")
      {:ok, _} = Plans.move_plan(scope, Ecto.UUID.generate(), c.id, "up")

      {:ok, view, _} = live(conn, ~p"/plan")

      assert has_element?(view, "#plan-switcher-#{c.id}[aria-current='page']")

      ids =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#plan-switcher-list a")
        |> LazyHTML.attribute("id")

      assert ids == Enum.map([c, a, b], &"plan-switcher-#{&1.id}")
    end
  end

  describe "a request cannot claim another tier or limit (057, FR-012)" do
    defp stored_tier(user),
      do:
        Fretmonk.Repo.one!(
          from u in Fretmonk.Accounts.User, where: u.id == ^user.id, select: u.tier
        )

    defp set_stored_tier!(user, tier),
      do:
        Fretmonk.Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
          set: [tier: tier]
        )

    @forged %{
      "tier" => "free",
      "limit" => "0",
      "max_active_plans" => "0",
      "max_plans" => "0",
      "entitlements" => %{"tier" => "free", "active_plans" => "0"}
    }
    @forged_up %{
      "tier" => "pro",
      "limit" => "999",
      "max_active_plans" => "999",
      "max_plans" => "999",
      "entitlements" => %{"tier" => "pro", "active_plans" => "999"}
    }

    test "activating from the plan page: claims change nothing", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      for n <- 1..3, do: plan_fixture(scope, name: "Active #{n}", active: true)
      fourth = plan_fixture(scope, name: "Fourth", active: false)
      {:ok, view, _} = live(conn, ~p"/plan/#{fourth.id}")

      render_click(view, "activate_plan", Map.put(@forged_up, "plan_id", fourth.id))

      max = Fretmonk.Entitlements.limit(scope, :active_plans)
      assert has_element?(view, "#flash-error", Integer.to_string(max))
      assert length(Plans.list_active_plans(scope)) == max
      assert stored_tier(user) == :pro
    end

    test "activating from the plan page: a Pro account is not locked by a Free claim", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      plan_fixture(scope, name: "First", active: true)
      second = plan_fixture(scope, name: "Second", active: false)
      {:ok, view, _} = live(conn, ~p"/plan/#{second.id}")

      render_click(view, "activate_plan", @forged)

      assert length(Plans.list_active_plans(scope)) == 2
      assert stored_tier(user) == :pro
    end

    test "creating a plan: a stored Free account at its limit stays refused", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      for n <- 1..3, do: plan_fixture(scope, name: "Plan #{n}", active: n == 1)
      set_stored_tier!(user, :free)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_click(view, "create_plan", Map.put(@forged_up, "request_id", Ecto.UUID.generate()))

      assert has_element?(view, "#flash-error")
      assert length(Plans.list_plans(scope)) == 3
      assert stored_tier(user) == :free
    end

    test "creating a plan: a Pro account is not limited by a Free claim", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      for n <- 1..3, do: plan_fixture(scope, name: "Plan #{n}", active: n == 1)
      {:ok, view, _} = live(conn, ~p"/plan")

      render_click(view, "create_plan", Map.put(@forged, "request_id", Ecto.UUID.generate()))

      assert length(Plans.list_plans(scope)) == 4
      assert stored_tier(user) == :pro
    end
  end

  describe "publication reach and Make public" do
    alias Fretmonk.Publications.Publication

    defp signed_in_only(publication) do
      Fretmonk.Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    defp set_status(publication, status) do
      Fretmonk.Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: status,
          withdrawn_at: DateTime.utc_now(),
          team_prior_status: if(status == :withdrawn_by_team, do: :published)
        ]
      )
    end

    setup %{scope: scope} do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      publication = Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)
      %{plan: plan, publication: publication}
    end

    test "a public publication states its reach and offers no Make public", %{
      conn: conn,
      plan: plan
    } do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      assert has_element?(view, "#publication-reach[data-reach=public]")
      refute has_element?(view, "#publication-make-public")
    end

    test "a signed-in-only publication states its reach and offers Make public", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      signed_in_only(publication)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      assert has_element?(view, "#publication-reach[data-reach=signed_in]")
      assert has_element?(view, "#publication-make-public")
      refute has_element?(view, "#publication-make-public-confirmation")
    end

    test "withdrawn and team-withdrawn publications offer neither reach nor Make public", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      signed_in_only(publication)

      for status <- [:withdrawn_by_author, :withdrawn_by_team] do
        set_status(publication, status)
        {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
        refute has_element?(view, "#publication-reach")
        refute has_element?(view, "#publication-make-public")
      end
    end

    test "Make public opens the confirmation and cancel changes nothing", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      signed_in_only(publication)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      view |> element("#publication-make-public") |> render_click()

      assert has_element?(
               view,
               "#publication-make-public-confirmation[role=region][aria-labelledby=publication-make-public-heading]"
             )

      assert has_element?(view, "#publication-make-public-body")
      assert has_element?(view, "#publication-make-public-cancel")
      assert has_element?(view, "#publication-make-public-confirm")

      view |> element("#publication-make-public-cancel") |> render_click()

      refute has_element?(view, "#publication-make-public-confirmation")
      assert has_element?(view, "#publication-make-public")

      assert %{reach: :signed_in, made_public_at: nil} =
               Fretmonk.Repo.get!(Publication, publication.id)
    end

    test "confirm widens the publication, shows the notice and drops the action", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      signed_in_only(publication)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      view |> element("#publication-make-public") |> render_click()
      view |> element("#publication-make-public-confirm") |> render_click()

      assert %{reach: :public, made_public_at: %DateTime{}} =
               Fretmonk.Repo.get!(Publication, publication.id)

      refute has_element?(view, "#publication-make-public-confirmation")
      refute has_element?(view, "#publication-make-public")
      assert has_element?(view, "#publication-reach[data-reach=public]")
      assert has_element?(view, "#plan-action-status")
      assert has_element?(view, "#publish-success-public")
    end

    test "a forged make_public event for a public publication is ignored", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      before = Fretmonk.Repo.get!(Publication, publication.id)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      render_click(view, "make_public", %{})
      render_click(view, "make_public_confirm", %{})

      refute has_element?(view, "#publication-make-public-confirmation")
      assert Fretmonk.Repo.get!(Publication, publication.id) == before
    end
  end

  describe "a read-only plan after a move to Free (068 US3)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_plans: 3]

    setup %{scope: scope} do
      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :plans)
      plans = seed_plans(scope, max + 1, active: 1)
      set_tier(scope, :free)
      %{read_only: hd(plans), editable: List.last(plans)}
    end

    test "shows the notice and the Tag, keeps Practice, Activate and Publish; no library",
         %{conn: conn, read_only: plan} do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      assert has_element?(view, "#plan-read-only-notice")
      assert has_element?(view, "#plan-read-only-tag")
      assert has_element?(view, "#plan-board-#{plan.id}[data-read-only='true']")
      assert has_element?(view, "#practice-today")
      assert has_element?(view, "#plan-publish")
      refute has_element?(view, "#plan-library")
    end

    test "an editable plan shows neither", %{conn: conn, editable: plan} do
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      refute has_element?(view, "#plan-read-only-notice")
      refute has_element?(view, "#plan-read-only-tag")
      assert has_element?(view, "#plan-board-#{plan.id}[data-read-only='false']")
    end

    test "Pro shows neither on any plan", %{conn: conn, scope: scope, read_only: plan} do
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

      refute has_element?(view, "#plan-read-only-notice")
      refute has_element?(view, "#plan-read-only-tag")
    end
  end
end
