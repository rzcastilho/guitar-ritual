defmodule FretmonkWeb.ProgressLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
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
end
