defmodule FretmonkWeb.TeamMetricsControllerTest do
  use FretmonkWeb.ConnCase, async: true

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.TemplatesFixtures, only: [team_identity_fixture: 1]

  alias Fretmonk.Metrics.{FeatureUse, UsageEvent}
  alias Fretmonk.Repo
  alias Fretmonk.Templates
  alias Fretmonk.Gallery.PlanChange
  alias Fretmonk.Templates.TemplateChange

  setup %{conn: conn} do
    {:ok, identity, token} = Templates.grant_identity("Ana (metrics)")
    %{conn: conn, identity: identity, token: token}
  end

  defp authed(conn, token) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("accept", "application/json")
  end

  defp seed_events do
    account = Ecto.UUID.generate()

    Repo.insert_all(UsageEvent, [
      %{
        id: Ecto.UUID.generate(),
        account_id: account,
        type: :account_created,
        date: Date.utc_today()
      },
      %{
        id: Ecto.UUID.generate(),
        account_id: account,
        type: :session_completed,
        date: Date.utc_today()
      }
    ])

    account
  end

  test "200 with the exact shape and 12 entries per list", %{conn: conn, token: token} do
    account = seed_events()

    conn = conn |> authed(token) |> get("/team/metrics")
    body = json_response(conn, 200)

    assert get_resp_header(conn, "cache-control") == ["no-store"]

    assert body |> Map.keys() |> Enum.sort() ==
             ~w(as_of consistency feature_use growth retention tempo_progress)

    assert length(body["consistency"]["weeks"]) == 12
    assert length(body["retention"]["cohorts"]) == 12
    assert length(body["growth"]["months"]) == 12

    assert %{"pairs" => 0, "mean_percent" => nil, "median_percent" => nil} =
             body["tempo_progress"]

    assert %{"sessions" => 1, "active_users" => 1, "sessions_per_active_user" => 1.0} =
             hd(body["consistency"]["weeks"])

    assert %{"accounts" => 1} = hd(body["growth"]["months"])

    refute inspect(body) =~ account
  end

  test "feature_use has 12 weeks of 9 features, with the contract shape and no identifier",
       %{conn: conn, token: token} do
    account = Ecto.UUID.generate()
    today = Date.utc_today()

    Repo.insert_all(FeatureUse, [
      %{account_id: account, feature: :speed_trainer, date: today},
      %{account_id: account, feature: :note_reader, date: today}
    ])

    body = conn |> authed(token) |> get("/team/metrics") |> json_response(200)
    weeks = body["feature_use"]["weeks"]

    assert length(weeks) == 12
    assert hd(weeks)["week_start"] =~ ~r/^\d{4}-\d{2}-\d{2}$/

    assert Enum.all?(
             weeks,
             &(&1 |> Map.keys() |> Enum.sort() == ~w(active_accounts features week_start))
           )

    assert Enum.all?(weeks, &(length(&1["features"]) == 9))

    assert hd(hd(weeks)["features"]) ==
             %{"feature" => "speed_trainer", "accounts" => 1, "share_percent" => 100.0}

    assert Enum.map(hd(weeks)["features"], & &1["feature"]) ==
             ~w(speed_trainer note_reader recorder backing_audio speed_control tab_variation_switching fretboard_editing multiple_active_plans older_history)

    assert %{"feature" => "recorder", "accounts" => 0, "share_percent" => +0.0} =
             Enum.at(hd(weeks)["features"], 2)

    assert %{"active_accounts" => 0, "features" => [%{"share_percent" => nil} | _]} =
             List.last(weeks)

    refute inspect(body) =~ account
  end

  test "the existing members are unchanged by feature-use rows", %{conn: conn, token: token} do
    seed_events()
    members = ~w(as_of consistency tempo_progress retention growth)

    before =
      conn |> authed(token) |> get("/team/metrics") |> json_response(200) |> Map.take(members)

    Repo.insert_all(FeatureUse, [
      %{account_id: Ecto.UUID.generate(), feature: :recorder, date: Date.utc_today()}
    ])

    after_ =
      conn |> authed(token) |> get("/team/metrics") |> json_response(200) |> Map.take(members)

    assert after_ == before
  end

  test "month fields use YYYY-MM", %{conn: conn, token: token} do
    body = conn |> authed(token) |> get("/team/metrics") |> json_response(200)

    assert hd(body["growth"]["months"])["month"] =~ ~r/^\d{4}-\d{2}$/
    assert hd(body["retention"]["cohorts"])["month"] =~ ~r/^\d{4}-\d{2}$/
    assert hd(body["consistency"]["weeks"])["week_start"] =~ ~r/^\d{4}-\d{2}-\d{2}$/
  end

  test "401 for every refusal, including a signed-in user's session cookie", ctx do
    %{conn: conn, identity: identity, token: token} = ctx

    team_identity_fixture(token: "grt_old", expires_at: ~U[2020-01-01 00:00:00.000000Z])
    :ok = Templates.revoke_identity(identity.id)

    cases = [
      conn,
      put_req_header(conn, "authorization", "Basic abc"),
      put_req_header(conn, "authorization", "Bearer grt_wrong"),
      put_req_header(conn, "authorization", "Bearer grt_old"),
      put_req_header(conn, "authorization", "Bearer " <> token),
      log_in_user(conn, user_fixture())
    ]

    for c <- cases do
      c = get(c, "/team/metrics")
      assert json_response(c, 401) == %{"error" => "unauthorized"}
      assert get_resp_header(c, "cache-control") == ["no-store"]
    end
  end

  test "reading writes no team change", %{conn: conn, token: token} do
    counts = fn -> Enum.map([TemplateChange, PlanChange], &Repo.aggregate(&1, :count)) end
    before = counts.()
    conn |> authed(token) |> get("/team/metrics") |> json_response(200)
    assert counts.() == before
  end

  test "the route is not logged", %{conn: conn, token: token} do
    log =
      ExUnit.CaptureLog.capture_log(fn ->
        conn |> authed(token) |> get("/team/metrics") |> json_response(200)
      end)

    refute log =~ "/team/metrics"
    refute log =~ "usage_events"
  end

  test "503 when the database cannot answer", %{conn: conn, token: token} do
    Repo.query!("ALTER TABLE usage_events RENAME TO usage_events_gone")

    conn = conn |> authed(token) |> get("/team/metrics")

    assert json_response(conn, 503) == %{"error" => "unavailable"}
  end
end
