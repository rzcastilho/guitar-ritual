defmodule FretmonkWeb.GalleryPlanLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    template_fixture(%{key: "spider-walk", category: "warm_up"})
    :ok
  end

  defp block(template, day, position, minutes, extra \\ %{}) do
    Map.merge(
      %{
        "template" => template,
        "day" => day,
        "position" => position,
        "duration_minutes" => minutes,
        "start_bpm" => 60,
        "target_bpm" => 80
      },
      extra
    )
  end

  # An address that is not available answers 404 (spec 059, contracts/http-routes.md), which
  # `live/2` cannot connect to: read the dead render.
  defp unavailable_page(conn, path) do
    conn = get(conn, path)
    assert get_resp_header(conn, "x-robots-tag") == ["noindex"], path
    conn |> html_response(404) |> LazyHTML.from_document()
  end

  defp query_count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp load_week do
    load_plans!([
      plan_input(%{
        key: "week",
        texts: %{"pt" => %{"title" => "Semana <b>forte</b>", "description" => "Linha 1\nLinha 2"}},
        blocks: [
          block("spider-walk", 3, 1, 20),
          block("chromatic-1-2-3-4", 1, 2, 10, %{"tools" => ["metronome"]}),
          block("spider-walk", 1, 1, 50)
        ]
      })
    ])
  end

  describe "signed out" do
    test "a visitor reads the plan and its exercise without signing in", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      assert has_element?(view, "#gallery-plan")

      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/spider-walk")
      assert has_element?(view, "#gallery-exercise")
    end
  end

  describe "signed in" do
    setup :register_and_sign_in

    test "shows the whole week Monday to Sunday with totals", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      assert has_element?(view, "#gallery-plan")
      assert has_element?(view, "#gallery-plan-title")
      assert has_element?(view, "#gallery-week")
      assert has_element?(view, "#gallery-plan-totals")
      assert has_element?(view, "#gallery-back")

      for day <- 1..7, do: assert(has_element?(view, "#gallery-day-#{day}"))

      # Study days carry a total, the others read "Livre" and are marked as rest.
      for day <- [1, 3] do
        assert has_element?(view, "#gallery-day-#{day}-total")
        refute has_element?(view, "#gallery-day-#{day}-rest")
      end

      for day <- [2, 4, 5, 6, 7] do
        assert has_element?(view, "#gallery-day-#{day}-rest")
        assert has_element?(view, "#gallery-day-#{day}-total", "Livre")
      end

      assert render(element(view, "#gallery-day-1-total")) =~ "1h 00"
      assert render(element(view, "#gallery-plan-totals")) =~ "1h 20"

      assert has_element?(view, "#gallery-block-1-1")
      assert has_element?(view, "#gallery-block-1-2")
      assert has_element?(view, "#gallery-block-3-1")
      refute has_element?(view, "#gallery-block-1-3")
    end

    test "blocks come in day and position order", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      ids =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#gallery-week li.plan-block")
        |> Enum.flat_map(&LazyHTML.attribute(&1, "id"))

      assert ids == ["gallery-block-1-1", "gallery-block-1-2", "gallery-block-3-1"]
    end

    test "plan text is escaped", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      html = render(element(view, "#gallery-plan-title"))
      refute html =~ "<b>"
      assert html =~ "&lt;b&gt;"
      assert has_element?(view, "#gallery-plan-description[data-user-data]")
    end

    test "block links carry the list query, and back restores it", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week?q=semana&level=beginner")

      [href] =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#gallery-block-1-1-open")
        |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

      assert href =~ "/gallery/plans/week/exercises/spider-walk?"
      assert href =~ "q=semana"
      assert href =~ "level=beginner"

      [back] =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#gallery-back")
        |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

      assert back == "/gallery?level=beginner&q=semana"
    end

    test "the exercise view is read-only", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/spider-walk?level=beginner")

      for id <- ~w(name category duration tempos material instructions back) do
        assert has_element?(view, "#gallery-exercise-#{id}")
      end

      assert has_element?(view, "#gallery-exercise-back[href*='/gallery/plans/week']")

      for selector <- [
            "#template-customize",
            "form",
            "button",
            "audio",
            "iframe",
            "[phx-click]",
            "[phx-submit]",
            "#clip-list",
            "[data-role=clip]"
          ] do
        refute has_element?(view, "#gallery-exercise #{selector}"), selector
      end

      refute has_element?(view, "#template-customize")
    end

    test "every dead address shows the unavailable state with a way back", %{conn: conn} do
      load_plans!([
        plan_input(%{
          key: "hidden",
          texts: %{"en" => %{"title" => "Hidden", "description" => ""}}
        })
      ])

      load_week()

      for path <- [
            "/gallery/plans/missing",
            "/gallery/plans/Bad%20Key",
            "/gallery/plans/hidden",
            "/gallery/plans/hidden/exercises/chromatic-1-2-3-4",
            "/gallery/plans/week/exercises/not-in-plan",
            "/gallery/plans/week/exercises/Bad%20Key",
            "/gallery/plans/missing/exercises/spider-walk"
          ] do
        doc = unavailable_page(conn, path <> "?q=x")
        assert query_count(doc, "#gallery-unavailable") == 1, path
        assert query_count(doc, "#gallery-unavailable-back[href='/gallery?q=x']") == 1, path
        assert query_count(doc, "#gallery-plan") == 0, path
        assert query_count(doc, "#gallery-exercise") == 0, path
      end
    end

    test "hand-built events are ignored", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      for event <- ["save", "delete", "copy", "customize", "update_plan"] do
        render_hook(view, event, %{"key" => "week", "name" => "hacked"})
      end

      assert has_element?(view, "#gallery-plan")

      assert {:ok, %{title: "Semana <b>forte</b>"}} =
               Fretmonk.Gallery.get_plan(socket_scope(), "week")
    end
  end

  describe "copy" do
    setup :register_and_sign_in

    defp copy_event(view, request_id \\ Ecto.UUID.generate(), event \\ "copy"),
      do: render_hook(element(view, "#gallery-copy"), event, %{"request_id" => request_id})

    test "offers the button, and the question only after a copy", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      assert has_element?(view, "#gallery-copy")
      assert has_element?(view, "#gallery-copy-status")
      refute has_element?(view, "#gallery-copy-question")
    end

    test "copy opens the question naming the plan; Yes activates and opens Practice", %{
      conn: conn,
      user: user
    } do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      copy_event(view)
      assert has_element?(view, "#gallery-copy-question")
      assert has_element?(view, "#gallery-copy-yes", "Ativar")
      assert has_element?(view, "#gallery-copy-not-now")

      assert render(element(view, "#gallery-copy-question-title")) =~
               "Semana &lt;b&gt;forte&lt;/b&gt;"

      render_click(element(view, "#gallery-copy-yes"))
      assert_redirect(view, ~p"/practice")

      scope = scope_fixture(user)

      assert %{name: "Semana <b>forte</b>", origin: :gallery} =
               List.first(Fretmonk.Plans.list_active_plans(scope))
    end

    test "activating adds the copy to the active set without touching the others", %{
      conn: conn,
      user: user
    } do
      load_week()
      scope = scope_fixture(user)
      other = Fretmonk.PlansFixtures.plan_fixture(scope, name: "Other", active: true)
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      copy_event(view)
      render_click(element(view, "#gallery-copy-yes"))
      assert_redirect(view, ~p"/practice")

      active = Fretmonk.Plans.list_active_plans(scope)
      assert length(active) == 2
      assert other.id in Enum.map(active, & &1.id)
      assert "Semana <b>forte</b>" in Enum.map(active, & &1.name)
    end

    test "with the active limit reached the dialog closes, the limit shows and the copy stays inactive",
         %{conn: conn, user: user} do
      load_week()
      scope = scope_fixture(user)
      max_active = Fretmonk.Entitlements.limit(scope, :active_plans)

      for n <- 1..max_active,
          do: Fretmonk.PlansFixtures.plan_fixture(scope, name: "Active #{n}", active: true)

      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      copy_event(view)
      assert has_element?(view, "#gallery-copy-question")

      render_click(element(view, "#gallery-copy-yes"))

      refute has_element?(view, "#gallery-copy-question")
      assert has_element?(view, "#gallery-copy-error", Integer.to_string(max_active))

      plans = Fretmonk.Plans.list_plans(scope)
      assert length(plans) == max_active + 1
      assert length(Fretmonk.Plans.list_active_plans(scope)) == max_active
      assert Enum.any?(plans, &(&1.name == "Semana <b>forte</b>" and not &1.active))
    end

    test "a copy event for the same request id keeps one plan", %{conn: conn, user: user} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      id = Ecto.UUID.generate()
      copy_event(view, id)
      copy_event(view, id)

      scope = scope_fixture(user)
      assert length(Fretmonk.Plans.list_plans(scope)) == 1
    end

    test "activate_copy without a copy is ignored", %{conn: conn, user: user} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      render_hook(view, "activate_copy", %{})

      scope = scope_fixture(user)
      assert Fretmonk.Plans.list_plans(scope) == []
    end

    test "Not now opens the inactive copy and leaves the active plan alone", %{
      conn: conn,
      user: user
    } do
      load_week()
      scope = scope_fixture(user)
      {:ok, %{plan: own}} = Fretmonk.Plans.create_plan(scope, Ecto.UUID.generate(), "Mine")

      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      copy_event(view)
      render_click(element(view, "#gallery-copy-not-now"))

      copy = Enum.find(Fretmonk.Plans.list_plans(scope), &(&1.id != own.id))
      assert_redirect(view, ~p"/plan/#{copy.id}")
      refute copy.active
      assert List.first(Fretmonk.Plans.list_active_plans(scope)).id == own.id
    end

    test "the dialog closes through the same answer", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      copy_event(view)

      assert render(view) =~ ~s(data-close-click="#gallery-copy-not-now")
    end

    test "with no plans, Not now leaves no active plan", %{conn: conn, user: user} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      copy_event(view)
      render_click(element(view, "#gallery-copy-not-now"))

      assert List.first(Fretmonk.Plans.list_active_plans(scope_fixture(user))) == nil
    end

    test "not_now without a copy is ignored", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      assert render_hook(view, "not_now", %{})
      assert has_element?(view, "#gallery-copy")
    end

    test "the exercise view has no copy control", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/spider-walk")
      refute has_element?(view, "#gallery-copy")
    end
  end

  describe "copy failure and limit" do
    setup :register_and_sign_in

    test "a failed copy shows the message and a retry with the same id works", %{
      conn: conn,
      user: user
    } do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      id = Ecto.UUID.generate()

      Fretmonk.Exercises.FaultInjection.fail_next!(:plan_copy_blocks)
      copy_event(view, id)
      assert has_element?(view, "#gallery-copy-error")
      assert Fretmonk.Plans.list_plans(scope_fixture(user)) == []

      copy_event(view, id)
      assert has_element?(view, "#gallery-copy-question")
      refute has_element?(view, "#gallery-copy-error")
      assert length(Fretmonk.Plans.list_plans(scope_fixture(user))) == 1
    end

    test "at the plan limit the limit message is shown", %{conn: conn, user: user} do
      load_week()
      scope = scope_fixture(user)

      for n <- 1..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: {:ok, _} = Fretmonk.Plans.create_plan(scope, Ecto.UUID.generate(), "P #{n}")

      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      copy_event(view)
      assert has_element?(view, "#plans-limit-notice")
      refute has_element?(view, "#gallery-copy-question")
    end

    test "a plan that is gone shows the unavailable page with a way back", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      Fretmonk.Repo.delete_all(Fretmonk.Gallery.ReadyPlan)

      copy_event(view)
      assert has_element?(view, "#gallery-unavailable")
      assert has_element?(view, "#gallery-unavailable-back")
    end
  end

  describe "copying again" do
    setup :register_and_sign_in

    test "a second copy warns, Cancel creates nothing, Copy again adds a copy", %{
      conn: conn,
      user: user
    } do
      load_week()
      scope = scope_fixture(user)
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      copy_event(view)
      refute has_element?(view, "#gallery-copy-again")

      copy_event(view)
      assert has_element?(view, "#gallery-copy-again")
      assert has_element?(view, "#gallery-copy-again-confirm")
      assert has_element?(view, "#gallery-copy-again-cancel")
      assert length(Fretmonk.Plans.list_plans(scope)) == 1

      render_click(element(view, "#gallery-copy-again-cancel"))
      refute has_element?(view, "#gallery-copy-again")
      assert length(Fretmonk.Plans.list_plans(scope)) == 1

      copy_event(view)
      assert has_element?(view, "#gallery-copy-again")
      copy_event(view, Ecto.UUID.generate(), "copy_again")
      refute has_element?(view, "#gallery-copy-again")
      assert has_element?(view, "#gallery-copy-question")
      assert length(Fretmonk.Plans.list_plans(scope)) == 2
    end

    test "cancel_copy without a warning is harmless", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      render_hook(view, "cancel_copy", %{})
      refute has_element?(view, "#gallery-copy-again")
    end
  end

  describe "copy while signed out" do
    test "no control is offered and nothing is created", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      refute has_element?(view, "#gallery-copy")

      import Ecto.Query
      alias Fretmonk.Repo

      assert Repo.aggregate(Fretmonk.Plans.Plan, :count) == 0
      assert Repo.aggregate(Fretmonk.Plans.Block, :count) == 0
      assert Repo.aggregate(Fretmonk.Plans.Change, :count) == 0

      assert Repo.aggregate(
               from(e in Fretmonk.Exercises.Exercise, where: not is_nil(e.user_id)),
               :count
             ) == 0
    end
  end

  defp socket_scope, do: %Fretmonk.Accounts.Scope{}

  describe "exercise material (033)" do
    setup :register_and_sign_in

    defp apply_material(key) do
      item = Fretmonk.TemplateMaterialFixtures.template_with_material_attrs(%{"key" => key})

      {:ok, _} =
        Fretmonk.Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
    end

    test "shows the material of a template that has it", %{conn: conn} do
      apply_material("spider-walk")
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/spider-walk")

      for id <- ~w(template-material template-clip-list template-audio-list template-tablature
                   template-fretboard) do
        assert has_element?(view, "##{id}")
      end

      refute has_element?(view, "#template-material input")
      refute has_element?(view, "#template-material .clip-remove")
      refute has_element?(view, "#template-material .audio-remove")
      refute has_element?(view, "#template-material button.chip")
    end

    test "has no material section for a template without material", %{conn: conn} do
      load_week()
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")

      assert has_element?(view, "#gallery-exercise")
      refute has_element?(view, "#template-material")
    end
  end

  describe "publications" do
    setup :register_and_sign_in

    setup do
      author =
        Fretmonk.AccountsFixtures.user_fixture()
        |> Ecto.Changeset.change(name: "Ana Souza")
        |> Fretmonk.Repo.update!()

      author_scope = scope_fixture(author)
      publication = publication_fixture(author_scope, nil, %{"title" => "Plano <b>da Ana</b>"})
      {:ok, author_scope: author_scope, publication: publication}
    end

    defp community_copies(user) do
      Fretmonk.Repo.all(
        from(p in Fretmonk.Plans.Plan, where: p.user_id == ^user.id and p.origin == :community)
      )
    end

    defp first_exercise_ref(publication),
      do: hd(publication.content["exercises"])["ref"]

    test "shows the week, author and exercises read-only", %{conn: conn, publication: publication} do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#gallery-plan")
      assert has_element?(view, "#gallery-plan-title")
      assert has_element?(view, "#gallery-week")
      assert has_element?(view, "#gallery-exercises")
      assert has_element?(view, "#gallery-plan-totals", "Ana Souza")
      refute has_element?(view, "#gallery-plan-own")
      assert has_element?(view, "#gallery-copy")
      assert has_element?(view, "#gallery-block-1-0")
      assert has_element?(view, "#gallery-block-2-0")

      html = render(element(view, "#gallery-plan-title"))
      refute html =~ "<b>"
      assert html =~ "&lt;b&gt;"
    end

    test "untrusted text renders literally and media only as https links", %{conn: conn} do
      author =
        Fretmonk.AccountsFixtures.user_fixture()
        |> Ecto.Changeset.change(name: "<i>Eve</i>")
        |> Fretmonk.Repo.update!()

      scope = scope_fixture(author)
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope, 1)
      [block] = Fretmonk.Repo.all(from(b in Fretmonk.Plans.Block, where: b.plan_id == ^plan.id))
      exercise = Fretmonk.Repo.get!(Fretmonk.Exercises.Exercise, block.exercise_id)

      exercise
      |> Ecto.Changeset.change(
        name: "<script>alert(1)</script>",
        instructions: "<img src=x onerror=alert(2)>"
      )
      |> Fretmonk.Repo.update!()

      publication =
        publication_fixture(scope, plan, %{
          "title" => "<script>alert(3)</script>",
          "description" => "<img src=x onerror=alert(4)>"
        })

      ref = first_exercise_ref(publication)

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      html = render(view)
      refute html =~ "<script>alert"
      refute html =~ "<img src=x"
      refute html =~ "<i>Eve"
      assert html =~ "&lt;script&gt;alert(3)"
      assert html =~ "&lt;i&gt;Eve"

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}/exercises/#{ref}")
      html = render(view)
      refute html =~ "<script>alert"
      refute html =~ "<img src=x"
      assert html =~ "&lt;script&gt;alert(1)"

      for href <-
            view
            |> render()
            |> LazyHTML.from_fragment()
            |> LazyHTML.query("#gallery-exercise a[href]")
            |> Enum.flat_map(&LazyHTML.attribute(&1, "href")),
          not String.starts_with?(href, "/") do
        assert String.starts_with?(href, "https://")
      end
    end

    test "the signed-in report flow is unchanged: one per user, no visitor link", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#visitor-report")

      view |> element("#gallery-report-button") |> render_click()

      view
      |> form("#report-form", report_form: %{reason: "copyright", comment: "Copied song"})
      |> render_submit()

      assert has_element?(view, "#gallery-report-sent")
      assert has_element?(view, "#report-received")
      refute has_element?(view, "#gallery-report-button")

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      assert has_element?(view, "#gallery-report-sent")
      refute has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#visitor-report")
    end

    test "the author sees the own mark", %{conn: conn, user: user} do
      publication = publication_fixture(scope_fixture(user))
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#gallery-plan-own")
    end

    test "after an update the detail shows the new content and the gallery order is kept",
         %{conn: conn, publication: publication, author_scope: author} do
      older = publication_fixture(scope_fixture(Fretmonk.AccountsFixtures.user_fixture()))
      plan = Fretmonk.Repo.get!(Fretmonk.Plans.Plan, publication.source_plan_id)
      before = Fretmonk.Gallery.list_plans(author, %{}, 0) |> ids()

      Fretmonk.PlansFixtures.block_fixture(
        author,
        plan,
        Fretmonk.ExercisesFixtures.exercise_fixture(author),
        %{day: 6}
      )

      params = publish_params(%{"title" => "Plano atualizado"})
      {:ok, %{digest: digest}} = Fretmonk.Publications.preview_update(author, plan.id, params)

      assert {:ok, %{unchanged?: false}} =
               Fretmonk.Publications.update_publication(author, Ecto.UUID.generate(), plan.id, %{
                 form: params,
                 digest: digest
               })

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      assert has_element?(view, "#gallery-plan-title", "Plano atualizado")
      assert has_element?(view, "#gallery-week")
      assert render(view) =~ "6"
      assert older.id in before
      assert Fretmonk.Gallery.list_plans(author, %{}, 0) |> ids() == before
    end

    test "never shows an email", %{conn: conn, publication: publication, author_scope: author} do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      refute render(view) =~ author.user.email
    end

    test "opens an exercise and links back to the publication with the filters", %{
      conn: conn,
      publication: publication
    } do
      ref = first_exercise_ref(publication)
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}?level=beginner")

      assert has_element?(
               view,
               "#gallery-exercise-#{ref}-open[href='/gallery/publications/#{publication.id}/exercises/#{ref}?level=beginner']"
             )

      {:ok, view, _} =
        live(conn, ~p"/gallery/publications/#{publication.id}/exercises/#{ref}?level=beginner")

      assert has_element?(view, "#gallery-exercise")
      assert has_element?(view, "#gallery-exercise-name")

      assert has_element?(
               view,
               "#gallery-exercise-back[href='/gallery/publications/#{publication.id}?level=beginner']"
             )
    end

    test "malformed, unknown and erased ids show the unavailable state", %{
      conn: conn,
      publication: publication
    } do
      doc = unavailable_page(conn, ~p"/gallery/publications/nope")
      assert query_count(doc, "#gallery-unavailable") == 1

      doc = unavailable_page(conn, ~p"/gallery/publications/#{Ecto.UUID.generate()}")
      assert query_count(doc, "#gallery-unavailable") == 1

      doc = unavailable_page(conn, ~p"/gallery/publications/#{publication.id}/exercises/99")
      assert query_count(doc, "#gallery-unavailable") == 1

      Fretmonk.Repo.delete!(publication)
      doc = unavailable_page(conn, ~p"/gallery/publications/#{publication.id}")
      assert query_count(doc, "#gallery-unavailable") == 1
    end

    test "a visitor reads a public publication without signing in", %{publication: publication} do
      conn = Phoenix.ConnTest.build_conn()

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      assert has_element?(view, "#gallery-plan")
    end

    test "copy creates a community plan and the question follows", %{
      conn: conn,
      user: user,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      copy_event(view)
      assert has_element?(view, "#gallery-copy-question")

      render_click(element(view, "#gallery-copy-not-now"))

      assert [copy] = community_copies(user)
      assert_redirect(view, ~p"/plan/#{copy.id}")
      assert copy.source_author == "Ana Souza"
      refute copy.active
    end

    test "copying again warns and copy_again makes a second plan", %{
      conn: conn,
      user: user,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      copy_event(view)
      render_click(element(view, "#gallery-copy-not-now"))
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      copy_event(view)
      assert has_element?(view, "#gallery-copy-again")
      refute has_element?(view, "#gallery-copy-question")

      copy_event(view, Ecto.UUID.generate(), "copy_again")
      assert has_element?(view, "#gallery-copy-question")

      assert length(community_copies(user)) == 2
    end

    test "copying an erased publication shows the unavailable state", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      Fretmonk.Repo.delete!(publication)

      copy_event(view)
      assert has_element?(view, "#gallery-unavailable")
    end
  end

  defp ids(cards), do: Enum.map(cards, & &1.id)

  describe "withdrawn publications" do
    setup :register_and_sign_in

    setup do
      author_scope = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())
      publication = publication_fixture(author_scope, nil, %{"title" => "Plano da Ana"})
      {:ok, author_scope: author_scope, publication: publication}
    end

    test "the detail shows the unavailable state", %{
      conn: conn,
      author_scope: scope,
      publication: publication
    } do
      {:ok, _} =
        Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)

      doc = unavailable_page(conn, ~p"/gallery/publications/#{publication.id}")
      assert query_count(doc, "#gallery-plan") == 0
      assert query_count(doc, "#gallery-copy") == 0
    end

    test "copy after the withdrawal is refused and creates nothing", %{
      conn: conn,
      user: user,
      author_scope: scope,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      assert has_element?(view, "#gallery-copy")

      {:ok, _} =
        Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)

      assert render_hook(element(view, "#gallery-copy"), "copy", %{
               "request_id" => Ecto.UUID.generate()
             })

      assert_reply(view, %{outcome: "refused"})
      refute has_element?(view, "#gallery-plan")
      assert community_copies(user) == []
    end
  end
end
