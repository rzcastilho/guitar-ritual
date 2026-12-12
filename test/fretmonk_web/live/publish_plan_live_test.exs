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

  describe "form step" do
    test "shows the fields, the wells and the terms", %{conn: conn, scope: scope} do
      plan = publishable_plan_fixture(scope)
      {:ok, view, _} = open(conn, plan)

      for id <- ~w(publish-form publish-title publish-description publish-public publish-private
                   publish-terms-link publish-continue publish-cancel) do
        assert has_element?(view, "##{id}"), "missing ##{id}"
      end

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
      assert %Publication{title: "Week of scales"} = Repo.one!(Publication)

      {:ok, conn} = follow_redirect(result, conn)
      {:ok, plan_view, _} = live(conn)
      assert has_element?(plan_view, "#plan-action-status")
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
end
