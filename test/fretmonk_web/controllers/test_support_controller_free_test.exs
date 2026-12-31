defmodule FretmonkWeb.TestSupportControllerFreeTest do
  use FretmonkWeb.ConnCase, async: true

  import Ecto.Query

  alias Fretmonk.Accounts.User
  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.{Exercise, VideoClip}
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Practice.CompletedSession
  alias Fretmonk.Repo

  # contracts/device-and-test-support.md "Test support"

  setup :register_and_sign_in

  defp tier_of(user), do: Repo.one(from u in User, where: u.id == ^user.id, select: u.tier)

  defp updated_ats(schema, user),
    do:
      Repo.all(
        from r in schema,
          where: r.user_id == ^user.id,
          order_by: r.inserted_at,
          select: r.updated_at
      )

  describe "POST /__test__/tier" do
    test "switches the signed-in user to free and back to pro", %{conn: conn, user: user} do
      assert conn |> post(~p"/__test__/tier", %{"tier" => "free"}) |> response(204)
      assert tier_of(user) == :free

      assert conn |> post(~p"/__test__/tier", %{"tier" => "pro"}) |> response(204)
      assert tier_of(user) == :pro
    end

    test "reads JSON bodies too", %{conn: conn, user: user} do
      assert conn
             |> put_req_header("content-type", "application/json")
             |> post(~p"/__test__/tier", Jason.encode!(%{"tier" => "free"}))
             |> response(204)

      assert tier_of(user) == :free
    end

    test "refuses an unknown or missing tier and leaves the tier alone", %{conn: conn, user: user} do
      before = tier_of(user)
      assert conn |> post(~p"/__test__/tier", %{"tier" => "gold"}) |> response(400)
      assert conn |> post(~p"/__test__/tier", %{}) |> response(400)
      assert tier_of(user) == before
    end
  end

  describe "POST /__test__/seed/exercises" do
    test "creates the stated count with strictly increasing updated_at", %{conn: conn, user: user} do
      count = Entitlements.limit(Entitlements.for_tier(:free), :exercises) + 5

      body =
        conn
        |> post(~p"/__test__/seed/exercises", %{"count" => count, "touch_order" => "asc"})
        |> json_response(200)

      assert length(body["exercise_ids"]) == count
      stamps = updated_ats(Exercise, user)
      assert length(stamps) == count
      assert stamps == Enum.sort(stamps, DateTime)
      assert length(Enum.uniq(stamps)) == count
    end

    test "touch_order desc makes the first one the most recent", %{conn: conn, user: user} do
      conn
      |> post(~p"/__test__/seed/exercises", %{"count" => "3", "touch_order" => "desc"})
      |> json_response(200)

      [first, _, last] =
        Repo.all(
          from e in Exercise, where: e.user_id == ^user.id, order_by: e.name, select: e.updated_at
        )

      assert DateTime.compare(first, last) == :gt
    end

    test "refuses a bad count", %{conn: conn} do
      assert conn |> post(~p"/__test__/seed/exercises", %{"count" => "0"}) |> response(400)
      assert conn |> post(~p"/__test__/seed/exercises", %{"count" => "x"}) |> response(400)

      assert conn
             |> post(~p"/__test__/seed/exercises", %{"count" => 2, "touch_order" => "sideways"})
             |> response(400)
    end
  end

  describe "POST /__test__/seed/plans" do
    test "creates n plans, k stored-active, past the Free limit", %{conn: conn, user: user} do
      free = Entitlements.for_tier(:free)
      count = Entitlements.limit(free, :plans) + 2
      active = Entitlements.limit(free, :active_plans) + 1

      body =
        conn
        |> post(~p"/__test__/seed/plans", %{"count" => count, "active" => active})
        |> json_response(200)

      assert length(body["plan_ids"]) == count
      plans = Repo.all(from p in Plan, where: p.user_id == ^user.id)
      assert length(plans) == count
      assert Enum.count(plans, & &1.active) == active

      stamps = updated_ats(Plan, user)
      assert stamps == Enum.sort(stamps, DateTime)
      assert length(Enum.uniq(stamps)) == count
    end

    test "defaults to no active plan and refuses active above count", %{conn: conn, user: user} do
      conn |> post(~p"/__test__/seed/plans", %{"count" => "2"}) |> json_response(200)

      assert Repo.aggregate(from(p in Plan, where: p.user_id == ^user.id and p.active), :count) ==
               0

      assert conn
             |> post(~p"/__test__/seed/plans", %{"count" => "2", "active" => "3"})
             |> response(400)
    end
  end

  describe "POST /__test__/seed/clips" do
    setup %{conn: conn} do
      %{"exercise_ids" => [id]} =
        conn |> post(~p"/__test__/seed/exercises", %{"count" => "1"}) |> json_response(200)

      %{exercise_id: id}
    end

    test "sets n clips and m tablatures past the Free limits", %{conn: conn, exercise_id: id} do
      free = Entitlements.for_tier(:free)
      clips = Entitlements.limit(free, :clips_per_exercise) + 1
      tabs = Entitlements.limit(free, :tablatures_per_exercise) + 1
      assert tabs <= Entitlements.limit(Entitlements.for_tier(:pro), :tablatures_per_exercise)

      assert conn
             |> post(~p"/__test__/seed/clips", %{
               "exercise_id" => id,
               "count" => clips,
               "tablatures" => tabs
             })
             |> response(204)

      assert Repo.aggregate(from(c in VideoClip, where: c.exercise_id == ^id), :count) == clips
      assert length(Repo.get!(Exercise, id).tablatures) == tabs
    end

    test "replaces what was there", %{conn: conn, exercise_id: id} do
      conn
      |> post(~p"/__test__/seed/clips", %{"exercise_id" => id, "count" => "4"})
      |> response(204)

      conn
      |> post(~p"/__test__/seed/clips", %{"exercise_id" => id, "count" => "2"})
      |> response(204)

      assert Repo.aggregate(from(c in VideoClip, where: c.exercise_id == ^id), :count) == 2
    end

    test "leaves the tablatures alone when none are asked for", %{conn: conn, exercise_id: id} do
      before = Repo.get!(Exercise, id).tablatures

      conn
      |> post(~p"/__test__/seed/clips", %{"exercise_id" => id, "count" => "2"})
      |> response(204)

      assert Repo.get!(Exercise, id).tablatures == before
    end

    test "refuses another user's or an unknown exercise", %{conn: conn} do
      assert conn
             |> post(~p"/__test__/seed/clips", %{
               "exercise_id" => Ecto.UUID.generate(),
               "count" => "1"
             })
             |> response(400)

      assert conn
             |> post(~p"/__test__/seed/clips", %{"exercise_id" => "nope", "count" => "1"})
             |> response(400)
    end
  end

  describe "POST /__test__/seed/history" do
    test "logs practice in each of the last n weeks", %{conn: conn, user: user} do
      assert conn |> post(~p"/__test__/seed/history", %{"weeks" => 6}) |> response(204)

      dates = Repo.all(from s in CompletedSession, where: s.user_id == ^user.id, select: s.date)
      assert length(dates) == 6

      mondays = dates |> Enum.map(&Date.beginning_of_week/1) |> Enum.uniq()
      assert length(mondays) == 6
    end

    test "refuses a bad weeks count", %{conn: conn} do
      assert conn |> post(~p"/__test__/seed/history", %{"weeks" => "0"}) |> response(400)
      assert conn |> post(~p"/__test__/seed/history", %{}) |> response(400)
    end
  end

  describe "the routes" do
    test "all live under /__test__, the scope mounted only when test routes are enabled" do
      paths =
        for %{path: path, plug_opts: action} <- FretmonkWeb.Router.__routes__(),
            action in [
              :set_tier,
              :seed_free_exercises,
              :seed_free_plans,
              :seed_free_clips,
              :seed_free_history
            ],
            do: path

      assert length(paths) == 5
      assert Enum.all?(paths, &String.starts_with?(&1, "/__test__/"))
    end
  end
end
