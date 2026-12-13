defmodule FretmonkWeb.TeamTemplateControllerTest do
  use FretmonkWeb.ConnCase, async: true

  import Fretmonk.TemplateMaterialFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Repo
  alias Fretmonk.Templates
  alias Fretmonk.Templates.TemplateChange

  setup %{conn: conn} do
    {:ok, identity, token} = Templates.grant_identity("Ana Souza")
    %{conn: conn, identity: identity, token: token}
  end

  defp authed(conn, token) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("accept", "application/json")
  end

  defp put_templates(conn, templates) do
    put(conn, "/team/templates", %{"templates" => templates})
  end

  defp change_count, do: Repo.aggregate(TemplateChange, :count)

  describe "authentication" do
    test "401 with the same body for every refusal", %{
      conn: conn,
      identity: identity,
      token: token
    } do
      body = %{"templates" => [template_attrs()]}

      expired =
        team_identity_fixture(token: "grt_old", expires_at: ~U[2020-01-01 00:00:00.000000Z])

      assert expired.id
      :ok = Templates.revoke_identity(identity.id)

      cases = [
        conn,
        put_req_header(conn, "authorization", "Basic abc"),
        put_req_header(conn, "authorization", "Bearer grt_wrong"),
        put_req_header(conn, "authorization", "Bearer grt_old"),
        put_req_header(conn, "authorization", "Bearer " <> token)
      ]

      for c <- cases do
        c = put(c, "/team/templates", body)
        assert json_response(c, 401) == %{"error" => "unauthorized"}
        assert get_resp_header(c, "cache-control") == ["no-store"]
      end

      assert change_count() == 0
      refute Repo.get_by(Exercise, team_key: hd(body["templates"])["key"])
    end

    test "a 401 on the 009/011/029 routes records no moderation row", %{conn: conn} do
      conn = put_req_header(conn, "accept", "application/json")

      for c <- [
            put(conn, "/team/templates", %{"templates" => []}),
            get(conn, "/team/templates/changes", key: "x"),
            put(conn, "/team/content", %{}),
            get(conn, "/team/plans/changes", key: "x"),
            get(conn, "/team/metrics")
          ] do
        assert json_response(c, 401) == %{"error" => "unauthorized"}
      end

      assert Repo.aggregate(Fretmonk.Moderation.Record, :count) == 0
    end

    test "a user session cookie alone is not enough", %{conn: conn} do
      conn = conn |> log_in_user(user_fixture()) |> put(~p"/team/templates", %{"templates" => []})
      assert json_response(conn, 401) == %{"error" => "unauthorized"}
    end

    test "a team token is not accepted on user routes", %{conn: conn, token: token} do
      conn = conn |> put_req_header("authorization", "Bearer " <> token) |> get(~p"/exercises")
      assert redirected_to(conn)
    end
  end

  describe "PUT /team/templates" do
    test "loads, then reports unchanged and updated", %{conn: conn, token: token} do
      item = template_attrs(%{"key" => "scale-a"})

      first = conn |> authed(token) |> put_templates([item]) |> json_response(200)
      assert first == %{"results" => [%{"key" => "scale-a", "status" => "loaded"}]}

      again = conn |> authed(token) |> put_templates([item]) |> json_response(200)
      assert again == %{"results" => [%{"key" => "scale-a", "status" => "unchanged"}]}
      assert change_count() == 1

      changed = put_in(item, ["texts", "pt", "instructions"], "Novo")
      update = conn |> authed(token) |> put_templates([changed]) |> json_response(200)
      assert update == %{"results" => [%{"key" => "scale-a", "status" => "updated"}]}
      assert change_count() == 2
    end

    test "results follow the request order and the response is not cached", %{
      conn: conn,
      token: token
    } do
      items = for key <- ["zz-last", "aa-first", "mm-mid"], do: template_attrs(%{"key" => key})
      conn = conn |> authed(token) |> put_templates(items)

      assert Enum.map(json_response(conn, 200)["results"], & &1["key"]) ==
               ["zz-last", "aa-first", "mm-mid"]

      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end

    test "422 lists every problem and applies nothing", %{conn: conn, token: token} do
      good = template_attrs(%{"key" => "good-one"})
      bad_duration = template_attrs(%{"key" => "bad-dur", "default_duration_minutes" => 7})

      bad_key =
        template_attrs(%{
          "key" => "Bad Key",
          "texts" => %{"pt" => %{"name" => "SEGREDO-TEXTO", "instructions" => ""}}
        })

      conn = conn |> authed(token) |> put_templates([good, bad_duration, bad_key])
      body = json_response(conn, 422)
      codes = Enum.map(body["errors"], & &1["code"])
      assert "duration_invalid" in codes
      assert "key_invalid" in codes

      key_error = Enum.find(body["errors"], &(&1["code"] == "key_invalid"))
      assert key_error["key"] == nil
      assert key_error["index"] == 2
      refute conn.resp_body =~ "SEGREDO-TEXTO"
      refute Repo.get_by(Exercise, team_key: "good-one")
      assert change_count() == 0
    end

    test "an empty or oversize batch is refused", %{conn: conn, token: token} do
      assert conn |> authed(token) |> put_templates([]) |> json_response(422)

      items = for n <- 1..201, do: template_attrs(%{"key" => "k-#{n}"})
      assert conn |> authed(token) |> put_templates(items) |> json_response(422)
      assert change_count() == 0
    end

    test "200 templates are accepted", %{conn: conn, token: token} do
      items = for n <- 1..200, do: template_attrs(%{"key" => "b-#{n}"})
      body = conn |> authed(token) |> put_templates(items) |> json_response(200)
      assert length(body["results"]) == 200
    end

    test "malformed JSON is 400", %{conn: conn, token: token} do
      {400, _headers, body} =
        assert_error_sent 400, fn ->
          conn
          |> authed(token)
          |> put_req_header("content-type", "application/json")
          |> put("/team/templates", "{not json")
        end

      assert Jason.decode!(body) == %{"error" => "malformed_json"}
    end

    test "a body over 1 MB is 413", %{conn: conn, token: token} do
      big = Jason.encode!(%{"templates" => [], "pad" => String.duplicate("a", 1_100_000)})

      assert_error_sent 413, fn ->
        conn
        |> authed(token)
        |> put_req_header("content-type", "application/json")
        |> put("/team/templates", big)
      end
    end

    test "other methods and paths are 404", %{conn: conn, token: token} do
      conn = authed(conn, token)

      for request <- [
            fn -> delete(conn, "/team/templates") end,
            fn -> get(conn, "/team/other") end,
            fn -> post(conn, "/team/templates", %{}) end
          ] do
        try do
          assert request.().status == 404
        rescue
          error in Phoenix.Router.NoRouteError -> assert error.plug_status == 404
        end
      end
    end
  end

  describe "GET /team/templates/changes" do
    test "returns the records of a key, newest first", %{conn: conn, token: token} do
      item = template_attrs(%{"key" => "rec-1"})
      conn |> authed(token) |> put_templates([item]) |> json_response(200)
      changed = put_in(item, ["texts", "pt", "instructions"], "Novo")
      conn |> authed(token) |> put_templates([changed]) |> json_response(200)

      body =
        conn
        |> authed(token)
        |> get("/team/templates/changes", key: "rec-1")
        |> json_response(200)

      assert [%{"action" => "update"} = newest, %{"action" => "load"}] = body["changes"]
      assert newest["identity"] == "Ana Souza"
      assert newest["key"] == "rec-1"
      assert {:ok, _, _} = DateTime.from_iso8601(newest["at"])
    end

    test "422 on a missing or bad key", %{conn: conn, token: token} do
      assert conn |> authed(token) |> get("/team/templates/changes") |> json_response(422)

      assert conn
             |> authed(token)
             |> get("/team/templates/changes", key: "Bad Key")
             |> json_response(422)
    end

    test "requires a token", %{conn: conn} do
      conn = get(conn, "/team/templates/changes", key: "rec-1")
      assert json_response(conn, 401) == %{"error" => "unauthorized"}
    end
  end

  describe "material (033)" do
    test "422 lists every material error with key, field and code", %{conn: conn, token: token} do
      item =
        template_with_material_attrs(%{
          "key" => "mat-422",
          "clips" => [clip_attrs(%{"start_seconds" => 50, "end_seconds" => 40})],
          "tuning" => "open_g"
        })

      conn = conn |> authed(token) |> put_templates([item])

      assert %{"errors" => errors} = json_response(conn, 422)

      assert Enum.sort_by(errors, & &1["field"]) == [
               %{
                 "key" => "mat-422",
                 "field" => "clips.0.end_seconds",
                 "code" => "end_after_start",
                 "message" => "end must be after start"
               },
               %{
                 "key" => "mat-422",
                 "field" => "tuning",
                 "code" => "tuning_invalid",
                 "message" => "must be one of standard, drop_d, half_step_down"
               }
             ]

      assert Repo.get_by(Exercise, team_key: "mat-422") == nil
    end

    test "413 names the limit as JSON", %{conn: conn, token: token} do
      body = Jason.encode!(%{"templates" => [], "padding" => String.duplicate("a", 1_000_100)})

      {413, _headers, response} =
        assert_error_sent 413, fn ->
          conn
          |> authed(token)
          |> put_req_header("content-type", "application/json")
          |> put("/team/templates", body)
        end

      assert Jason.decode!(response) == %{
               "error" => "body_too_large",
               "limit_bytes" => 1_000_000,
               "message" =>
                 "request body exceeds 1,000,000 bytes; split the file into smaller requests"
             }
    end
  end
end
