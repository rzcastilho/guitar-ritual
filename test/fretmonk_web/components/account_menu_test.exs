defmodule FretmonkWeb.AccountMenuTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.AccountsFixtures
  import Fretmonk.TrialFixtures
  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing.{Sales, Trial}
  alias Fretmonk.Repo
  alias FretmonkWeb.AccountMenu

  @day 86_400

  setup do
    Sales.put(true, "test")
    :ok
  end

  defp menu(user, locale) do
    scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

    Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
      html = render_component(&AccountMenu.account_menu/1, current_scope: scope)
      LazyHTML.from_fragment(html)
    end)
  end

  defp text_of(doc, selector),
    do: doc |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim()

  defp present?(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count() > 0

  defp trial_started(user, days_ago, state \\ :running) do
    Repo.delete_all(Trial)

    trial_fixture(user,
      state: state,
      starts_at: DateTime.add(DateTime.utc_now(:second), -days_ago * @day, :second)
    )
  end

  test "a running trial shows the trial line and replaces the Pro link" do
    user = user_fixture()
    trial_started(user, 0)
    doc = menu(user, "en")

    assert present?(doc, "#account-menu-trial[href='/account/pro']")
    assert text_of(doc, "#account-menu-trial") =~ "14 days left"
    refute present?(doc, "#account-menu-pro")
    refute present?(doc, "#account-menu-trial-end")
  end

  test "the count goes down with the days" do
    user = user_fixture()
    trial_started(user, 5)
    assert text_of(menu(user, "en"), "#account-menu-trial") =~ "9 days left"
  end

  test "the end date shows only in the last three days, and the singular at one day" do
    user = user_fixture()
    trial_started(user, 13)
    doc = menu(user, "en")

    assert text_of(doc, "#account-menu-trial") =~ "1 day left"
    assert present?(doc, "#account-menu-trial-end")
  end

  test "the line follows the language" do
    user = user_fixture()
    trial_started(user, 0)
    doc = menu(user, "pt_BR")

    assert text_of(doc, "#account-menu-trial") =~ "14 dias restantes"
  end

  test "no trial line when sales are closed or the trial is not running" do
    user = user_fixture()
    trial_started(user, 0)
    Sales.put(false, "test")
    refute present?(menu(user, "en"), "#account-menu-trial")

    Sales.put(true, "test")
    trial_started(user, 15, :ended)
    doc = menu(user, "en")
    refute present?(doc, "#account-menu-trial")
    assert present?(doc, "#account-menu-pro")
  end
end
