defmodule FretmonkWeb.DataExportLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup :register_and_sign_in

  @includes ~w(account exercises plans tempo_log sessions)

  test "renders the screen elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/export")

    for id <- ~w(data-export data-export-title data-export-back data-export-contents
                 data-export-exclusions data-export-excludes-recordings data-export-form
                 data-export-submit data-export-status data-export-busy data-export-error
                 data-export-retry data-export-offline) do
      assert has_element?(view, "##{id}")
    end

    for key <- @includes, do: assert(has_element?(view, "#data-export-includes-#{key}"))
    assert has_element?(view, "#data-export-form[phx-hook='DataExport'][method='post']")
    assert has_element?(view, "#data-export-form[data-signin-url]")
    assert has_element?(view, "#data-export-form input[name='_csrf_token']")
    assert has_element?(view, "#data-export-back[href='/plan']")
  end

  test "has the only h1 and opening the screen exports nothing", %{conn: conn} do
    html = conn |> get(~p"/account/export") |> html_response(200)
    document = LazyHTML.from_document(html)

    assert document |> LazyHTML.query("h1") |> Enum.count() == 1
    refute html =~ "format_version"
  end

  test "texts follow the account language", %{conn: conn, user: user} do
    pt = conn |> get(~p"/account/export") |> html_response(200)
    assert pt =~ "Exportar meus dados"

    {:ok, _} =
      Fretmonk.Accounts.update_locale(Fretmonk.ExercisesFixtures.scope_fixture(user), "en-US")

    en = conn |> get(~p"/account/export") |> html_response(200)
    assert en =~ "Export my data"
  end

  test "the account menu links to the screen", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/export")
    assert has_element?(view, "#account-export-link[href='/account/export']")
  end

  test "signed-out visitors are sent to sign in and back" do
    conn = Phoenix.ConnTest.build_conn()
    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/account/export")
    assert to == "/sign-in?return_to=%2Faccount%2Fexport"
  end
end
