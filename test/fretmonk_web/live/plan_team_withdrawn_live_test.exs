defmodule FretmonkWeb.PlanTeamWithdrawnLiveTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.ModerationFixtures

  alias Fretmonk.PlansFixtures

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  # A plan whose publication the team has withdrawn with a reason the author must never see.
  defp withdrawn_plan(scope, reason \\ "Hidden moderation reason") do
    plan = publishable_plan_fixture(scope)
    publication = publication_fixture(scope, plan)
    {identity, _token} = team_identity_fixture(%{label: "Hidden Moderator"})

    {:ok, _} = Fretmonk.Moderation.withdraw(identity, publication.id, %{"reason" => reason})
    {plan, publication}
  end

  defp add_block(scope, plan) do
    PlansFixtures.change(
      scope,
      "add",
      %{
        "block_id" => Ecto.UUID.generate(),
        "exercise_id" => exercise_fixture(scope).id,
        "day" => 3
      },
      plan
    )
  end

  @published_only ~w(plan-published plan-unpublished-changes plan-published-link
                     plan-update-publication plan-withdraw)

  test "shows the notice and no publication action before a counted change", %{
    conn: conn,
    scope: scope
  } do
    {plan, _} = withdrawn_plan(scope)
    {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

    assert has_element?(view, "#plan-team-withdrawn[role=status]")

    for id <- @published_only ++ ["plan-publish"] do
      refute has_element?(view, "##{id}"), "unexpected ##{id}"
    end
  end

  test "offers publishing after a change and the notice text switches without reload", %{
    conn: conn,
    scope: scope
  } do
    {plan, _} = withdrawn_plan(scope)
    {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
    before = view |> element("#plan-team-withdrawn") |> render()

    render_hook(view, "change", add_block(scope, plan))
    assert_reply(view, %{status: "ok"})

    assert has_element?(view, "#plan-publish[href='/plan/#{plan.id}/publish']")
    assert view |> element("#plan-team-withdrawn") |> render() != before

    for id <- @published_only, do: refute(has_element?(view, "##{id}"))
  end

  test "an empty changed plan shows a disabled publish button and its hint", %{
    conn: conn,
    scope: scope
  } do
    {plan, _} = withdrawn_plan(scope)
    Fretmonk.Repo.delete_all(Ecto.assoc(plan, :blocks))
    {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")

    assert has_element?(view, "#plan-team-withdrawn")
    assert has_element?(view, "#plan-publish[disabled]")
    assert has_element?(view, "#plan-publish-hint")
  end

  describe "privacy (FR-017, SC-008)" do
    @secrets ["Hidden moderation reason", "Hidden Moderator", "Secret reporter comment"]

    defp refute_secrets(conn, paths, reporter_name) do
      for path <- paths do
        # a withdrawn publication answers 404 (spec 059), which `live/2` cannot connect to
        html =
          case get(conn, path) do
            %{status: 200} -> elem(live(conn, path), 2)
            other -> html_response(other, 404)
          end

        for secret <- @secrets ++ [reporter_name] do
          refute html =~ secret, "#{secret} leaked on #{path}"
        end
      end
    end

    test "no moderation detail reaches any page after a withdraw and after a restore", %{
      conn: conn,
      scope: scope
    } do
      reporter = Fretmonk.AccountsFixtures.user_fixture(%{name: "Zelda Reporter"})
      reporter_name = Fretmonk.Accounts.display_name(reporter)

      {plan, publication} = withdrawn_plan(scope, "Hidden moderation reason")

      Fretmonk.ReportsFixtures.report_fixture(reporter, publication,
        comment: "Secret reporter comment"
      )

      {identity, _token} = team_identity_fixture(%{label: "Hidden Moderator"})

      paths = [
        ~p"/plan/#{plan.id}",
        ~p"/plans",
        ~p"/gallery",
        ~p"/gallery/publications/#{publication.id}"
      ]

      # withdrawn; the publish page needs a counted change first
      refute_secrets(conn, paths, reporter_name)
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}")
      render_hook(view, "change", add_block(scope, plan))
      assert_reply(view, %{status: "ok"})
      refute_secrets(conn, [~p"/plan/#{plan.id}/publish"], reporter_name)

      {:ok, _} =
        Fretmonk.Moderation.restore(identity, publication.id, %{
          "reason" => "Hidden moderation reason"
        })

      refute_secrets(conn, paths, reporter_name)

      {:ok, _} =
        Fretmonk.Moderation.withdraw(identity, publication.id, %{
          "reason" => "Hidden moderation reason"
        })

      refute_secrets(conn, paths, reporter_name)
    end
  end
end
