defmodule FretmonkWeb.DisplayNameLiveTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts.User
  alias Fretmonk.Repo

  setup %{conn: conn} do
    user = email_user_fixture("new@example.com", name: nil)
    %{conn: log_in_user(conn, user), user: user}
  end

  defp submit(view, name) do
    view |> form("#display-name-form", user: %{name: name}) |> render_submit()
  end

  test "renders the form and only the sign-out action", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/name")

    for id <- ~w(display-name-form display-name-input display-name-save sign-out) do
      assert has_element?(view, "##{id}")
    end

    refute has_element?(view, "#account-menu")
    refute has_element?(view, "#top-bar nav")
  end

  test "empty, too long and address-shaped names are refused and nothing is saved",
       %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/account/name")

    for name <- ["", String.duplicate("a", 61), "a@b.co"] do
      html = submit(view, name)
      assert html =~ ~s(id="display-name-error")
      assert view |> element("#display-name-error") |> render() =~ ~r/\S{3,}/
      assert has_element?(view, "#display-name-input[aria-invalid='true']")
      assert Repo.get!(User, user.id).name == nil
    end
  end

  test "validates while typing", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/name")

    view |> form("#display-name-form", user: %{name: "a@b.co"}) |> render_change()
    assert has_element?(view, "#display-name-input[aria-invalid='true']")

    view |> form("#display-name-form", user: %{name: "Ana"}) |> render_change()
    refute has_element?(view, "#display-name-input[aria-invalid='true']")
  end

  test "a valid name is saved and the account goes to the Plan", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/account/name")

    submit(view, "  Ana Maria ")
    assert_redirect(view, "/plan")
    assert Repo.get!(User, user.id).name == "Ana Maria"
  end

  test "the sanitized return_to is the destination", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/name?return_to=%2Fplan%2Fweek")
    submit(view, "Ana")
    assert_redirect(view, "/plan/week")
  end

  test "an unsafe return_to falls back to the Plan", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/name?#{[return_to: "https://evil.example/"]}")
    submit(view, "Ana")
    assert_redirect(view, "/plan")
  end

  test "an account whose name is not pending is sent on", %{conn: _pending} do
    named = email_user_fixture("named@example.com", name: "Ana")
    conn = log_in_user(Phoenix.ConnTest.build_conn(), named)

    assert {:error, {:live_redirect, %{to: "/plan/week"}}} =
             live(conn, ~p"/account/name?return_to=%2Fplan%2Fweek")

    assert {:error, {:live_redirect, %{to: "/plan"}}} = live(conn, ~p"/account/name")
  end

  test "the name is escaped wherever it is shown", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/account/name")
    submit(view, "<b>Ana</b>")
    assert Repo.get!(User, user.id).name == "<b>Ana</b>"

    html = Fretmonk.Accounts.display_name(Repo.get!(User, user.id))
    assert html == "<b>Ana</b>"

    signed = log_in_user(Phoenix.ConnTest.build_conn(), Repo.get!(User, user.id))
    {:ok, _plan, plan_html} = live(signed, ~p"/plan")
    refute plan_html =~ "<b>Ana</b>"
  end
end
