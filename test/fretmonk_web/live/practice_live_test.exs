defmodule FretmonkWeb.PracticeLiveTest do
  # async: false: the load-seam tests arm the global fault-injection seam.
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  import Fretmonk.PlansFixtures,
    only: [plan_fixture: 1, plan_fixture: 2, block_with_clips_fixture: 4]

  import Fretmonk.PracticeFixtures

  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Plans

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  defp today_params(weekday \\ 3),
    do: %{"date" => Date.to_iso8601(today()), "weekday" => weekday}

  test "signed-out visitors are redirected to sign in" do
    assert {:error, {:redirect, %{to: "/sign-in?return_to=%2Fpractice"}}} =
             live(Phoenix.ConnTest.build_conn(), ~p"/practice")
  end

  describe "a session across the end of a trial (spec 072, FR-012)" do
    defp set_tier!(user, tier) do
      Fretmonk.Repo.update_all(
        from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
        set: [tier: tier]
      )
    end

    defp session_limits(view) do
      assigns = :sys.get_state(view.pid).socket.assigns
      {assigns.kept_takes_limit, assigns.locked_tools}
    end

    test "keeps every Pro tool and is told nothing when the account becomes Free",
         %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~p"/practice")
      assert {:unlimited, locked} = session_limits(view)

      set_tier!(user, :free)

      Phoenix.PubSub.broadcast(
        Fretmonk.PubSub,
        Fretmonk.Billing.topic(user.id),
        {:tier_changed, :free}
      )

      # The push reached the process (and was ignored) before the next call is answered.
      assert {:unlimited, ^locked} = session_limits(view)
      assert Process.alive?(view.pid)
      refute render(view) =~ "upgrade"
    end

    test "a remount after the end shows Free", %{conn: conn, user: user} do
      set_tier!(user, :free)
      {:ok, view, _html} = live(conn, ~p"/practice")
      assert {limit, _locked} = session_limits(view)
      assert limit == Fretmonk.Entitlements.for_tier(:free).limits.kept_takes_per_exercise
      assert limit != :unlimited
    end
  end

  describe "chords in the load reply" do
    test "each block carries its exercise's chords", %{conn: conn, scope: scope} do
      plan = plan_fixture(scope, name: "Chords", active: true)

      {:ok, chorded, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          Fretmonk.ExercisesFixtures.exercise_attrs_with_chords()
        )

      Fretmonk.PlansFixtures.block_fixture(scope, plan, chorded, %{day: 3})

      Fretmonk.PlansFixtures.block_fixture(
        scope,
        plan,
        Fretmonk.ExercisesFixtures.exercise_fixture(scope),
        %{day: 3}
      )

      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(3))

      assert_reply(view, %{status: "ok", blocks: [with, without]})
      assert [%{"name" => "Am"}] = with.chords
      assert without.chords == []
    end
  end

  describe "chord label mode in the load reply" do
    test "each block carries its exercise's mode as a string", %{conn: conn, scope: scope} do
      plan = plan_fixture(scope, name: "Modes", active: true)

      {:ok, intervals, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          Fretmonk.ExercisesFixtures.exercise_attrs_with_chords(
            [Fretmonk.ExercisesFixtures.chord_fixture()],
            %{chord_label_mode: "intervals"}
          )
        )

      Fretmonk.PlansFixtures.block_fixture(scope, plan, intervals, %{day: 3})

      Fretmonk.PlansFixtures.block_fixture(
        scope,
        plan,
        Fretmonk.ExercisesFixtures.exercise_fixture(scope),
        %{day: 3}
      )

      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(3))

      assert_reply(view, %{status: "ok", blocks: [first, second]})
      assert first.chord_label_mode == "intervals"
      assert second.chord_label_mode == "notes"
    end
  end

  describe "without a plan" do
    test "shows the no-plan state with a link to the plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      assert has_element?(view, "#practice-no-plan")
      assert has_element?(view, "#practice-no-plan.card")
      assert has_element?(view, "a#practice-no-plan-link.primary-button[href='/plan']")
      refute has_element?(view, "#practice-engine")
    end

    test "load replies no_plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params())
      assert_reply(view, %{status: "no_plan"})
    end
  end

  describe "with plans but none active" do
    setup %{scope: scope} do
      %{plan: plan_fixture(scope, name: "Idle", active: false)}
    end

    test "offers to choose a plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      assert has_element?(view, "#practice-no-active-plan")
      assert has_element?(view, "#practice-choose-plan[href='/plans']")
      refute has_element?(view, "#practice-no-plan")
      refute has_element?(view, "#practice-engine")
    end
  end

  describe "with an active plan among several" do
    test "builds the engine and shows neither empty state", %{conn: conn, scope: scope} do
      plan_fixture(scope, name: "Idle", active: false)
      plan_fixture(scope, name: "Current", active: true)
      {:ok, view, _} = live(conn, ~p"/practice")

      assert has_element?(view, "#practice-engine")
      refute has_element?(view, "#practice-no-plan")
      refute has_element?(view, "#practice-no-active-plan")
    end
  end

  describe "the kept takes limit reaches the device (068)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2]

    alias Fretmonk.Entitlements

    setup %{scope: scope} do
      plan_fixture(scope, name: "Current", active: true)
      :ok
    end

    test "Free: data-max-kept-takes holds the account's limit", %{conn: conn, scope: scope} do
      set_tier(scope, :free)
      limit = Entitlements.limit(Entitlements.for_tier(:free), :kept_takes_per_exercise)
      {:ok, view, _} = live(conn, ~p"/practice")

      assert has_element?(view, "#practice-engine[data-max-kept-takes='#{limit}']")
    end

    test "Pro: the attribute is absent", %{conn: conn, scope: scope} do
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/practice")

      assert has_element?(view, "#practice-engine")
      refute has_element?(view, "#practice-engine[data-max-kept-takes]")
    end

    test "the limit is read once at mount: a tier change mid-session does not move it",
         %{conn: conn, scope: scope} do
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params())

      set_tier(scope, :free)
      render_hook(view, "load", today_params())
      render_hook(view, "streak", %{"date" => Date.to_iso8601(today())})

      refute has_element?(view, "#practice-engine[data-max-kept-takes]")

      # The next mount reads the stored tier.
      limit = Entitlements.limit(Entitlements.for_tier(:free), :kept_takes_per_exercise)
      {:ok, next, _} = live(conn, ~p"/practice")
      assert has_element?(next, "#practice-engine[data-max-kept-takes='#{limit}']")
    end
  end

  describe "with several active plans" do
    test "load replies with the contributing plans and a plan_id per block", ctx do
      %{conn: conn, scope: scope} = ctx
      [a, b] = active_practice_plans_fixture(scope, 2, 3, 2)

      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(3))

      assert_reply(view, %{status: "ok", plan_id: nil, plans: plans, blocks: blocks})
      assert plans == [%{id: a.plan.id, name: a.plan.name}, %{id: b.plan.id, name: b.plan.name}]
      assert Enum.map(blocks, & &1.plan_id) == [a.plan.id, a.plan.id, b.plan.id, b.plan.id]
    end

    test "a plan without blocks that day does not contribute; none is a rest day", ctx do
      %{conn: conn, scope: scope} = ctx
      [_a, b] = active_practice_plans_fixture(scope, 2, 3, 1)
      Fretmonk.PlansFixtures.seed_blocks(scope, b.plan, 5, 1)

      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(5))
      assert_reply(view, %{status: "ok", plan_id: plan_id, plans: [%{id: plan_id}]})
      assert plan_id == b.plan.id

      render_hook(view, "load", today_params(6))
      assert_reply(view, %{status: "ok", rest_day: true, plans: [], blocks: []})

      render_hook(view, "load_day", today_params(6))
      assert_reply(view, %{status: "empty"})
    end
  end

  describe "with a plan" do
    setup %{scope: scope} do
      %{plan: plan, blocks: blocks} = practice_plan_fixture(scope, %{3 => [10, 15, 5]})
      %{plan: plan, plan_blocks: blocks[3]}
    end

    test "load replies retry once when the load seam is armed, then ok", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      FaultInjection.fail_next!({:load, "practice"})
      render_hook(view, "load", today_params())
      assert_reply(view, %{status: "retry"})

      render_hook(view, "load", today_params())
      assert_reply(view, %{status: "ok"})
    end

    test "load honors the delay seam once", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      FaultInjection.delay_next!({:load, "practice"}, 0)
      render_hook(view, "load", today_params())
      assert_reply(view, %{status: "ok"})
    end

    test "renders the engine container with its hook and live regions", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      assert has_element?(view, "#practice-heading")
      refute has_element?(view, "#practice-no-plan")

      assert has_element?(
               view,
               "#practice-engine[phx-hook='PracticeEngine'][phx-update='ignore']"
             )

      assert has_element?(view, "#practice-engine[data-sound][data-view='loading']")
      # test builds only: the timing specs read what the engine records
      assert has_element?(view, "#practice-engine[data-metronome-probe]")
      assert has_element?(view, "#practice-status[role='status']")
      assert has_element?(view, "#practice-alert[role='alert']")
      # the loading placeholder is the client skeleton, not a server-rendered text
      refute has_element?(view, "#practice-loading")
    end

    test "load replies with the day's blocks in plan order", %{
      conn: conn,
      plan: plan,
      plan_blocks: blocks
    } do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(3))

      assert_reply(view, %{
        status: "ok",
        plan_id: plan_id,
        rest_day: false,
        today_weekday: 3,
        practiced_weekday: 3,
        blocks: replied,
        day_counts: counts,
        state: nil
      })

      assert plan_id == plan.id
      assert Enum.map(replied, & &1.id) == Enum.map(blocks, & &1.id)
      assert Enum.map(replied, & &1.duration_minutes) == [10, 15, 5]
      assert counts[3] == 3
    end

    test "load on a day without blocks is a rest day", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(5))
      assert_reply(view, %{status: "ok", rest_day: true, blocks: []})
    end

    test "a date outside the window or malformed replies invalid", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      far = today() |> Date.add(10) |> Date.to_iso8601()
      render_hook(view, "load", %{"date" => far, "weekday" => 3})
      assert_reply(view, %{status: "invalid", message: message})
      assert is_binary(message)

      render_hook(view, "load", %{"date" => "not-a-date", "weekday" => 3})
      assert_reply(view, %{status: "invalid"})

      render_hook(view, "load", %{"date" => Date.to_iso8601(today()), "weekday" => 9})
      assert_reply(view, %{status: "invalid"})
    end
  end

  describe "week streak (062)" do
    setup %{scope: scope} do
      practice_plan_fixture(scope, %{3 => [10, 15, 5]})
      :ok
    end

    test "the load reply carries the streak snapshot", %{conn: conn, scope: scope} do
      monday = Date.beginning_of_week(today(), :monday)
      completed_session_fixture(scope, Date.add(monday, -7), 20)
      completed_session_fixture(scope, today(), 20)

      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params())

      assert_reply(view, %{
        status: "ok",
        streak: %{week: week, practiced: practiced, run_before: 1, longest: 2, ever: true}
      })

      assert week == Date.to_iso8601(monday)
      assert Date.day_of_week(today()) in practiced
    end

    test "a new account gets an empty snapshot", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params())

      assert_reply(view, %{
        status: "ok",
        streak: %{practiced: [], run_before: 0, longest: 0, last_run: 0, ever: false}
      })
    end

    test "an invalid reply has no streak", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", %{"date" => "nope", "weekday" => 3})
      assert_reply(view, reply)
      assert reply.status == "invalid"
      refute Map.has_key?(reply, :streak)
    end

    test "the streak event replies ok with the snapshot", %{conn: conn, scope: scope} do
      completed_session_fixture(scope, today(), 20)
      {:ok, view, _} = live(conn, ~p"/practice")

      render_hook(view, "streak", %{"date" => Date.to_iso8601(today())})

      assert_reply(view, %{status: "ok", streak: %{ever: true, longest: 1, practiced: practiced}})
      assert Date.day_of_week(today()) in practiced
    end

    test "the streak event rejects a bad or out-of-window date", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      for params <- [
            %{"date" => "2026-13-45"},
            %{"date" => "x"},
            %{"date" => Date.to_iso8601(Date.add(today(), 400))},
            %{"date" => 5},
            %{}
          ] do
        render_hook(view, "streak", params)
        assert_reply(view, %{status: "invalid"})
      end
    end
  end

  describe "clips in the block payload" do
    setup %{scope: scope} do
      %{plan: plan, blocks: blocks} = practice_plan_fixture(scope, %{3 => [10]})
      {exercise, _block} = block_with_clips_fixture(scope, plan, 2, %{day: 3})
      %{plan: plan, plain_block: hd(blocks[3]), exercise: exercise}
    end

    test "load carries exercise_id and clips, and [] when there are none", %{
      conn: conn,
      plain_block: plain,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(3))
      assert_reply(view, %{status: "ok", blocks: blocks})

      with_clips = Enum.find(blocks, &(&1.exercise_id == exercise.id))

      assert [%{id: _, video_id: _, start_seconds: _, end_seconds: _, name: _, loop: _}, _] =
               with_clips.clips

      assert Enum.find(blocks, &(&1.id == plain.id)).clips == []
    end

    test "load_day carries exercise_id and clips", %{conn: conn, exercise: exercise} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load_day", today_params(3))
      assert_reply(view, %{status: "ok", blocks: blocks})

      with_clips = Enum.find(blocks, &(&1.exercise_id == exercise.id))
      assert length(with_clips.clips) == 2
    end
  end

  describe "load_day" do
    setup %{scope: scope} do
      %{plan: plan} = practice_plan_fixture(scope, %{3 => [10, 15, 5]})
      %{plan: plan}
    end

    test "replies ok with the chosen day's blocks", %{conn: conn, plan: plan} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load_day", today_params(3))

      assert_reply(view, %{
        status: "ok",
        plan_id: plan_id,
        practiced_weekday: 3,
        blocks: blocks,
        state: nil
      })

      assert plan_id == plan.id
      assert length(blocks) == 3
    end

    test "replies empty with a message for a day without blocks", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load_day", today_params(5))
      assert_reply(view, %{status: "empty", message: message})
      assert is_binary(message)
    end

    test "replies invalid for a bad date or weekday", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")

      render_hook(view, "load_day", %{"date" => "nope", "weekday" => 3})
      assert_reply(view, %{status: "invalid"})

      render_hook(view, "load_day", %{"date" => Date.to_iso8601(today()), "weekday" => 9})
      assert_reply(view, %{status: "invalid"})

      render_hook(view, "load_day", %{"date" => Date.to_iso8601(today())})
      assert_reply(view, %{status: "invalid"})
    end
  end

  describe "load_day without a plan" do
    test "replies no_plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load_day", today_params())
      assert_reply(view, %{status: "no_plan"})
    end
  end

  test "a plan row without blocks still opens as a rest day", %{conn: conn, scope: scope} do
    plan_fixture(scope)
    {:ok, view, _} = live(conn, ~p"/practice")
    render_hook(view, "load", today_params())
    assert_reply(view, %{status: "ok", rest_day: true})
  end

  describe "tempo data in load replies" do
    setup %{scope: scope} do
      %{plan: plan, blocks: blocks} = practice_plan_fixture(scope, %{3 => [10]})
      [block] = blocks[3]

      Fretmonk.PlansFixtures.block_fixture(
        scope,
        plan,
        Fretmonk.ExercisesFixtures.exercise_fixture(scope, %{name: "Tempo drill"}),
        %{day: 3, start_bpm: 70, target_bpm: 130}
      )

      %{plan: plan, plain_block: block}
    end

    test "load carries start_bpm, target_bpm and tempo_entries", %{conn: conn, scope: scope} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load", today_params(3))
      assert_reply(view, %{status: "ok", blocks: blocks, tempo_entries: []})
      assert Enum.any?(blocks, &(&1.start_bpm == 70 and &1.target_bpm == 130))
      assert Enum.all?(blocks, &(is_integer(&1.start_bpm) and is_integer(&1.target_bpm)))

      exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope, %{name: "Entry owner"})
      id = tempo_entry_fixture(scope, exercise)

      render_hook(view, "load", today_params(3))

      assert_reply(view, %{
        status: "ok",
        tempo_entries: [%{id: ^id, bpm: 88, exercise_name: "Entry owner"}]
      })
    end

    test "load_day carries start_bpm, target_bpm and tempo_entries", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/practice")
      render_hook(view, "load_day", today_params(3))
      assert_reply(view, %{status: "ok", blocks: blocks, tempo_entries: []})
      assert Enum.any?(blocks, &(&1.start_bpm == 70 and &1.target_bpm == 130))
    end
  end

  describe "plan order" do
    test "the order link is present with two active plans, absent with one", ctx do
      %{conn: conn, scope: scope} = ctx
      [_a] = active_practice_plans_fixture(scope, 1, 3, 1)
      {:ok, view, _} = live(conn, ~p"/practice")
      refute has_element?(view, "#practice-plan-order-link")

      Fretmonk.PlansFixtures.plan_fixture(scope, name: "Second", active: true)
      {:ok, view, _} = live(conn, ~p"/practice")
      assert has_element?(view, "#practice-plan-order-link[href='/plans']")
    end

    test "groups follow the saved order on a load after a move", ctx do
      %{conn: conn, scope: scope} = ctx
      [a, b] = active_practice_plans_fixture(scope, 2, 3, 1)
      {:ok, mounted, _} = live(conn, ~p"/practice")

      {:ok, _} = Plans.move_plan(scope, Ecto.UUID.generate(), b.plan.id, "up")

      render_hook(mounted, "load", today_params(3))
      assert_reply(mounted, %{status: "ok", plans: [%{id: first}, %{id: second}]})
      assert {first, second} == {b.plan.id, a.plan.id}

      {:ok, fresh, _} = live(conn, ~p"/practice")
      render_hook(fresh, "load", today_params(3))
      assert_reply(fresh, %{status: "ok", plans: [%{id: first}, %{id: second}]})
      assert {first, second} == {b.plan.id, a.plan.id}
    end
  end
end
