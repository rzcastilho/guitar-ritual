defmodule FretmonkWeb.TeamContentControllerTest do
  use FretmonkWeb.ConnCase, async: true

  import Fretmonk.GalleryFixtures, only: [plan_input: 1]
  import Fretmonk.TemplateMaterialFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Gallery.{PlanChange, ReadyPlan}
  alias Fretmonk.Repo
  alias Fretmonk.Templates

  setup %{conn: conn} do
    {:ok, identity, token} = Templates.grant_identity("Ana (content)")
    template = template_fixture()
    %{conn: conn, identity: identity, token: token, template: template.team_key}
  end

  defp authed(conn, token) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("accept", "application/json")
  end

  defp put_content(conn, body), do: put(conn, "/team/content", body)
  defp plan_count, do: Repo.aggregate(ReadyPlan, :count)
  defp change_count, do: Repo.aggregate(PlanChange, :count)

  describe "authentication" do
    test "401 with the same body for every refusal", ctx do
      %{conn: conn, identity: identity, token: token, template: template} = ctx
      body = %{"plans" => [plan_input(%{template: template})]}

      team_identity_fixture(token: "grt_old", expires_at: ~U[2020-01-01 00:00:00.000000Z])
      :ok = Templates.revoke_identity(identity.id)

      cases = [
        conn,
        put_req_header(conn, "authorization", "Basic abc"),
        put_req_header(conn, "authorization", "Bearer grt_wrong"),
        put_req_header(conn, "authorization", "Bearer grt_old"),
        put_req_header(conn, "authorization", "Bearer " <> token)
      ]

      for c <- cases do
        c = put_content(c, body)
        assert json_response(c, 401) == %{"error" => "unauthorized"}
        assert get_resp_header(c, "cache-control") == ["no-store"]
        assert json_response(get(c, "/team/plans/changes", key: "x"), 401)
      end

      assert plan_count() == 0
      assert change_count() == 0
    end

    test "a user session cookie alone is not enough", %{conn: conn} do
      conn = conn |> log_in_user(user_fixture()) |> put_content(%{"plans" => []})
      assert json_response(conn, 401) == %{"error" => "unauthorized"}
    end
  end

  describe "PUT /team/content" do
    test "200 shape: both lists always present, in request order", ctx do
      %{conn: conn, token: token, template: template} = ctx
      items = for key <- ["zz-last", "aa-first"], do: plan_input(%{key: key, template: template})

      conn = conn |> authed(token) |> put_content(%{"plans" => items})

      assert json_response(conn, 200) == %{
               "templates" => [],
               "plans" => [
                 %{"key" => "zz-last", "status" => "loaded"},
                 %{"key" => "aa-first", "status" => "loaded"}
               ]
             }

      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end

    test "loaded, unchanged and updated; templates and plans together", ctx do
      %{conn: conn, token: token} = ctx
      tpl = template_attrs(%{"key" => "new-tpl"})
      item = plan_input(%{key: "uses-new", template: "new-tpl"})
      body = %{"templates" => [tpl], "plans" => [item]}

      assert conn |> authed(token) |> put_content(body) |> json_response(200) == %{
               "templates" => [%{"key" => "new-tpl", "status" => "loaded"}],
               "plans" => [%{"key" => "uses-new", "status" => "loaded"}]
             }

      assert conn |> authed(token) |> put_content(body) |> json_response(200) == %{
               "templates" => [%{"key" => "new-tpl", "status" => "unchanged"}],
               "plans" => [%{"key" => "uses-new", "status" => "unchanged"}]
             }

      changed = %{body | "plans" => [Map.put(item, "level", "advanced")]}

      assert %{"plans" => [%{"status" => "updated"}]} =
               conn |> authed(token) |> put_content(changed) |> json_response(200)

      assert change_count() == 2
    end

    test "templates-only request still carries an empty plans list", ctx do
      %{conn: conn, token: token} = ctx
      body = %{"templates" => [template_attrs(%{"key" => "t-only"})]}

      assert conn |> authed(token) |> put_content(body) |> json_response(200) ==
               %{"templates" => [%{"key" => "t-only", "status" => "loaded"}], "plans" => []}
    end

    test "422 shape with section, key, index, field and code; nothing applied", ctx do
      %{conn: conn, token: token, template: template} = ctx
      secret = "SEGREDO-TITULO"

      good = plan_input(%{key: "good-one", template: template})

      bad_block =
        plan_input(%{
          key: "bad-block",
          blocks: [
            %{
              "template" => template,
              "day" => 1,
              "position" => 1,
              "duration_minutes" => 7,
              "start_bpm" => 60,
              "target_bpm" => 80
            },
            %{
              "template" => "scale-x",
              "day" => 1,
              "position" => 2,
              "duration_minutes" => 10,
              "start_bpm" => 60,
              "target_bpm" => 80
            }
          ]
        })

      bad_key =
        plan_input(%{key: "Bad Key", template: template, texts: %{"pt" => %{"title" => secret}}})

      bad_template = template_attrs(%{"key" => "bad-tpl", "default_duration_minutes" => 7})

      conn =
        conn
        |> authed(token)
        |> put_content(%{"templates" => [bad_template], "plans" => [good, bad_block, bad_key]})

      %{"errors" => errors} = json_response(conn, 422)

      assert %{
               "section" => "plans",
               "key" => "bad-block",
               "field" => "blocks[0].duration_minutes",
               "code" => "duration_invalid"
             } =
               Enum.find(errors, &(&1["code"] == "duration_invalid" and &1["section"] == "plans"))

      assert %{"field" => "blocks[1].template", "key" => "bad-block"} =
               Enum.find(errors, &(&1["code"] == "template_unknown"))

      key_error = Enum.find(errors, &(&1["code"] == "key_invalid"))
      assert key_error["key"] == nil
      assert key_error["index"] == 2
      assert key_error["section"] == "plans"

      assert %{"section" => "templates", "key" => "bad-tpl"} =
               Enum.find(
                 errors,
                 &(&1["code"] == "duration_invalid" and &1["section"] == "templates")
               )

      refute conn.resp_body =~ secret
      assert plan_count() == 0
      assert change_count() == 0
    end

    test "content_required and field_unknown are request errors", %{conn: conn, token: token} do
      conn = authed(conn, token)

      assert %{"errors" => [%{"section" => "request", "code" => "content_required"}]} =
               conn |> put_content(%{}) |> json_response(422)

      assert %{"errors" => [%{"section" => "request", "code" => "content_required"}]} =
               conn |> put_content(%{"plans" => [], "templates" => []}) |> json_response(422)

      assert %{
               "errors" => [
                 %{"section" => "request", "code" => "field_unknown", "field" => "extra"}
               ]
             } =
               conn |> put_content(%{"plans" => [], "extra" => 1}) |> json_response(422)
    end

    test "more than 100 plans is refused", %{conn: conn, token: token, template: template} do
      items = for n <- 1..101, do: plan_input(%{key: "k-#{n}", template: template})

      assert %{"errors" => [%{"code" => "batch_too_large"}]} =
               conn |> authed(token) |> put_content(%{"plans" => items}) |> json_response(422)

      assert plan_count() == 0
    end

    test "a body over 1 MB is 413", %{conn: conn, token: token} do
      big = Jason.encode!(%{"plans" => [], "pad" => String.duplicate("a", 1_100_000)})

      assert_error_sent 413, fn ->
        conn
        |> authed(token)
        |> put_req_header("content-type", "application/json")
        |> put("/team/content", big)
      end
    end
  end

  describe "GET /team/plans/changes" do
    test "returns the records of a key, newest first", ctx do
      %{conn: conn, token: token, template: template} = ctx
      item = plan_input(%{key: "rec-1", template: template})
      conn |> authed(token) |> put_content(%{"plans" => [item]}) |> json_response(200)
      changed = Map.put(item, "level", "advanced")
      conn |> authed(token) |> put_content(%{"plans" => [changed]}) |> json_response(200)

      body =
        conn |> authed(token) |> get("/team/plans/changes", key: "rec-1") |> json_response(200)

      assert [%{"action" => "update"} = newest, %{"action" => "load"}] = body["changes"]
      assert newest["identity"] == "Ana (content)"
      assert newest["key"] == "rec-1"
      assert {:ok, _, _} = DateTime.from_iso8601(newest["at"])
    end

    test "unknown key is an empty list; the response is not cached", %{conn: conn, token: token} do
      conn = conn |> authed(token) |> get("/team/plans/changes", key: "nothing-here")
      assert json_response(conn, 200) == %{"changes" => []}
      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end

    test "422 on a missing or invalid key", %{conn: conn, token: token} do
      conn = authed(conn, token)

      assert %{"errors" => [%{"key" => nil, "field" => "key", "code" => "key_invalid"}]} =
               conn |> get("/team/plans/changes") |> json_response(422)

      assert conn |> get("/team/plans/changes", key: "Bad Key") |> json_response(422)
    end
  end

  describe "PUT /team/templates (009 contract)" do
    test "keeps its response and error shapes", %{conn: conn, token: token} do
      item = template_attrs(%{"key" => "legacy-1"})

      assert conn
             |> authed(token)
             |> put("/team/templates", %{"templates" => [item]})
             |> json_response(200) ==
               %{"results" => [%{"key" => "legacy-1", "status" => "loaded"}]}

      bad = template_attrs(%{"key" => "legacy-2", "default_duration_minutes" => 7})

      body =
        conn
        |> authed(token)
        |> put("/team/templates", %{"templates" => [bad]})
        |> json_response(422)

      assert [%{"code" => "duration_invalid"} = error] = body["errors"]
      refute Map.has_key?(error, "section")
    end
  end

  describe "material (033)" do
    test "422 lists every material error with key, field and code", %{conn: conn, token: token} do
      item =
        template_with_material_attrs(%{
          "key" => "mat-c422",
          "clips" => [clip_attrs(%{"start_seconds" => 50, "end_seconds" => 40})],
          "tuning" => "open_g"
        })

      conn = conn |> authed(token) |> put_content(%{"templates" => [item]})

      assert %{"errors" => errors} = json_response(conn, 422)

      assert Enum.sort_by(errors, & &1["field"]) == [
               %{
                 "section" => "templates",
                 "key" => "mat-c422",
                 "field" => "clips.0.end_seconds",
                 "code" => "end_after_start",
                 "message" => "end must be after start"
               },
               %{
                 "section" => "templates",
                 "key" => "mat-c422",
                 "field" => "tuning",
                 "code" => "tuning_invalid",
                 "message" => "must be one of standard, drop_d, half_step_down"
               }
             ]

      assert Repo.get_by(Exercise, team_key: "mat-c422") == nil
    end

    test "413 names the limit as JSON", %{conn: conn, token: token} do
      body =
        Jason.encode!(%{
          "templates" => [],
          "plans" => [],
          "padding" => String.duplicate("a", 1_000_100)
        })

      {413, _headers, response} =
        assert_error_sent 413, fn ->
          conn
          |> authed(token)
          |> put_req_header("content-type", "application/json")
          |> put("/team/content", body)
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
