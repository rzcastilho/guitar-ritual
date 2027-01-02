defmodule FretmonkWeb.LayoutsTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.AccountsFixtures
  import Fretmonk.TrialFixtures
  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing.{Sales, Trial}
  alias Fretmonk.Repo

  setup do
    Sales.put(true, "test")
    :ok
  end

  defp frame(user, destination \\ :exercises, locale \\ "en") do
    assigns = %{
      scope: %Scope{user: user, session_id: Ecto.UUID.generate()},
      destination: destination
    }

    Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
      ~H"""
      <FretmonkWeb.Layouts.frame current_scope={@scope} current_destination={@destination}>
        page
      </FretmonkWeb.Layouts.frame>
      """
      |> rendered_to_string()
      |> LazyHTML.from_fragment()
    end)
  end

  defp present?(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count() > 0

  defp announced!(user, attrs \\ []) do
    Repo.delete_all(Trial)

    trial_fixture(
      user,
      [
        origin: :at_opening,
        announced_at: DateTime.utc_now(:second),
        announcement_email_state: :pending
      ] ++
        attrs
    )
  end

  test "shown above the page while open, announced, running and not dismissed" do
    user = user_fixture(%{locale: "en-US"})
    trial = announced!(user)
    doc = frame(user)

    assert present?(doc, "#trial-announcement[role='status']")
    assert present?(doc, "#trial-announcement-plans[href='/account/pro']")

    assert present?(
             doc,
             "form#trial-announcement-dismiss[action='/account/trial-announcement/dismiss']"
           )

    assert present?(doc, "#trial-announcement-dismiss-button")

    text = doc |> LazyHTML.query("#trial-announcement-trial") |> LazyHTML.text()
    assert text =~ Calendar.strftime(trial.ends_at, "%B")
  end

  test "in the account's language" do
    user = user_fixture(%{locale: "pt-BR"})
    announced!(user)

    text =
      frame(user, :exercises, "pt_BR") |> LazyHTML.query("#trial-announcement") |> LazyHTML.text()

    assert text =~ "Ver os planos"
  end

  test "shown even when the email failed" do
    user = user_fixture()
    announced!(user, announcement_email_state: :failed)
    assert present?(frame(user), "#trial-announcement")
  end

  test "not shown for a new account: its trial was never announced" do
    user = user_fixture()
    Repo.delete_all(Trial)
    trial_fixture(user, origin: :at_sign_up)
    refute present?(frame(user), "#trial-announcement")
  end

  test "not shown once dismissed, when sales are closed or when the trial is not running" do
    user = user_fixture()

    announced!(user, notice_dismissed_at: DateTime.utc_now(:second))
    refute present?(frame(user), "#trial-announcement")

    announced!(user, notice_dismissed_at: nil, state: :ended)
    refute present?(frame(user), "#trial-announcement")

    announced!(user)
    Sales.put(false, "test")
    refute present?(frame(user), "#trial-announcement")
  end

  test "never in the practice area" do
    user = user_fixture()
    announced!(user)
    refute present?(frame(user, :practice), "#trial-announcement")
  end
end
