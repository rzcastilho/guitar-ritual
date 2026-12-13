defmodule FretmonkWeb.TeamModerationControllerTest do
  use FretmonkWeb.ConnCase, async: true

  import Ecto.Query
  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.ModerationFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures, only: [template_fixture: 1]

  alias Fretmonk.Moderation.Record
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Repo

  setup %{conn: conn} do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    {identity, token} = team_identity_fixture(%{label: "Ana (moderation)"})
    publication = publication_fixture(scope_fixture(user_fixture()))
    %{conn: conn, identity: identity, token: token, publication: publication}
  end

  defp authed(conn, token) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("accept", "application/json")
  end

  defp records, do: Repo.all(from(r in Record, order_by: r.id))

  describe "POST /team/publications/:id/withdraw" do
    test "withdraws, answers after commit and records once", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx

      conn = conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{})
      body = json_response(conn, 200)

      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/json"

      assert %{
               "publication" => %{"id" => ^id, "state" => "withdrawn_by_team"},
               "outcome" => "changed",
               "prior_state" => "published",
               "record_id" => record_id
             } = body

      assert Repo.get!(Publication, id).status == :withdrawn_by_team
      assert [%{id: ^record_id, outcome: :changed}] = records()
    end

    test "a repeat is no_change", %{conn: conn, token: token, publication: %{id: id}} do
      conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{})

      body =
        conn
        |> authed(token)
        |> post("/team/publications/#{id}/withdraw", %{"reason" => "again"})
        |> json_response(200)

      assert %{"outcome" => "no_change", "prior_state" => "withdrawn_by_team"} = body
      assert body["publication"]["state"] == "withdrawn_by_team"
      assert [_, %{outcome: :no_change, reason: "again"}] = records()
    end

    test "404 for an unknown id, recorded", %{conn: conn, token: token} do
      id = Ecto.UUID.generate()

      conn = conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{})

      assert json_response(conn, 404) == %{"error" => "publication_not_found"}
      assert get_resp_header(conn, "cache-control") == ["no-store"]

      assert [%{outcome: :refused, refusal: :publication_not_found, publication_id: ^id}] =
               records()
    end

    test "422 for an invalid reason, recorded and without a transition", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx

      long =
        conn
        |> authed(token)
        |> post("/team/publications/#{id}/withdraw", %{"reason" => String.duplicate("x", 501)})

      assert %{
               "errors" => [%{"field" => "reason", "code" => "reason_too_long", "message" => msg}]
             } =
               json_response(long, 422)

      refute msg =~ "xxx"

      bad =
        conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{"reason" => ["a"]})

      assert %{"errors" => [%{"code" => "reason_invalid"}]} = json_response(bad, 422)

      assert Repo.get!(Publication, id).status == :published
      assert [%{refusal: :invalid_input}, %{refusal: :invalid_input}] = records()
    end

    test "a ready-made plan key is not found", %{conn: conn, token: token} do
      conn = conn |> authed(token) |> post("/team/publications/chromatic-plan/withdraw", %{})
      assert json_response(conn, 404)
      assert [%{publication_id: nil, refusal: :publication_not_found}] = records()
    end

    test "401 is recorded anonymously", %{conn: conn, publication: %{id: id}} do
      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> post("/team/publications/#{id}/withdraw", %{})

      assert json_response(conn, 401) == %{"error" => "unauthorized"}

      assert [%{refusal: :missing_credential, team_identity_id: nil, publication_id: ^id}] =
               records()

      assert Repo.get!(Publication, id).status == :published
    end
  end

  describe "GET /team/moderation/records" do
    test "lists newest first with the contract fields and pages with a cursor", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx
      conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{"reason" => "why"})

      for _ <- 1..100,
          do:
            conn
            |> authed(token)
            |> post("/team/publications/#{Ecto.UUID.generate()}/withdraw", %{})

      conn1 = conn |> authed(token) |> get("/team/moderation/records")
      page1 = json_response(conn1, 200)
      assert get_resp_header(conn1, "cache-control") == ["no-store"]
      assert length(page1["records"]) == 100
      assert is_binary(page1["next_cursor"])

      page2 =
        conn
        |> authed(token)
        |> get("/team/moderation/records", %{"cursor" => page1["next_cursor"]})
        |> json_response(200)

      assert [
               %{
                 "id" => _,
                 "occurred_at" => at,
                 "action" => "withdraw",
                 "outcome" => "changed",
                 "refusal" => nil,
                 "identity_label" => "Ana (moderation)",
                 "publication_id" => ^id,
                 "prior_state" => "published",
                 "resulting_state" => "withdrawn_by_team",
                 "reason" => "why"
               }
             ] = page2["records"]

      assert at =~ ~r/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z$/
      assert page2["next_cursor"] == nil
    end

    test "filters by publication and refuses bad parameters", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx
      conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{})
      conn |> authed(token) |> post("/team/publications/#{Ecto.UUID.generate()}/withdraw", %{})

      body =
        conn
        |> authed(token)
        |> get("/team/moderation/records", %{"publication_id" => id})
        |> json_response(200)

      assert [%{"publication_id" => ^id}] = body["records"]

      bad =
        conn
        |> authed(token)
        |> get("/team/moderation/records", %{"publication_id" => "x", "cursor" => "!"})

      assert %{"errors" => [%{"code" => "publication_id_invalid"}, %{"code" => "cursor_invalid"}]} =
               json_response(bad, 422)
    end

    test "a successful read writes nothing; a 401 writes a refused read_records", %{
      conn: conn,
      token: token
    } do
      conn |> authed(token) |> get("/team/moderation/records") |> json_response(200)
      assert records() == []

      conn
      |> put_req_header("accept", "application/json")
      |> get("/team/moderation/records")
      |> json_response(401)

      assert [%{action: :read_records, outcome: :refused, refusal: :missing_credential}] =
               records()
    end
  end

  describe "refused credentials (US4)" do
    setup %{identity: identity, token: token} do
      expired =
        Fretmonk.TemplatesFixtures.team_identity_fixture(
          token: "grt_expired",
          expires_at: ~U[2020-01-01 00:00:00.000000Z]
        )

      assert expired.id

      {revoked, revoked_token} = team_identity_fixture(%{label: "Revoked (moderation)"})
      :ok = Fretmonk.Templates.revoke_identity(revoked.id)

      %{
        identity: identity,
        token: token,
        revoked_token: revoked_token,
        credentials: [
          {nil, :missing_credential},
          {"Basic abc", :missing_credential},
          {"Bearer nope", :missing_credential},
          {"Bearer grt_unknown", :invalid_credential},
          {"Bearer grt_expired", :invalid_credential},
          {"Bearer " <> revoked_token, :revoked_credential}
        ]
      }
    end

    defp with_credential(conn, nil), do: put_req_header(conn, "accept", "application/json")

    defp with_credential(conn, header),
      do:
        conn
        |> put_req_header("accept", "application/json")
        |> put_req_header("authorization", header)

    defp call_route(conn, :reports, id), do: get(conn, "/team/publications/#{id}/reports")
    defp call_route(conn, :withdraw, id), do: post(conn, "/team/publications/#{id}/withdraw", %{})
    defp call_route(conn, :restore, id), do: post(conn, "/team/publications/#{id}/restore", %{})

    defp call_route(conn, :records, id),
      do: get(conn, "/team/moderation/records", %{"publication_id" => id})

    @routes [
      reports: :read_reports,
      withdraw: :withdraw,
      restore: :restore,
      records: :read_records
    ]

    test "every route answers the same 401 and records one anonymous refusal per call", ctx do
      %{conn: conn, publication: %{id: id}, credentials: credentials} = ctx

      for {route, action} <- @routes, {header, kind} <- credentials do
        before = length(records())
        c = conn |> with_credential(header) |> call_route(route, id)

        assert json_response(c, 401) == %{"error" => "unauthorized"}
        assert get_resp_header(c, "cache-control") == ["no-store"]
        assert length(records()) == before + 1

        record = List.last(records())
        assert record.action == action
        assert record.outcome == :refused
        assert record.refusal == kind
        assert record.team_identity_id == nil
        assert record.identity_label == nil
        assert record.publication_id == id
        assert record.reason == nil
      end

      assert Repo.get!(Publication, id).status == :published
    end

    test "a session cookie alone is a missing credential", %{conn: conn, publication: %{id: id}} do
      conn =
        conn
        |> log_in_user(user_fixture())
        |> put_req_header("accept", "application/json")
        |> post("/team/publications/#{id}/withdraw", %{})

      assert json_response(conn, 401) == %{"error" => "unauthorized"}
      assert [%{refusal: :missing_credential, team_identity_id: nil}] = records()
      assert Repo.get!(Publication, id).status == :published
    end

    test "the target is stored only when it is a UUID and no token bytes are stored", ctx do
      %{conn: conn, revoked_token: revoked_token} = ctx

      conn
      |> with_credential("Bearer " <> revoked_token)
      |> post("/team/publications/chromatic-plan/withdraw", %{})
      |> json_response(401)

      conn
      |> with_credential("Bearer " <> revoked_token)
      |> get("/team/moderation/records", %{"publication_id" => "not-a-uuid"})
      |> json_response(401)

      assert [%{publication_id: nil}, %{publication_id: nil}] = rows = records()

      dump = inspect(rows, limit: :infinity)
      refute dump =~ revoked_token
      refute dump =~ "grt_"
    end

    test "a malformed JSON body is 400 and writes no record", %{conn: conn, token: token} do
      {400, _headers, _body} =
        assert_error_sent 400, fn ->
          conn
          |> authed(token)
          |> put_req_header("content-type", "application/json")
          |> post("/team/publications/#{Ecto.UUID.generate()}/withdraw", "{not json")
        end

      assert records() == []
    end

    test "revocation keeps earlier records readable and leaves other identities working", ctx do
      %{conn: conn, identity: identity, token: token, publication: %{id: id}} = ctx

      conn
      |> authed(token)
      |> post("/team/publications/#{id}/withdraw", %{})
      |> json_response(200)

      {_other, other_token} = team_identity_fixture(%{label: "Bruno (moderation)"})

      :ok = Fretmonk.Templates.revoke_identity(identity.id)

      conn |> authed(token) |> get("/team/moderation/records") |> json_response(401)

      body = conn |> authed(other_token) |> get("/team/moderation/records") |> json_response(200)

      assert [
               %{"refusal" => "revoked_credential", "identity_label" => nil},
               %{"outcome" => "changed", "identity_label" => "Ana (moderation)"}
             ] = body["records"]
    end

    test "a team token gives no access on /plan and does not sign anyone in", ctx do
      %{conn: conn, token: token} = ctx
      conn = put_req_header(conn, "authorization", "Bearer " <> token)

      assert redirected_to(get(conn, "/plan")) =~ "/sign-in"
      assert records() == []
    end
  end

  describe "POST /team/publications/:id/restore" do
    test "restores a team withdrawal and records it", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx
      conn |> authed(token) |> post("/team/publications/#{id}/withdraw", %{})

      body =
        conn
        |> authed(token)
        |> post("/team/publications/#{id}/restore", %{"reason" => "by mistake"})
        |> json_response(200)

      assert %{
               "publication" => %{"id" => ^id, "state" => "published"},
               "outcome" => "changed",
               "prior_state" => "withdrawn_by_team",
               "record_id" => record_id
             } = body

      assert Repo.get!(Publication, id).status == :published
      assert %{id: ^record_id, action: :restore, reason: "by mistake"} = List.last(records())
    end

    test "answers no_change when not withdrawn by the team", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx

      body =
        conn
        |> authed(token)
        |> post("/team/publications/#{id}/restore", %{})
        |> json_response(200)

      assert %{"outcome" => "no_change", "prior_state" => "published"} = body
      assert [%{action: :restore, outcome: :no_change}] = records()
    end

    test "404 and 422 are recorded", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx

      assert %{"error" => "publication_not_found"} =
               conn
               |> authed(token)
               |> post("/team/publications/#{Ecto.UUID.generate()}/restore", %{})
               |> json_response(404)

      assert %{"errors" => [%{"code" => "reason_too_long"}]} =
               conn
               |> authed(token)
               |> post("/team/publications/#{id}/restore", %{
                 "reason" => String.duplicate("a", 501)
               })
               |> json_response(422)

      assert [
               %{action: :restore, refusal: :publication_not_found},
               %{action: :restore, refusal: :invalid_input}
             ] = records()
    end
  end

  describe "GET /team/publications/:id/reports" do
    test "returns the reports without emails, escaped, and records the read", ctx do
      %{conn: conn, token: token, publication: %{id: id}} = ctx
      reporter = user_fixture()

      Fretmonk.ReportsFixtures.report_fixture(reporter, ctx.publication,
        comment: "Copied from <b>my</b> course",
        reason: :copyright
      )

      conn = conn |> authed(token) |> get("/team/publications/#{id}/reports")
      raw = response(conn, 200)
      body = Jason.decode!(raw)

      assert get_resp_header(conn, "cache-control") == ["no-store"]
      refute raw =~ reporter.email
      assert raw =~ ~s("comment":"Copied from <b>my</b> course")

      assert %{
               "publication" => %{
                 "id" => ^id,
                 "state" => "published",
                 "author" => %{"account_id" => _}
               },
               "reports" => [
                 %{
                   "reason" => "copyright",
                   "reason_label" => "Copyright infringement",
                   "comment" => "Copied from <b>my</b> course",
                   "forwarded" => false,
                   "submitted_at" => at
                 }
               ],
               "record_id" => record_id
             } = body

      assert at =~ ~r/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z$/
      assert [%{id: ^record_id, action: :read_reports, outcome: :no_change}] = records()
    end

    test "404 for an unknown publication is recorded", %{conn: conn, token: token} do
      id = Ecto.UUID.generate()

      assert %{"error" => "publication_not_found"} =
               conn
               |> authed(token)
               |> get("/team/publications/#{id}/reports")
               |> json_response(404)

      assert [%{action: :read_reports, refusal: :publication_not_found, publication_id: ^id}] =
               records()
    end
  end
end
