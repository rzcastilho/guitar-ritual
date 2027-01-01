defmodule FretmonkWeb.SalesClosedVisibilityTest do
  # Opens and closes sales, a singleton row, so it cannot run beside other tests.
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.AccountsFixtures
  import Fretmonk.LaunchHelpers
  import Fretmonk.TrialFixtures
  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing.{Launch, Sales, Trial}
  alias Fretmonk.Repo

  setup do
    Sales.put(false, "test")
    :ok
  end

  defp frame(user) do
    assigns = %{scope: %Scope{user: user, session_id: Ecto.UUID.generate()}}

    ~H"""
    <FretmonkWeb.Layouts.frame current_scope={@scope} current_destination={:exercises}>
      page
    </FretmonkWeb.Layouts.frame>
    """
    |> rendered_to_string()
    |> LazyHTML.from_fragment()
  end

  defp landing(conn) do
    conn |> get(~p"/") |> html_response(200) |> LazyHTML.from_document()
  end

  defp present?(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count() > 0

  defp announced_trial!(user) do
    Repo.delete_all(Trial)

    trial_fixture(user,
      origin: :at_opening,
      announced_at: DateTime.utc_now(:second),
      announcement_email_state: :sent
    )
  end

  test "never opened: no tiers on the landing page, no plans page, no trial for a new account",
       %{conn: conn} do
    refute present?(landing(conn), "#landing-tiers, #landing-trial-line, #landing-tier-free")
    assert_error_sent 404, fn -> get(conn, ~p"/account/pro") end

    user = user_fixture()
    assert Repo.get(Trial, user.id) == nil

    doc = frame(user)
    refute present?(doc, "#account-menu-trial, #account-menu-pro, #trial-announcement")
  end

  test "closed again after an opening: the menu line, the announcement and the plans page go",
       %{conn: conn} do
    user = user_fixture()
    assert {:opened, _} = open_sales_fixture()
    announced_trial!(user)

    doc = frame(user)
    assert present?(doc, "#account-menu-trial")
    assert present?(doc, "#trial-announcement")
    assert present?(landing(conn), "#landing-tiers")

    assert {:closed, %{trials_paused: 1}} = Launch.close(by: "Ana")

    doc = frame(user)
    refute present?(doc, "#account-menu-trial, #account-menu-pro, #trial-announcement")
    refute present?(landing(conn), "#landing-tiers, #landing-trial-line")
    assert_error_sent 404, fn -> get(conn, ~p"/account/pro") end
  end
end
