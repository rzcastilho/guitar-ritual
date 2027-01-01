defmodule FretmonkWeb.AccountDeleteControllerTest do
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query

  alias Fretmonk.Accounts.User
  alias Fretmonk.AccountsFixtures
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Repo

  setup :register_and_sign_in

  # ConnTest skips CSRF by default; the endpoint under test enforces it.
  setup %{conn: conn} do
    conn =
      conn
      |> put_private(:plug_skip_csrf_protection, false)
      |> put_session("_csrf_token", Plug.CSRFProtection.dump_state())
      |> put_req_header("x-csrf-token", Plug.CSRFProtection.get_csrf_token())
      |> put_req_header("accept", "application/json")

    {:ok, conn: conn}
  end

  defp owned_counts(user, plan_ids) do
    count = fn query -> Repo.aggregate(query, :count) end

    %{
      plans: count.(from p in Fretmonk.Plans.Plan, where: p.id in ^plan_ids),
      exercises: count.(from e in Fretmonk.Exercises.Exercise, where: e.user_id == ^user.id),
      tempo: count.(from t in Fretmonk.Practice.TempoEntry, where: t.user_id == ^user.id),
      sessions: count.(from c in Fretmonk.Practice.CompletedSession, where: c.user_id == ^user.id)
    }
  end

  defp exists?(user), do: Repo.exists?(from u in User, where: u.id == ^user.id)

  test "the right word erases the account, clears the session and carries the language",
       %{conn: conn, user: user} do
    conn = post(conn, ~p"/account/delete", %{"confirmation" => "excluir"})

    assert %{"status" => "deleted", "redirect" => "/sign-in?deleted=" <> _} =
             json_response(conn, 200)

    assert ["no-store"] = get_resp_header(conn, "cache-control")
    refute exists?(user)
    assert get_session(conn, "phoenix_flash") == nil
    assert get_session(conn, :user_token) == nil
  end

  test "only the tab that deleted shows the notice, whichever opens sign-in first", %{conn: conn} do
    conn = post(conn, ~p"/account/delete", %{"confirmation" => "EXCLUIR"})
    %{"redirect" => redirect} = json_response(conn, 200)

    # Another tab of the same browser shares the session cookie but not the address.
    other = conn |> recycle() |> put_req_header("accept", "text/html") |> get(~p"/sign-in")
    refute html_response(other, 200) =~ "notice-account-deleted"

    own = other |> recycle() |> put_req_header("accept", "text/html") |> get(redirect)
    assert html_response(own, 200) =~ "notice-account-deleted"
  end

  describe "ownership" do
    test "signed out is 401 with no flash" do
      conn =
        Phoenix.ConnTest.build_conn()
        |> Phoenix.ConnTest.init_test_session(%{})
        |> put_private(:plug_skip_csrf_protection, false)
        |> put_session("_csrf_token", Plug.CSRFProtection.dump_state())
        |> put_req_header("x-csrf-token", Plug.CSRFProtection.get_csrf_token())
        |> put_req_header("accept", "application/json")
        |> post(~p"/account/delete", %{"confirmation" => "EXCLUIR"})

      assert %{"status" => "unauthorized"} = json_response(conn, 401)
      assert get_session(conn, "phoenix_flash") == nil
    end

    test "a bad CSRF token is 403 and erases nothing", %{conn: conn, user: user} do
      conn = put_req_header(conn, "x-csrf-token", "bad")

      {403, _headers, _body} =
        assert_error_sent 403, fn ->
          post(conn, ~p"/account/delete", %{"confirmation" => "EXCLUIR"})
        end

      assert exists?(user)
    end

    test "an id or user_id parameter is ignored", %{conn: conn, user: user} do
      other = AccountsFixtures.user_fixture()

      conn =
        post(conn, ~p"/account/delete?user_id=#{other.id}", %{
          "confirmation" => "EXCLUIR",
          "id" => other.id,
          "user_id" => other.id
        })

      assert json_response(conn, 200)
      refute exists?(user)
      assert exists?(other)
    end

    test "a concurrent second call is 401 without the flash", %{conn: conn, user: user} do
      first = post(conn, ~p"/account/delete", %{"confirmation" => "EXCLUIR"})
      assert json_response(first, 200)

      # The same cookie again: the session row is gone with the account.
      second = post(conn, ~p"/account/delete", %{"confirmation" => "EXCLUIR"})
      assert %{"status" => "unauthorized"} = json_response(second, 401)
      assert get_session(second, "phoenix_flash") == nil
      refute exists?(user)
    end
  end

  describe "failure" do
    test "a failed deletion is 503, keeps the session and sets no flash; the retry is 200",
         %{conn: conn, user: user} do
      FaultInjection.fail_next!(:account_delete, user.id)

      failed = post(conn, ~p"/account/delete", %{"confirmation" => "EXCLUIR"})

      assert %{"status" => "failed"} = json_response(failed, 503)
      assert ["no-store"] = get_resp_header(failed, "cache-control")
      assert exists?(user)
      assert get_session(failed, "phoenix_flash") == nil
      assert get_session(failed, :user_token) != nil

      retry = post(conn, ~p"/account/delete", %{"confirmation" => "EXCLUIR"})
      assert %{"status" => "deleted"} = json_response(retry, 200)
      refute exists?(user)
    end
  end

  describe "confirmation" do
    for {label, params} <- [
          missing: %{},
          empty: %{"confirmation" => ""},
          wrong: %{"confirmation" => "nope"},
          whitespace_only: %{"confirmation" => "   "},
          partial: %{"confirmation" => "EXCLU"},
          other_language: %{"confirmation" => "DELETE"}
        ] do
      test "a #{label} word is 422 and erases nothing", %{conn: conn, user: user} do
        scope = Fretmonk.ExercisesFixtures.scope_fixture(user)
        data = Fretmonk.DataExportFixtures.full_account_fixture(scope)
        plan_ids = Enum.map(data.plans, & &1.id)
        before_counts = owned_counts(user, plan_ids)

        conn = post(conn, ~p"/account/delete", unquote(Macro.escape(params)))

        assert %{"status" => "confirmation_mismatch"} = json_response(conn, 422)
        assert exists?(user)
        assert get_session(conn, "phoenix_flash") == nil
        assert owned_counts(user, plan_ids) == before_counts
        assert before_counts.plans > 0
      end
    end
  end

  test "the deletion erases the trial with no trace and the wording stays", %{
    conn: conn,
    user: user
  } do
    Fretmonk.TrialFixtures.trial_fixture(user, state: :ended)

    conn = post(conn, ~p"/account/delete", %{"confirmation" => "excluir"})

    assert %{"status" => "deleted"} = json_response(conn, 200)
    refute exists?(user)
    refute Repo.exists?(from t in Fretmonk.Billing.Trial, where: t.user_id == ^user.id)
    assert Repo.aggregate(Fretmonk.Billing.Trial, :count) == 0
  end
end
