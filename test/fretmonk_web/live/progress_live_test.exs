defmodule FretmonkWeb.ProgressLiveTest do
  use FretmonkWeb.ConnCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.FreeTierHelpers, only: [set_tier: 2]
  import Fretmonk.PracticeFixtures

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  defp connect_params(conn, zone \\ "UTC") do
    put_connect_params(conn, %{"time_zone" => zone, "today" => Date.to_iso8601(Date.utc_today())})
  end

  test "signed-out visitors are redirected to sign in" do
    assert {:error, {:redirect, %{to: "/sign-in?return_to=%2Fprogress"}}} =
             live(Phoenix.ConnTest.build_conn(), ~p"/progress")
  end

  describe "dead render" do
    test "shows the loading placeholder and no numbers", %{conn: conn} do
      html = conn |> get(~p"/progress") |> html_response(200)
      document = LazyHTML.from_document(html)

      assert LazyHTML.query(document, "#progress-loading[aria-busy='true']") |> Enum.count() == 1
      assert LazyHTML.query(document, "#progress-practice-today") |> Enum.count() == 1
      assert LazyHTML.query(document, "#progress-stats") |> Enum.count() == 0
    end
  end

  describe "connected render" do
    test "shows the three totals and the seven-day chart", %{conn: conn, scope: scope} do
      monday = Date.beginning_of_week(Date.utc_today(), :monday)
      completed_session_fixture(scope, monday, 45)
      completed_session_fixture(scope, Date.add(monday, 1), 30)
      tempo_entry_row_fixture(scope, exercise_name: "Scales", logged_at: DateTime.utc_now())

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      refute has_element?(view, "#progress-loading")
      assert has_element?(view, "#progress-stats")
      assert has_element?(view, "#progress-stat-minutes-value", "75")
      assert has_element?(view, "#progress-stat-sessions-value", "2")
      assert has_element?(view, "#progress-stat-tempos-value", "1")
      assert has_element?(view, "#progress-chart[role='list']")

      for weekday <- 1..7 do
        assert has_element?(
                 view,
                 "#progress-day-#{weekday}[role='listitem'][tabindex='0'][aria-label]"
               )
      end

      assert has_element?(view, "#progress-day-1[aria-label*='45 min']")
      assert has_element?(view, "#progress-day-2[aria-label*='30 min']")
      assert has_element?(view, "#progress-chart-alt")
      assert has_element?(view, "#progress-today-caption")
      assert has_element?(view, "#progress-practice-today")
    end

    test "marks exactly today", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      today = Date.day_of_week(Date.utc_today())
      assert has_element?(view, "#progress-day-#{today}[data-today]")

      assert view
             |> element("#progress-chart")
             |> render()
             |> String.split("data-today")
             |> length() == 2

      assert has_element?(view, "#progress-chart .progress-chart-baseline .progress-day-bar")
    end

    test "the today caption names the weekday in lower case", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      weekday =
        Enum.at(
          ~w(segunda terça quarta quinta sexta sábado domingo),
          Date.day_of_week(Date.utc_today()) - 1
        )

      assert has_element?(view, "#progress-today-caption", "Hoje é #{weekday}.")
    end

    test "other users' data is not shown", %{conn: conn} do
      other = Fretmonk.AccountsFixtures.user_fixture() |> scope_fixture()
      completed_session_fixture(other, Date.utc_today(), 60)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      refute has_element?(view, "#progress-stat-minutes-value", "60")
      assert has_element?(view, "#progress-sample-tag")
    end
  end

  describe "sample week" do
    test "a new account sees the tagged sample week and the practice action", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-sample-tag")
      assert has_element?(view, "#progress-stat-minutes-value", "135")
      assert has_element?(view, "#progress-stat-sessions-value", "3")
      assert has_element?(view, "#progress-stat-tempos-value", "7")
      assert has_element?(view, "#progress-day-1[aria-label*='45 min']")

      for n <- 1..3 do
        assert has_element?(view, "#progress-row-sample-#{n}")
        assert has_element?(view, "#progress-row-sample-#{n}-bar[role='progressbar']")
      end

      refute has_element?(view, "#progress-no-tempos")
      assert has_element?(view, "#progress-practice-today[href='/practice']")
    end

    test "the sample copy uses the andamento terms and the catalog name", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-exercises h2", "Andamento por exercício")
      assert has_element?(view, "#progress-row-sample-2", "Arpejos com sweep")

      for term <- ["Tempo por exercício", "tempo limpo", " meta"] do
        refute view |> element("#progress-exercises") |> render() =~ term
      end
    end

    test "the headline splits the latest tempo from the target", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-row-sample-1 .progress-row-latest")
      assert has_element?(view, "#progress-row-sample-1 .progress-row-target", "de ")
    end

    test "a single session ends the sample for good", %{conn: conn, scope: scope} do
      completed_session_fixture(scope, Date.add(Date.utc_today(), -20), 10)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      refute has_element?(view, "#progress-sample-tag")
      refute has_element?(view, "#progress-row-sample-1")
      assert has_element?(view, "#progress-stat-minutes-value", "0")
      assert has_element?(view, "#progress-no-tempos")
      assert has_element?(view, "#progress-practice-today")
    end

    test "a single entry ends the sample", %{conn: conn, scope: scope} do
      tempo_entry_row_fixture(scope, exercise_name: "Scales", logged_at: DateTime.utc_now())

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      refute has_element?(view, "#progress-sample-tag")
      refute has_element?(view, "#progress-row-sample-1")
      assert has_element?(view, "#progress-row-deleted-0")
      assert has_element?(view, "#progress-practice-today")
    end
  end

  describe "exercise rows" do
    import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 2]

    defp log(scope, exercise, bpm, minutes_ago, opts \\ []) do
      tempo_entry_row_fixture(
        scope,
        Keyword.merge(
          [
            exercise: exercise,
            bpm: bpm,
            logged_at: DateTime.add(DateTime.utc_now(), -minutes_ago, :minute)
          ],
          opts
        )
      )
    end

    test "an in-progress row has an accessible bar and a to-go note", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Picking", default_target_bpm: 120})
      log(scope, exercise, 80, 20)
      log(scope, exercise, 104, 10)
      row = "#progress-row-ex-#{exercise.id}"

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-rows")
      assert has_element?(view, row)

      assert has_element?(
               view,
               "#{row}-bar[role='progressbar'][aria-valuemin='0'][aria-valuemax='100'][aria-valuenow='60'][aria-label]"
             )

      assert has_element?(view, "#{row}-bar[aria-label*='Picking'][aria-label*='16']")
      assert has_element?(view, "#{row}-note", "16")
      refute has_element?(view, "#progress-no-tempos")
      refute has_element?(view, "#{row}-deleted")
    end

    test "a reached target has a full bar and no to-go text", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope, %{default_target_bpm: 100})
      log(scope, exercise, 80, 20)
      log(scope, exercise, 105, 10)
      row = "#progress-row-ex-#{exercise.id}"

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#{row}-bar[aria-valuenow='100']")
      refute view |> element("#{row}-note") |> render() =~ "to go"
    end

    test "a deleted exercise shows a text mark and no bar", %{conn: conn, scope: scope} do
      log(scope, nil, 60, 20, exercise_name: "Old drill")
      log(scope, nil, 75, 10, exercise_name: "Old drill")

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-row-deleted-0")
      assert has_element?(view, "#progress-row-deleted-0-deleted")
      assert has_element?(view, "#progress-row-deleted-0-note")
      refute has_element?(view, "#progress-row-deleted-0-bar")
    end

    test "without entries the exercise section shows the empty text", %{conn: conn, scope: scope} do
      completed_session_fixture(scope, Date.utc_today(), 30)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-exercises")
      assert has_element?(view, "#progress-no-tempos")
      refute has_element?(view, "#progress-rows > li")
    end

    test "exercise names are escaped", %{conn: conn, scope: scope} do
      log(scope, nil, 60, 10, exercise_name: "<script>alert(1)</script>")

      {:ok, view, html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-row-deleted-0")
      refute html =~ "<script>alert(1)</script>"
      assert html =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    end
  end

  defp monday, do: Date.beginning_of_week(Date.utc_today(), :monday)
  defp week_param(date), do: Date.to_iso8601(date)

  describe "week navigation" do
    defp seed_three_weeks(scope) do
      completed_session_fixture(scope, monday(), 10)
      completed_session_fixture(scope, Date.add(monday(), -7), 20)
      completed_session_fixture(scope, Date.add(monday(), -14), 30)
      completed_session_fixture(scope, Date.add(monday(), -13), 5)

      tempo_entry_row_fixture(scope,
        exercise_name: "Scales",
        logged_at: DateTime.new!(Date.add(monday(), -7), ~T[12:00:00.000000])
      )
    end

    test "previous and next week change the label, the totals and the chart", %{
      conn: conn,
      scope: scope
    } do
      seed_three_weeks(scope)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      current_label = view |> element("#progress-week-label") |> render()
      assert has_element?(view, "#progress-stat-minutes-value", "10")
      assert has_element?(view, "#progress-week-next[aria-disabled='true']")
      refute has_element?(view, "#progress-week-previous[aria-disabled='true']")

      view |> element("#progress-week-previous") |> render_click()
      assert_patch(view, ~p"/progress?week=#{week_param(Date.add(monday(), -7))}")
      assert has_element?(view, "#progress-stat-minutes-value", "20")
      assert has_element?(view, "#progress-stat-sessions-value", "1")
      assert has_element?(view, "#progress-stat-tempos-value", "1")
      assert has_element?(view, "#progress-day-1[aria-label*='20 min']")
      refute view |> element("#progress-week-label") |> render() == current_label
      refute has_element?(view, "#progress-week-next[aria-disabled='true']")

      view |> element("#progress-week-previous") |> render_click()
      assert has_element?(view, "#progress-stat-minutes-value", "35")
      assert has_element?(view, "#progress-stat-sessions-value", "2")

      view |> element("#progress-week-next") |> render_click()
      view |> element("#progress-week-next") |> render_click()
      assert_patch(view, ~p"/progress")
      assert has_element?(view, "#progress-stat-minutes-value", "10")
      assert has_element?(view, "#progress-week-next[aria-disabled='true']")
    end

    test "?week= values select a week and rewrite the address", %{conn: conn, scope: scope} do
      seed_three_weeks(scope)
      last = Date.add(monday(), -7)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress?week=#{week_param(last)}")
      assert has_element?(view, "#progress-stat-minutes-value", "20")

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      render_patch(view, ~p"/progress?week=#{week_param(Date.add(last, 3))}")
      assert_patch(view, ~p"/progress?week=#{week_param(last)}")
      assert has_element?(view, "#progress-stat-minutes-value", "20")

      for param <- [week_param(Date.add(monday(), 14)), week_param(monday()), "garbage"] do
        render_patch(view, ~p"/progress?week=#{param}")
        assert_patch(view, ~p"/progress")
        assert has_element?(view, "#progress-stat-minutes-value", "10")
        render_patch(view, ~p"/progress?week=#{week_param(last)}")
      end
    end

    test "two quick events step one week each from the last requested week", %{
      conn: conn,
      scope: scope
    } do
      seed_three_weeks(scope)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      render_click(view, "previous_week", %{})
      render_click(view, "previous_week", %{})

      assert_patch(view, ~p"/progress?week=#{week_param(Date.add(monday(), -14))}")
      assert has_element?(view, "#progress-stat-minutes-value", "35")
    end

    test "past weeks have no today and use past-week wording", %{conn: conn, scope: scope} do
      seed_three_weeks(scope)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      assert has_element?(view, "#progress-chart [data-today]")

      current_caption = view |> element("#progress-today-caption") |> render()
      current_subtitle = view |> element("#progress-chart-subtitle") |> render()
      current_label = view |> element("#progress-stat-minutes") |> render()
      current_note = view |> element("#progress-stat-sessions") |> render()

      view |> element("#progress-week-previous") |> render_click()

      refute has_element?(view, "#progress-chart [data-today]")
      refute view |> element("#progress-today-caption") |> render() == current_caption
      refute view |> element("#progress-chart-subtitle") |> render() == current_subtitle
      refute view |> element("#progress-stat-minutes") |> render() == current_label
      refute view |> element("#progress-stat-sessions") |> render() == current_note
    end
  end

  describe "empty, boundary and failed weeks" do
    alias Fretmonk.Exercises.FaultInjection

    test "an empty past week and an empty current week show the neutral message", %{
      conn: conn,
      scope: scope
    } do
      completed_session_fixture(scope, Date.add(monday(), -14), 30)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-week-empty")
      assert has_element?(view, "#progress-stat-minutes-value", "0")

      view |> element("#progress-week-previous") |> render_click()
      assert has_element?(view, "#progress-week-empty")
      assert has_element?(view, "#progress-chart")

      view |> element("#progress-week-previous") |> render_click()
      refute has_element?(view, "#progress-week-empty")
    end

    test "a tempo-only week is not empty", %{conn: conn, scope: scope} do
      tempo_entry_row_fixture(scope,
        logged_at: DateTime.new!(Date.add(monday(), -7), ~T[12:00:00.000000])
      )

      {:ok, view, _html} =
        live(connect_params(conn), ~p"/progress?week=#{week_param(Date.add(monday(), -7))}")

      assert has_element?(view, "#progress-stat-tempos-value", "1")
      refute has_element?(view, "#progress-week-empty")
    end

    test "previous week is unavailable at the earliest week and does nothing", %{
      conn: conn,
      scope: scope
    } do
      completed_session_fixture(scope, Date.add(monday(), -7), 20)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      view |> element("#progress-week-previous") |> render_click()
      assert has_element?(view, "#progress-week-previous[aria-disabled='true']")
      assert has_element?(view, "#progress-stat-minutes-value", "20")

      render_click(view, "previous_week", %{})
      assert has_element?(view, "#progress-week-previous[aria-disabled='true']")
      assert has_element?(view, "#progress-stat-minutes-value", "20")
      refute has_element?(view, "#progress-week-next[aria-disabled='true']")
    end

    test "the sign-up week shows zeros before sign-up", %{conn: conn, scope: scope} do
      completed_session_fixture(scope, monday(), 10)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-week-previous[aria-disabled='true']")
      assert has_element?(view, "#progress-stat-minutes-value", "10")
      assert has_element?(view, "#progress-chart")
    end

    test "a user with no data sees the sample week, no bar, and ?week= is ignored", %{conn: conn} do
      {:ok, view, _html} =
        live(connect_params(conn), ~p"/progress?week=#{week_param(Date.add(monday(), -7))}")

      assert has_element?(view, "#progress-sample-tag")
      refute has_element?(view, "#progress-week-nav")
      refute has_element?(view, "#progress-week-empty")
      assert render(view) =~ "progress-sample-tag"
    end

    test "a failed week load keeps the bar, offers a retry to the same week", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      completed_session_fixture(scope, Date.add(monday(), -7), 20)
      last = week_param(Date.add(monday(), -7))
      FaultInjection.fail_next!({:load, "progress"}, user.id)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress?week=#{last}")

      assert has_element?(view, "#progress-load-failed")
      assert has_element?(view, "#progress-load-failed.load-failed")

      assert has_element?(
               view,
               "a#progress-load-retry.secondary-button[href='/progress?week=#{last}']"
             )

      refute has_element?(view, ".progress-stat")
      refute has_element?(view, "#progress-practice-today")
      assert has_element?(view, "#progress-week-nav #progress-week-label")
      assert has_element?(view, "#progress-week-previous")
      refute has_element?(view, "#progress-stats")
      refute has_element?(view, "#progress-week")
      refute has_element?(view, "#progress-week-empty")

      view |> element("#progress-week-next") |> render_click()
      assert has_element?(view, "#progress-stats")
      refute has_element?(view, "#progress-load-failed")
    end

    test "a failure after a successful week hides the previous numbers", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      completed_session_fixture(scope, Date.add(monday(), -7), 20)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      assert has_element?(view, "#progress-stats")

      FaultInjection.fail_next!({:load, "progress"}, user.id)
      view |> element("#progress-week-previous") |> render_click()

      assert has_element?(view, "#progress-load-failed")
      refute has_element?(view, "#progress-stats")
      refute has_element?(view, "#progress-chart")
    end
  end

  describe "exercise section across weeks" do
    import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 2]

    defp rows_html(view), do: view |> element("#progress-rows") |> render()

    test "rows are identical across three selected weeks and keep the same DOM", %{
      conn: conn,
      scope: scope
    } do
      exercise = exercise_fixture(scope, %{name: "Alt picking", default_target_bpm: 140})

      for {bpm, days} <- [{90, 20}, {110, 3}] do
        tempo_entry_row_fixture(scope,
          exercise: exercise,
          bpm: bpm,
          logged_at: DateTime.add(DateTime.utc_now(), -days * 24 * 60, :minute)
        )
      end

      completed_session_fixture(scope, Date.add(monday(), -14), 10)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      current = rows_html(view)
      assert has_element?(view, "#progress-rows li", "Alt picking")

      view |> element("#progress-week-previous") |> render_click()
      assert rows_html(view) == current

      view |> element("#progress-week-previous") |> render_click()
      assert rows_html(view) == current

      view |> element("#progress-week-next") |> render_click()
      assert rows_html(view) == current
    end

    test "week changes do not reload the exercise rows", %{conn: conn, scope: scope} do
      exercise = exercise_fixture(scope, %{name: "Legato", default_target_bpm: 120})
      tempo_entry_row_fixture(scope, exercise: exercise, bpm: 80)
      completed_session_fixture(scope, Date.add(monday(), -7), 10)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      before = rows_html(view)

      # A row logged after mount would appear on a reload of the rows; it must not.
      tempo_entry_row_fixture(scope, exercise: exercise, bpm: 99)
      view |> element("#progress-week-previous") |> render_click()

      assert rows_html(view) == before
    end
  end

  describe "older history" do
    alias Fretmonk.Metrics.FeatureUse
    alias Fretmonk.Metrics.Workers.RecordFeatureUse
    alias Fretmonk.Repo

    defp older_history_jobs, do: all_enqueued(worker: RecordFeatureUse)

    setup %{scope: scope} do
      monday = Date.beginning_of_week(Date.utc_today(), :monday)
      completed_session_fixture(scope, Date.add(monday, -35), 20)
      %{monday: monday}
    end

    test "viewing the 3rd previous week schedules nothing", %{conn: conn, monday: monday} do
      week = Date.to_iso8601(Date.add(monday, -21))
      {:ok, _view, _html} = live(connect_params(conn), ~p"/progress?#{[week: week]}")

      assert older_history_jobs() == []
    end

    test "the 4th previous week schedules one job, once per day, and the job stores the row",
         %{conn: conn, monday: monday, user: user} do
      week = Date.to_iso8601(Date.add(monday, -28))
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress?#{[week: week]}")

      assert [%Oban.Job{args: %{"feature" => "older_history"}} = job] = older_history_jobs()
      assert job.args["account_id"] == user.id

      view |> element("#progress-week-previous") |> render_click()
      view |> element("#progress-week-next") |> render_click()
      assert length(older_history_jobs()) == 1

      assert :ok = perform_job(RecordFeatureUse, job.args)

      assert Repo.all(FeatureUse) |> Enum.map(&{&1.account_id, &1.feature}) == [
               {user.id, :older_history}
             ]
    end
  end

  describe "week streak" do
    alias Fretmonk.Exercises.FaultInjection

    defp this_monday, do: Date.beginning_of_week(Date.utc_today(), :monday)

    defp sessions_in_weeks(scope, weeks_ago) do
      for n <- weeks_ago,
          do: completed_session_fixture(scope, Date.add(this_monday(), -7 * n), 10)
    end

    test "running: a session this week shows current, longest and the days", %{
      conn: conn,
      scope: scope
    } do
      sessions_in_weeks(scope, [0, 1, 2])

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='running']")
      assert has_element?(view, "#progress-streak-heading")
      assert has_element?(view, "#progress-streak-current", "3")
      assert has_element?(view, "#progress-streak-longest", "3")
      refute has_element?(view, "#progress-streak-keep")
      assert has_element?(view, "#progress-streak-days li", "")
      assert has_element?(view, "#progress-streak-day-1[data-practiced='true']")

      today = Date.day_of_week(Date.utc_today())
      assert has_element?(view, "#progress-streak-day-#{today}[data-today='true']")

      for weekday <- 1..7, weekday != today do
        assert has_element?(view, "#progress-streak-day-#{weekday}[data-today='false']")
      end
    end

    test "pending: an empty current week keeps the number and shows the keep note", %{
      conn: conn,
      scope: scope
    } do
      sessions_in_weeks(scope, [1, 2])

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='pending']")
      assert has_element?(view, "#progress-streak-current", "2")
      assert has_element?(view, "#progress-streak-keep")
      assert has_element?(view, "#progress-streak-longest")
      assert has_element?(view, "#progress-streak-days")
      refute has_element?(view, "#progress-streak-days [data-practiced='true']")
    end

    test "ended: no current number, the last run and the longest are shown", %{
      conn: conn,
      scope: scope
    } do
      sessions_in_weeks(scope, [5, 4, 3, 2])

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='ended']")
      refute has_element?(view, "#progress-streak-current")
      assert has_element?(view, "#progress-streak-ended", "4")
      assert has_element?(view, "#progress-streak-longest", "4")
      assert has_element?(view, "#progress-streak-days")
    end

    test "none: only the invitation, no number and no days", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='none']")
      assert has_element?(view, "#progress-streak-invite")
      refute has_element?(view, "#progress-streak-current")
      refute has_element?(view, "#progress-streak-longest")
      refute has_element?(view, "#progress-streak-days")
    end

    test "tempo entries never feed the block", %{conn: conn, scope: scope} do
      tempo_entry_row_fixture(scope, exercise_name: "Scales", logged_at: DateTime.utc_now())

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-stat-tempos-value", "1")
      assert has_element?(view, "#progress-streak[data-state='none']")
    end

    test "the sample week never feeds the block", %{conn: conn} do
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-sample-tag")
      assert has_element?(view, "#progress-streak[data-state='none']")
    end

    test "a failed streak load shows its own message and leaves the rest of the screen", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      sessions_in_weeks(scope, [0])
      FaultInjection.fail_next!({:load, "progress_streak"}, user.id)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='failed']")
      assert has_element?(view, "#progress-streak-failed")
      refute has_element?(view, "#progress-streak-current")
      assert has_element?(view, "#progress-stats")
      assert has_element?(view, "#progress-chart")
      assert has_element?(view, "#progress-week-nav")
    end

    test "week navigation and ?week= leave the block unchanged", %{conn: conn, scope: scope} do
      sessions_in_weeks(scope, [0, 1, 2, 3])

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      before = view |> element("#progress-streak") |> render()

      view |> element("#progress-week-previous") |> render_click()
      assert view |> element("#progress-streak") |> render() == before

      view |> element("#progress-week-next") |> render_click()
      assert view |> element("#progress-streak") |> render() == before

      week = Date.to_iso8601(Date.add(this_monday(), -14))
      {:ok, other, _html} = live(connect_params(conn), ~p"/progress?#{[week: week]}")
      assert other |> element("#progress-streak") |> render() == before
    end

    test "a Free account's old run still counts for the longest streak", %{
      conn: conn,
      scope: scope
    } do
      sessions_in_weeks(scope, 20..31)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='ended']")
      assert has_element?(view, "#progress-streak-longest", "12")
    end

    test "existing accounts with past sessions see their streak with no action", %{
      conn: conn,
      scope: scope
    } do
      sessions_in_weeks(scope, [0, 1])

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak-current", "2")
    end

    test "another user's sessions are never counted", %{conn: conn} do
      other = Fretmonk.AccountsFixtures.user_fixture() |> scope_fixture()
      completed_session_fixture(other, Date.utc_today(), 30)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-streak[data-state='none']")
    end

    test "the dead render shows no streak block", %{conn: conn} do
      html = conn |> get(~p"/progress") |> html_response(200)

      assert LazyHTML.query(LazyHTML.from_document(html), "#progress-streak") |> Enum.count() == 0
    end
  end

  describe "history window on Free (feature 068)" do
    defp seed_ten_weeks(scope) do
      exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope, %{name: "All time"})

      for n <- 0..9 do
        week = Date.add(monday(), -7 * n)
        completed_session_fixture(scope, week, 10 + n)

        tempo_entry_row_fixture(scope,
          exercise: exercise,
          bpm: 60 + n,
          logged_at: DateTime.new!(week, ~T[12:00:00.000000])
        )
      end
    end

    test "weeks 0 to 3 render data, week 4 shows the notice and no numbers", %{
      conn: conn,
      scope: scope
    } do
      seed_ten_weeks(scope)
      set_tier(scope, :free)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      refute has_element?(view, "#progress-history-limit")

      for n <- 1..3 do
        view |> element("#progress-week-previous") |> render_click()
        assert has_element?(view, "#progress-stat-minutes-value", "#{10 + n}")
        refute has_element?(view, "#progress-history-limit")
      end

      view |> element("#progress-week-previous") |> render_click()

      assert has_element?(view, "#progress-history-limit[role='alert']")
      assert has_element?(view, "#progress-week-label")
      refute has_element?(view, "#progress-stats")
      refute has_element?(view, "#progress-chart")
      assert has_element?(view, "#progress-week-previous[aria-disabled='true']")
      assert has_element?(view, "#progress-rows li", "All time")

      view |> element("#progress-week-previous") |> render_click()
      assert has_element?(view, "#progress-history-limit")
      assert has_element?(view, "#progress-week-previous[aria-disabled='true']")
    end

    test "a ?week= address older than the floor shows the notice and no numbers", %{
      conn: conn,
      scope: scope
    } do
      seed_ten_weeks(scope)
      set_tier(scope, :free)

      {:ok, view, _html} =
        live(connect_params(conn), ~p"/progress?week=#{week_param(Date.add(monday(), -63))}")

      assert has_element?(view, "#progress-history-limit")
      refute has_element?(view, "#progress-stats")
      refute has_element?(view, "[id^='progress-stat-']")
      assert has_element?(view, "#progress-rows li", "All time")

      {:ok, view, _html} =
        live(connect_params(conn), ~p"/progress?week=#{week_param(Date.add(monday(), -21))}")

      refute has_element?(view, "#progress-history-limit")
      assert has_element?(view, "#progress-stat-minutes-value", "13")
    end

    test "the current week and the streak are unaffected on Free", %{conn: conn, scope: scope} do
      seed_ten_weeks(scope)
      set_tier(scope, :free)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")

      assert has_element?(view, "#progress-stat-minutes-value", "10")
      assert has_element?(view, "#progress-streak-current", "10")
    end

    test "under 4 weeks of history never shows the notice", %{conn: conn, scope: scope} do
      completed_session_fixture(scope, Date.add(monday(), -14), 30)
      set_tier(scope, :free)

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress")
      view |> element("#progress-week-previous") |> render_click()
      view |> element("#progress-week-previous") |> render_click()

      refute has_element?(view, "#progress-history-limit")
      assert has_element?(view, "#progress-stat-minutes-value", "30")
      assert has_element?(view, "#progress-week-previous[aria-disabled='true']")
    end

    test "Pro opens every week and so does the account after returning to Pro", %{
      conn: conn,
      scope: scope
    } do
      seed_ten_weeks(scope)
      old = week_param(Date.add(monday(), -63))

      {:ok, view, _html} = live(connect_params(conn), ~p"/progress?week=#{old}")
      refute has_element?(view, "#progress-history-limit")
      assert has_element?(view, "#progress-stat-minutes-value", "19")

      set_tier(scope, :free)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress?week=#{old}")
      assert has_element?(view, "#progress-history-limit")

      set_tier(scope, :pro)
      {:ok, view, _html} = live(connect_params(conn), ~p"/progress?week=#{old}")
      refute has_element?(view, "#progress-history-limit")
      assert has_element?(view, "#progress-stat-minutes-value", "19")
    end

    test "the older_history feature is not recorded for a week the Free account cannot see", %{
      conn: conn,
      scope: scope
    } do
      seed_ten_weeks(scope)
      set_tier(scope, :free)

      {:ok, _view, _html} =
        live(connect_params(conn), ~p"/progress?week=#{week_param(Date.add(monday(), -35))}")

      assert all_enqueued(worker: Fretmonk.Metrics.Workers.RecordFeatureUse) == []
    end
  end
end
