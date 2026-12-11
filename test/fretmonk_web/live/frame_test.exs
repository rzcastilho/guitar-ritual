defmodule FretmonkWeb.FrameTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  @paths ["/plan", "/practice", "/exercises", "/gallery", "/progress"]

  setup :register_and_sign_in

  test "menu has exactly five links in order", %{conn: conn} do
    {:ok, view, _} = live(conn, "/plan")

    hrefs =
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#main-nav a")
      |> LazyHTML.attribute("href")

    assert hrefs == @paths
    assert has_element?(view, "#top-bar #main-nav")
    assert has_element?(view, "#account-menu")
  end

  test "the lockup links to the plan on every internal screen", %{conn: conn} do
    for path <- @paths do
      {:ok, view, _} = live(conn, path)
      assert has_element?(view, ~s(#top-bar a#brand-lockup[href="/plan"]))
      assert has_element?(view, "main#main.page-main")
    end
  end

  test "nav items have ids nav-plan, nav-practice and nav-exercises", %{conn: conn} do
    {:ok, view, _} = live(conn, "/plan")

    for id <- ~w(plan practice exercises) do
      assert has_element?(view, "#main-nav a#nav-#{id}.nav-item")
    end
  end

  test "the exercise editor marks Exercises as current", %{conn: conn} do
    {:ok, view, _} = live(conn, "/exercises/new")

    assert has_element?(view, "#nav-exercises[aria-current=page].nav-item-current")
    refute has_element?(view, "#nav-plan[aria-current]")
    refute has_element?(view, "#nav-practice[aria-current]")
  end

  test "the progress screen marks Progress as current", %{conn: conn} do
    {:ok, view, _} = live(conn, "/progress")

    assert has_element?(view, "#nav-progress[aria-current=page].nav-item-current")
    refute has_element?(view, "#nav-gallery[aria-current]")
  end

  test "the public layout has a text lockup and no navigation", %{conn: _} do
    html = build_conn() |> get("/terms") |> html_response(200)
    doc = LazyHTML.from_document(html)

    assert doc |> LazyHTML.query("span#brand-lockup") |> Enum.count() == 1
    assert doc |> LazyHTML.query("a#brand-lockup") |> Enum.count() == 0
    assert doc |> LazyHTML.query("#main-nav, #account-menu") |> Enum.count() == 0
  end

  test "only the current item has aria-current, per destination", %{conn: conn} do
    for path <- @paths do
      {:ok, view, _} = live(conn, path)
      assert has_element?(view, "#main-nav a[aria-current='page'][href='#{path}']")

      assert render(view)
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#main-nav [aria-current]")
             |> Enum.count() == 1

      assert has_element?(view, "main h1")
    end
  end

  test "live navigation moves the highlight", %{conn: conn} do
    {:ok, view, _} = live(conn, "/plan")

    {:ok, view, _} =
      view |> element("#main-nav a[href='/practice']") |> render_click() |> follow_redirect(conn)

    assert has_element?(view, "#main-nav a[aria-current='page'][href='/practice']")
    refute has_element?(view, "#main-nav a[aria-current='page'][href='/plan']")
  end

  test "the plan lives in its own live session: entering and leaving are document navigations",
       %{conn: conn} do
    {:ok, view, _} = live(conn, "/practice")

    # The test client reports the link as a live redirect; the router has no live session
    # shared with `/plan`, so the browser falls back to a full page load.
    assert {:error, {:live_redirect, %{to: "/plan"}}} =
             view |> element("#main-nav a[href='/plan']") |> render_click()

    {:ok, plan, _} = live(conn, "/plan")

    assert {:error, {:live_redirect, %{to: "/exercises"}}} =
             plan |> element("#main-nav a[href='/exercises']") |> render_click()

    sessions =
      for %{path: path, metadata: %{phoenix_live_view: {_, _, _, %{name: name}}}} <-
            FretmonkWeb.Router.__routes__(),
          path in ["/plan", "/practice"],
          into: %{},
          do: {path, name}

    assert sessions == %{"/plan" => :plan, "/practice" => :frame}
  end

  test "skip link comes first and titles are distinct", %{conn: conn} do
    titles =
      for path <- @paths do
        html = conn |> get(path) |> html_response(200)
        doc = LazyHTML.from_document(html)

        assert doc |> LazyHTML.query("a") |> Enum.at(0) |> LazyHTML.attribute("class") == [
                 "skip-link"
               ]

        doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.trim()
      end

    assert titles |> Enum.uniq() |> length() == length(@paths)
  end
end
