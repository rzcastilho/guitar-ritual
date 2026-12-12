defmodule FretmonkWeb.AccountDeleteLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup :register_and_sign_in

  @ids ~w(account-delete account-delete-header account-delete-back account-delete-title
          account-delete-subtitle account-delete-erased account-delete-erased-heading
          account-delete-export account-delete-export-link account-delete-recordings
          account-delete-form account-delete-confirmation-label account-delete-confirmation
          account-delete-confirmation-hint account-delete-cancel account-delete-submit
          account-delete-status account-delete-busy account-delete-error account-delete-retry
          account-delete-offline)
  @erased ~w(exercises plans blocks tempo_log sessions publications)

  test "renders the screen elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/delete")

    for id <- @ids, do: assert(has_element?(view, "##{id}"), "missing ##{id}")
    for key <- @erased, do: assert(has_element?(view, "#account-delete-erases-#{key}"))

    assert has_element?(view, "#account-delete-form[phx-hook='AccountDelete'][method='post']")
    assert has_element?(view, "#account-delete-form[action='/account/delete']")
    assert has_element?(view, "#account-delete-form input[name='_csrf_token']")
    assert has_element?(view, "#account-delete-back[href='/plan']")
    assert has_element?(view, "#account-delete-cancel[href='/plan']")
    assert has_element?(view, "#account-delete-export-link[href='/account/export']")
    assert has_element?(view, "#account-delete-confirmation[autocomplete='off']")
  end

  test "has the only h1, a disabled submit and no accent-filled button", %{conn: conn} do
    html = conn |> get(~p"/account/delete") |> html_response(200)
    document = LazyHTML.from_document(html)

    assert document |> LazyHTML.query("h1") |> Enum.count() == 1
    assert document |> LazyHTML.query("#account-delete-submit[disabled]") |> Enum.count() == 1
    assert document |> LazyHTML.query("#account-delete-erased-heading") |> Enum.count() == 1

    refute document |> LazyHTML.query("#account-delete .primary-button") |> Enum.count() > 0
    refute document |> LazyHTML.query("#account-delete-submit.danger-button") |> Enum.count() > 0
  end

  test "the word follows the account language", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/account/delete")
    assert has_element?(view, "#account-delete-form[data-confirm-word='EXCLUIR']")
    assert has_element?(view, "#account-delete-confirmation-label", "EXCLUIR")

    {:ok, _} =
      Fretmonk.Accounts.update_locale(Fretmonk.ExercisesFixtures.scope_fixture(user), "en-US")

    {:ok, view, _html} = live(conn, ~p"/account/delete")
    assert has_element?(view, "#account-delete-form[data-confirm-word='DELETE']")
    assert has_element?(view, "#account-delete-confirmation-label", "DELETE")
  end

  test "the account menu entry sits between export and sign out", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/delete")
    assert has_element?(view, "#account-delete-link[href='/account/delete']")

    html = view |> element("#account-menu-panel") |> render()

    positions =
      for id <- ~w(account-export-link account-delete-link sign-out),
          do: :binary.match(html, ~s(id="#{id}")) |> elem(0)

    assert positions == Enum.sort(positions)
  end

  test "signed-out visitors are sent to sign in and back" do
    conn = Phoenix.ConnTest.build_conn()
    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/account/delete")
    assert to == "/sign-in?return_to=%2Faccount%2Fdelete"
  end

  test "opening the screen erases nothing", %{conn: conn, user: user} do
    {:ok, _view, _html} = live(conn, ~p"/account/delete")
    assert Fretmonk.Repo.get(Fretmonk.Accounts.User, user.id)
  end
end
