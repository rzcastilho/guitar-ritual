defmodule FretmonkWeb.TrialAnnouncementControllerTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.AccountsFixtures
  import Fretmonk.TrialFixtures

  alias Fretmonk.Billing.{Sales, Trial, Trials}
  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Repo

  @path "/account/trial-announcement/dismiss"

  setup do
    Sales.put(true, "test")
    user = user_fixture()
    Repo.delete_all(Trial)

    trial_fixture(user,
      origin: :at_opening,
      announced_at: DateTime.utc_now(:second),
      announcement_email_state: :pending
    )

    %{user: user, scope: %Scope{user: user, session_id: Ecto.UUID.generate()}}
  end

  defp signed_in(conn, user), do: log_in_user(conn, user)

  test "dismissing stores the instant once and goes back to a local path", %{
    conn: conn,
    user: user,
    scope: scope
  } do
    assert %{ends_at: %DateTime{}} = Trials.announcement(scope)

    conn = conn |> signed_in(user) |> post(@path, %{"return_to" => "/exercises"})
    assert redirected_to(conn) == "/exercises"

    first = Repo.get!(Trial, user.id).notice_dismissed_at
    assert %DateTime{} = first
    assert Trials.announcement(scope) == nil

    # Again: the same answer, the first instant stays.
    conn = build_conn() |> signed_in(user) |> post(@path, %{})
    assert redirected_to(conn) == "/"
    assert Repo.get!(Trial, user.id).notice_dismissed_at == first
  end

  test "an outside address is never followed", %{user: user} do
    for bad <- ["https://evil.example/x", "//evil.example", "javascript:alert(1)"] do
      conn = build_conn() |> signed_in(user) |> post(@path, %{"return_to" => bad})
      assert redirected_to(conn) == "/"
    end
  end

  test "goes back to the page it was posted from", %{conn: conn, user: user} do
    conn =
      conn
      |> signed_in(user)
      |> put_req_header("referer", "http://www.example.com/account/pro?x=1")
      |> post(@path, %{})

    assert redirected_to(conn) == "/account/pro?x=1"

    conn =
      build_conn()
      |> signed_in(user)
      |> put_req_header("referer", "https://evil.example/account/pro")
      |> post(@path, %{})

    assert redirected_to(conn) == "/"
  end

  test "signed out goes to sign-in and changes nothing", %{conn: conn, user: user} do
    conn = post(conn, @path, %{})
    assert redirected_to(conn) =~ "/sign-in"
    assert is_nil(Repo.get!(Trial, user.id).notice_dismissed_at)
  end
end
