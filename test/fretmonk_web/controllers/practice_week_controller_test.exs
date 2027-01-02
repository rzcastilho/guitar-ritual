defmodule FretmonkWeb.PracticeWeekControllerTest do
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.PracticeFixtures

  defp iso_today, do: Date.to_iso8601(today())

  describe "signed in" do
    setup :register_and_sign_in

    setup %{user: user} do
      scope = scope_fixture(user)
      weekday = Date.day_of_week(today())
      %{plan: plan} = practice_plan_fixture(scope, %{weekday => [10, 15]})
      %{scope: scope, plan: plan, weekday: weekday}
    end

    test "200 with the seven days, no-store and the owner id", %{conn: conn, user: user} do
      conn = get(conn, ~p"/practice/week?date=#{iso_today()}&tz=America/Sao_Paulo")
      body = json_response(conn, 200)

      assert body["status"] == "ok"
      assert body["schema"] == 1
      assert body["owner_id"] == user.id
      assert body["time_zone"] == "America/Sao_Paulo"
      assert body["locale"] == user.locale
      assert is_binary(body["confirmed_at"]) and is_binary(body["csrf_token"])
      assert [%{"weekday" => 1} | _] = body["days"]
      assert length(body["days"]) == 7

      assert Date.from_iso8601!(body["week_end"]) ==
               Date.add(Date.from_iso8601!(body["week_start"]), 6)

      assert get_resp_header(conn, "cache-control") |> Enum.join() =~ "no-store"
    end

    test "the week carries the kept takes limit on Free and none on Pro (068)", %{
      conn: conn,
      scope: scope
    } do
      import Fretmonk.FreeTierHelpers, only: [set_tier: 2]

      set_tier(scope, :free)

      limit =
        Fretmonk.Entitlements.limit(
          Fretmonk.Entitlements.for_tier(:free),
          :kept_takes_per_exercise
        )

      url = ~p"/practice/week?date=#{iso_today()}"

      assert conn |> get(url) |> json_response(200) |> Map.get("max_kept_takes") == limit

      set_tier(scope, :pro)
      refute conn |> get(url) |> json_response(200) |> Map.has_key?("max_kept_takes")
    end

    test "the week lists the locked Pro tools on Free and omits them on Pro (069)", %{
      conn: conn,
      scope: scope
    } do
      import Fretmonk.FreeTierHelpers, only: [set_tier: 2]

      url = ~p"/practice/week?date=#{iso_today()}"

      set_tier(scope, :free)
      locked = conn |> get(url) |> json_response(200) |> Map.get("locked_tools")

      assert locked == Fretmonk.Entitlements.locked_tools(Fretmonk.Entitlements.for_tier(:free))
      assert locked != []

      set_tier(scope, :pro)
      refute conn |> get(url) |> json_response(200) |> Map.has_key?("locked_tools")
    end

    test "a tier, capabilities or locked_tools param changes nothing (069, FR-012)", %{
      conn: conn,
      scope: scope
    } do
      import Fretmonk.FreeTierHelpers, only: [set_tier: 2]

      set_tier(scope, :free)
      free = Fretmonk.Entitlements.locked_tools(Fretmonk.Entitlements.for_tier(:free))
      url = ~p"/practice/week?date=#{iso_today()}&tier=pro&capabilities=all&locked_tools="

      assert conn |> get(url) |> json_response(200) |> Map.get("locked_tools") == free

      set_tier(scope, :pro)
      url = ~p"/practice/week?date=#{iso_today()}&tier=free&locked_tools=note_reader"
      refute conn |> get(url) |> json_response(200) |> Map.has_key?("locked_tools")
    end

    test "today's day carries the opening of the plan", %{conn: conn, weekday: weekday} do
      body = conn |> get(~p"/practice/week?date=#{iso_today()}") |> json_response(200)

      assert %{"status" => "ok", "opening" => %{"blocks" => [_, _], "today_weekday" => ^weekday}} =
               Enum.find(body["days"], &(&1["date"] == iso_today()))
    end

    test "an invalid zone is answered as America/Sao_Paulo", %{conn: conn} do
      body =
        conn |> get(~p"/practice/week?date=#{iso_today()}&tz=Nowhere/Land") |> json_response(200)

      assert body["time_zone"] == "America/Sao_Paulo"
    end

    test "422 for a bad or out-of-window date", %{conn: conn} do
      for date <- ["", "nope", "2000-01-01", Date.to_iso8601(Date.add(today(), 30))] do
        assert %{"status" => "invalid"} =
                 conn |> get(~p"/practice/week?date=#{date}") |> json_response(422)
      end

      assert %{"status" => "invalid"} = conn |> get(~p"/practice/week") |> json_response(422)
    end

    test "another user's plan never appears", %{conn: conn} do
      other_user = Fretmonk.AccountsFixtures.user_fixture()
      %{plan: other_plan} = practice_plan_fixture(scope_fixture(other_user), %{1 => [5, 5, 5]})

      raw = conn |> get(~p"/practice/week?date=#{iso_today()}") |> response(200)

      refute raw =~ other_plan.id
      refute raw =~ other_user.id
    end

    test "the csrf_token is accepted by POST /practice/facts", %{conn: conn, plan: plan} do
      conn =
        conn
        |> put_private(:plug_skip_csrf_protection, false)
        |> get(~p"/practice/week?date=#{iso_today()}")

      token = json_response(conn, 200)["csrf_token"]

      posted =
        conn
        |> recycle()
        |> put_private(:plug_skip_csrf_protection, false)
        |> put_req_header("x-csrf-token", token)
        |> post(~p"/practice/facts", fact("day_state", plan.id, %{"state" => state_map(%{})}))

      assert %{"status" => "ok"} = json_response(posted, 200)
    end
  end

  test "401 signed_out without a session", %{conn: conn} do
    conn = get(conn, ~p"/practice/week?date=#{iso_today()}")

    assert %{"status" => "signed_out"} = json_response(conn, 401)
    assert get_resp_header(conn, "cache-control") |> Enum.join() =~ "no-store"
  end
end
