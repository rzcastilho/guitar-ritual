defmodule FretmonkWeb.PublishPlanLiveTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Ecto.Query, only: [from: 2]
  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]
  import Fretmonk.PublicationsFixtures

  alias Fretmonk.Publications.Publication
  alias Fretmonk.Repo

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  defp open(conn, plan), do: live(conn, ~p"/plan/#{plan.id}/publish")

  defp fill(view, overrides \\ %{}) do
    params =
      Map.merge(
        %{
          "title" => "Week of scales",
          "description" => "Four days of scale work.",
          "level" => "beginner",
          "topics" => ["scales"]
        },
        overrides
      )

    form(view, "#publish-form", %{"publish_form" => params})
  end

  describe "page titles" do
    test "the publish page title is translated", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      assert page_title(view) =~ "Publicar plano"
      refute page_title(view) =~ "page_title."
    end

    test "the update page title is translated", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication_fixture(scope, plan, %{"title" => "Original"})
      {:ok, view, _} = live(conn, ~p"/plan/#{plan.id}/publish/update")

      assert page_title(view) =~ "Atualizar publicação"
      refute page_title(view) =~ "page_title."
    end
  end

  describe "form step" do
    test "shows the fields, the wells and the terms", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      for id <- ~w(publish-form publish-title publish-description publish-public publish-private
                   publish-terms-link publish-continue publish-cancel) do
        assert has_element?(view, "##{id}"), "missing ##{id}"
      end

      assert has_element?(view, ".card #publish-form")
      assert has_element?(view, "#publish-level-beginner")
      assert has_element?(view, "#publish-level-advanced")
      assert has_element?(view, "#publish-topic-scales")
      assert has_element?(view, "#publish-terms-link[href='/terms']")
      assert has_element?(view, "#publish-title[value='#{plan.name}']")
      refute has_element?(view, "#publish-preview")
    end

    test "shows field errors for an incomplete form", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      render_submit(view, "preview", %{
        "publish_form" => %{"title" => "", "description" => "", "level" => "", "topics" => [""]}
      })

      assert has_element?(view, "#publish-title_error")
      assert has_element?(view, "#publish-description_error")
      assert has_element?(view, "#publish-level_error, #publish_form_level_error")
      assert has_element?(view, "#publish-topics_error, #publish_form_topics_error")
      refute has_element?(view, "#publish-preview")
    end

    test "validates while typing", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view |> fill(%{"title" => String.duplicate("t", 101)}) |> render_change()
      assert has_element?(view, "#publish-title_error")
    end

    test "a foreign plan redirects to the plan list", %{conn: conn} do
      other = scope_fixture()
      plan = publishable_plan_fixture(other)

      assert {:error, {:redirect, %{to: "/plan"}}} = open(conn, plan)
    end

    test "an unknown id redirects to the plan list", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/plan"}}} =
               live(conn, ~p"/plan/#{Ecto.UUID.generate()}/publish")
    end

    test "an already published plan redirects to the plan", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication_fixture(scope, plan)
      path = "/plan/#{plan.id}"

      assert {:error, {:redirect, %{to: ^path}}} = open(conn, plan)
    end

    test "an empty plan redirects to the plan", %{conn: conn, scope: scope} do
      plan = plan_fixture(scope, name: "Empty")
      path = "/plan/#{plan.id}"

      assert {:error, {:redirect, %{to: ^path}}} = open(conn, plan)
    end
  end

  describe "preview step" do
    test "shows exactly what will be published", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view |> fill() |> render_submit()

      assert has_element?(view, "#publish-preview")
      assert has_element?(view, "#publish-preview-title", "Week of scales")
      assert has_element?(view, "#gallery-week")
      assert has_element?(view, "#gallery-exercises")
      assert has_element?(view, "#publish-not-published")
      assert has_element?(view, "#publish-public-notice")
      refute has_element?(view, "#publish-update-makes-public")
      assert has_element?(view, "#publish-back")
      assert has_element?(view, "#publish-confirm")
      refute has_element?(view, "#publish-form")
      refute has_element?(view, "#publish-error")
      refute has_element?(view, "#publish-changed")
      refute Repo.exists?(Publication)
    end

    test "back keeps the values", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view |> fill(%{"title" => "Kept title"}) |> render_submit()
      view |> element("#publish-back") |> render_click()

      assert has_element?(view, "#publish-form")
      assert has_element?(view, "#publish-title[value='Kept title']")
      assert has_element?(view, "#publish-level-beginner[checked]")
      assert has_element?(view, "#publish-topic-scales[checked]")
    end

    test "confirming publishes and returns to the plan with the status",
         %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view |> fill() |> render_submit()
      result = view |> element("#publish-confirm") |> render_click()

      assert {:error, {:redirect, %{to: path}}} = result
      assert path == "/plan/#{plan.id}"
      assert %Publication{title: "Week of scales", reach: :public} = Repo.one!(Publication)

      {:ok, conn} = follow_redirect(result, conn)
      {:ok, plan_view, _} = live(conn)
      assert has_element?(plan_view, "#plan-action-status")
      assert has_element?(plan_view, "#publish-success-public")
      assert has_element?(plan_view, "#plan-published")
      assert has_element?(plan_view, "#plan-published-link")
      refute has_element?(plan_view, "#plan-publish")
    end

    test "a plan edited after the preview shows the refreshed preview",
         %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view |> fill() |> render_submit()
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 5})
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-changed")
      assert has_element?(view, "#publish-preview")
      refute Repo.exists?(Publication)

      result = view |> element("#publish-confirm") |> render_click()
      assert {:error, {:redirect, _}} = result
      assert Repo.exists?(Publication)
    end

    test "a plan emptied after the preview is refused", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope, 1)
      {:ok, view, _} = open(conn, plan)

      view |> fill() |> render_submit()
      Repo.delete_all(from(b in Fretmonk.Plans.Block, where: b.plan_id == ^plan.id))
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-error[role='alert']")
      refute Repo.exists?(Publication)
    end

    test "a plan published elsewhere meanwhile is refused with a link",
         %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view |> fill() |> render_submit()
      publication = publication_fixture(scope, plan)
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-error")

      assert has_element?(
               view,
               "#publish-error-link[href='/gallery/publications/#{publication.id}']"
             )
    end
  end

  describe "untrusted text" do
    test "the preview renders markup literally", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      view
      |> fill(%{
        "title" => "<script>alert(1)</script>",
        "description" => "<img src=x onerror=alert(2)>"
      })
      |> render_submit()

      html = render(view)
      refute html =~ "<script>alert"
      refute html =~ "<img src=x"
      assert html =~ "&lt;script&gt;alert(1)"
      assert html =~ "&lt;img src=x onerror=alert(2)&gt;"
    end
  end

  describe "rate limit" do
    test "the sixth publication in 24 hours is refused with the wait", %{conn: conn, scope: scope} do
      for _ <- 1..5, do: publication_fixture(scope)

      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)
      view |> fill() |> render_submit()
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-error[role=alert]")
      assert render(element(view, "#publish-error")) =~ "5"
      assert Repo.aggregate(Publication, :count) == 5
    end
  end

  test "unknown events are ignored", %{conn: conn, scope: scope} do
    plan = publishable_plan_fixture(scope)
    {:ok, view, _} = open(conn, plan)

    render_hook(view, "something_else", %{"x" => "y"})
    render_hook(view, "confirm", %{"digest" => "x"})
    assert has_element?(view, "#publish-form")
    refute Repo.exists?(Publication)
  end

  describe "update page" do
    defp open_update(conn, plan), do: live(conn, ~p"/plan/#{plan.id}/publish/update")

    defp withdraw_row(publication, status \\ :withdrawn_by_author) do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: status,
          withdrawn_at: DateTime.utc_now(),
          team_prior_status: if(status == :withdrawn_by_team, do: :published)
        ]
      )
    end

    setup %{scope: scope} do
      plan = publishable_plan_fixture(scope)

      publication =
        publication_fixture(scope, plan, %{"title" => "Original", "level" => "advanced"})

      {:ok, plan: plan, publication: publication}
    end

    test "prefills the form from the publication", %{conn: conn, plan: plan} do
      {:ok, view, _} = open_update(conn, plan)

      assert has_element?(view, "#publish-form")
      assert has_element?(view, "#publish-title[value='Original']")
      assert has_element?(view, "#publish-level-advanced[checked]")
      assert has_element?(view, "#publish-topic-scales[checked]")
      assert has_element?(view, "#publish-heading")
    end

    test "the preview carries the note and the update label", %{conn: conn, plan: plan} do
      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Renewed"}) |> render_submit()

      assert has_element?(view, "#publish-preview-title", "Renewed")
      assert has_element?(view, "#publish-update-note")
      assert has_element?(view, "#publish-not-published")
      assert has_element?(view, "#publish-confirm", "Atualizar publicação")
    end

    test "updating a public publication shows the public notice but not the widening one",
         %{conn: conn, plan: plan} do
      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Renewed"}) |> render_submit()

      assert has_element?(view, "#publish-public-notice")
      refute has_element?(view, "#publish-update-makes-public")
    end

    test "updating a signed-in publication says it also makes the plan public",
         %{conn: conn, plan: plan, publication: publication} do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )

      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Renewed"}) |> render_submit()

      assert has_element?(view, "#publish-public-notice")
      assert has_element?(view, "#publish-update-makes-public")

      result = view |> element("#publish-confirm") |> render_click()
      assert {:error, {:redirect, _}} = result
      assert %Publication{reach: :public} = Repo.get!(Publication, publication.id)

      {:ok, conn} = follow_redirect(result, conn)
      {:ok, plan_view, _} = live(conn)
      assert has_element?(plan_view, "#publish-success-public")
      assert has_element?(plan_view, "#publication-reach[data-reach=public]")
    end

    test "the publish page has no update note", %{conn: conn, scope: scope} do
      fresh = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, fresh)
      view |> fill() |> render_submit()

      refute has_element?(view, "#publish-update-note")
    end

    test "confirming updates and returns to the plan with the status",
         %{conn: conn, plan: plan, publication: publication, scope: scope} do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Renewed"}) |> render_submit()
      result = view |> element("#publish-confirm") |> render_click()

      path = "/plan/#{plan.id}"
      assert {:error, {:redirect, %{to: ^path}}} = result

      updated = Repo.get!(Publication, publication.id)
      assert updated.title == "Renewed"
      assert updated.study_days == 3
      assert updated.published_at == publication.published_at

      {:ok, conn} = follow_redirect(result, conn)
      {:ok, plan_view, _} = live(conn)
      assert has_element?(plan_view, "#plan-action-status")
      refute has_element?(plan_view, "#plan-unpublished-changes")
    end

    test "an update with nothing new says so", %{conn: conn, plan: plan} do
      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Original", "level" => "advanced"}) |> render_submit()
      result = view |> element("#publish-confirm") |> render_click()

      {:ok, conn} = follow_redirect(result, conn)
      {:ok, plan_view, _} = live(conn)
      assert render(element(plan_view, "#plan-action-status")) =~ "Nada havia mudado"
    end

    test "a plan edited after the preview shows the refreshed preview",
         %{conn: conn, plan: plan, scope: scope, publication: publication} do
      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Renewed"}) |> render_submit()
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 5})
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-changed")
      assert Repo.get!(Publication, publication.id).title == "Original"

      assert {:error, {:redirect, _}} = view |> element("#publish-confirm") |> render_click()
      assert Repo.get!(Publication, publication.id).title == "Renewed"
    end

    test "withdrawn meanwhile is refused with a link back to the plan",
         %{conn: conn, plan: plan, publication: publication} do
      {:ok, view, _} = open_update(conn, plan)
      view |> fill(%{"title" => "Renewed"}) |> render_submit()
      withdraw_row(publication)
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-not-published")
      assert has_element?(view, "#publish-error[role=alert]")
      assert has_element?(view, "#publish-error-link[href='/plan/#{plan.id}']")
      assert Repo.get!(Publication, publication.id).title == "Original"
    end

    test "withdrawn plans redirect to the plan", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      withdraw_row(publication)
      path = "/plan/#{plan.id}"
      assert {:error, {:redirect, %{to: ^path}}} = open_update(conn, plan)

      withdraw_row(publication, :withdrawn_by_team)
      assert {:error, {:redirect, %{to: ^path}}} = open_update(conn, plan)
    end

    test "an unpublished plan redirects to the plan", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      path = "/plan/#{plan.id}"
      assert {:error, {:redirect, %{to: ^path}}} = open_update(conn, plan)
    end

    test "foreign and unknown plans redirect to the plan list", %{conn: conn} do
      owner = scope_fixture()
      foreign = publishable_plan_fixture(owner)
      publication_fixture(owner, foreign)

      assert {:error, {:redirect, %{to: "/plan"}}} = open_update(conn, foreign)

      assert {:error, {:redirect, %{to: "/plan"}}} =
               live(conn, ~p"/plan/#{Ecto.UUID.generate()}/publish/update")
    end
  end

  describe "republishing" do
    setup %{scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan, %{"title" => "Original"})
      %{plan: plan, publication: publication}
    end

    defp withdraw_publication(publication, status) do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: status,
          withdrawn_at: DateTime.utc_now(),
          team_prior_status: if(status == :withdrawn_by_team, do: :published)
        ]
      )
    end

    test "a plan withdrawn by its author opens the form prefilled", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      withdraw_publication(publication, :withdrawn_by_author)
      {:ok, view, _} = open(conn, plan)

      assert has_element?(view, "#publish-form")
      assert has_element?(view, "#publish-title[value='Original']")
    end

    test "confirming publishes the same row again", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      withdraw_publication(publication, :withdrawn_by_author)
      {:ok, view, _} = open(conn, plan)
      view |> fill(%{"title" => "Again"}) |> render_submit()

      assert {:error, {:redirect, _}} = view |> element("#publish-confirm") |> render_click()

      row = Repo.get!(Publication, publication.id)
      assert row.status == :published
      assert row.title == "Again"
    end

    test "a plan withdrawn by the team redirects to the plan", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      withdraw_publication(publication, :withdrawn_by_team)
      path = "/plan/#{plan.id}"
      assert {:error, {:redirect, %{to: ^path}}} = open(conn, plan)
    end

    test "withdrawn by the team meanwhile is refused", %{
      conn: conn,
      plan: plan,
      publication: publication
    } do
      withdraw_publication(publication, :withdrawn_by_author)
      {:ok, view, _} = open(conn, plan)
      view |> fill() |> render_submit()
      withdraw_publication(publication, :withdrawn_by_team)
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-error[role=alert]")
      assert has_element?(view, "#publish-error-link[href='/plan/#{plan.id}']")
      assert Repo.get!(Publication, publication.id).status == :withdrawn_by_team
    end
  end

  describe "after a team withdrawal" do
    setup %{scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan, publish_params(%{"title" => "Original"}))

      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: :withdrawn_by_team,
          team_prior_status: :published,
          withdrawn_at: DateTime.utc_now()
        ]
      )

      %{plan: plan, publication: publication}
    end

    test "equal content redirects to the plan", %{conn: conn, plan: plan} do
      path = "/plan/#{plan.id}"
      assert {:error, {:redirect, %{to: ^path}}} = open(conn, plan)
    end

    test "a counted change opens the prefilled form", %{conn: conn, scope: scope, plan: plan} do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      {:ok, view, _} = open(conn, plan)

      assert has_element?(view, "#publish-form")
      assert has_element?(view, "#publish-title[value='Original']")
    end

    test "confirming after the content reverted is refused and changes nothing", %{
      conn: conn,
      scope: scope,
      plan: plan,
      publication: publication
    } do
      extra = block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      {:ok, view, _} = open(conn, plan)
      view |> fill() |> render_submit()
      Repo.delete_all(from(b in Fretmonk.Plans.Block, where: b.id == ^extra.id))
      view |> element("#publish-confirm") |> render_click()

      assert has_element?(view, "#publish-error[role=alert]")
      assert Repo.get!(Publication, publication.id).status == :withdrawn_by_team
    end

    test "confirming after a change republishes the same publication", %{
      conn: conn,
      scope: scope,
      plan: plan,
      publication: publication
    } do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      {:ok, view, _} = open(conn, plan)
      view |> fill() |> render_submit()

      assert {:error, {:redirect, %{to: "/plan/" <> _}}} =
               view |> element("#publish-confirm") |> render_click()

      row = Repo.get!(Publication, publication.id)
      assert row.status == :published
      assert row.team_prior_status == nil
    end
  end
end
