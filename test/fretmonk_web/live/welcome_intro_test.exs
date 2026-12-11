defmodule FretmonkWeb.WelcomeIntroTest do
  @moduledoc "First-sign-in welcome (026): shown once per account, on whichever page comes first."
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Fretmonk.Repo

  setup %{conn: conn} do
    user = user_fixture()
    %{conn: log_in_user(conn, user), user: user}
  end

  test "a new account sees the welcome over the page, with Skip and the page underneath", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/plan")

    assert has_element?(view, "#main > #welcome-intro[phx-hook=WelcomeIntro][phx-update=ignore]")
    assert has_element?(view, "#welcome-intro #welcome-intro-stage")
    assert has_element?(view, "#welcome-intro button#welcome-intro-skip[type=button]")
    assert has_element?(view, "#plan-heading")
    refute has_element?(view, "#top-bar #welcome-intro")
  end

  test "it is shown on whichever signed-in page comes first", %{conn: conn} do
    for path <- ["/plans", "/practice", "/exercises"] do
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#welcome-intro"), "no welcome on #{path}"
    end
  end

  test "welcome:seen records it, and later pages do not show it again", %{
    conn: conn,
    user: user
  } do
    {:ok, view, _html} = live(conn, "/plan")

    render_hook(view, "welcome:seen", %{})
    assert_reply(view, %{ok: true})
    assert Repo.reload!(user).welcomed_at

    {:ok, again, _html} = live(conn, "/plans")
    refute has_element?(again, "#welcome-intro")
  end

  test "an account already welcomed never sees it", %{conn: conn, user: user} do
    user |> Ecto.Changeset.change(welcomed_at: ~U[2026-12-01 00:00:00Z]) |> Repo.update!()

    {:ok, view, _html} = live(conn, "/plan")
    refute has_element?(view, "#welcome-intro")
  end
end
