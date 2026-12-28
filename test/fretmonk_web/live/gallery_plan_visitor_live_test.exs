defmodule FretmonkWeb.GalleryPlanVisitorLiveTest do
  @moduledoc "The plan pages as a visitor with no account sees them (spec 059)."
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  alias Fretmonk.Repo

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    load_plans!([plan_input(%{key: "week"})])
    :ok
  end

  defp visitor(conn, language) do
    if language,
      do: Plug.Conn.put_req_header(conn, "accept-language", language),
      else: conn
  end

  defp first_ref(publication), do: hd(publication.content["exercises"])["ref"]

  defp plan_body(view),
    do: view |> element("#gallery-plan") |> render()

  defp visitor_hrefs(view, selector) do
    view
    |> element(selector)
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("a")
    |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))
  end

  describe "a team plan" do
    test "is read without an account, with visitor chrome and no account actions", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/gallery/plans/week")

      assert has_element?(view, "#gallery-plan")
      assert has_element?(view, "#top-bar")
      assert has_element?(view, "#visitor-sign-in[href^='/sign-in?return_to=']")
      refute has_element?(view, "#account-menu")
      refute has_element?(view, "#gallery-copy")
      refute has_element?(view, "#gallery-copy-question")
      refute has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#gallery-plan-own")
      refute html =~ "meta name=\"robots\""
    end

    test "its exercise is read and links back to the plan", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")

      assert has_element?(view, "#gallery-exercise")
      assert has_element?(view, "#gallery-exercise-back[href^='/gallery/plans/week']")
      assert has_element?(view, "#visitor-sign-in")
    end

    test "sign-in link keeps the filter query", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week?level=beginner")

      href = view |> element("#visitor-sign-in") |> render() |> LazyHTML.from_fragment()
      [link] = href |> LazyHTML.query("a") |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

      assert URI.decode_query(URI.parse(link).query) == %{
               "return_to" => "/gallery/plans/week?level=beginner"
             }
    end

    test "Start free returns to the plan page and stays outline", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week?level=beginner")

      [sign_in] = visitor_hrefs(view, "#visitor-sign-in")
      assert visitor_hrefs(view, "#visitor-start-free") == [sign_in]
      assert has_element?(view, "#visitor-start-free.outline-button")
      refute has_element?(view, "#visitor-start-free.primary-button")
    end

    test "the interface and the plan text follow the visitor's language", %{conn: conn} do
      {:ok, en, _} = live(visitor(conn, "en-US,en;q=0.9"), ~p"/gallery/plans/week")
      {:ok, pt, _} = live(visitor(conn, "pt-BR,pt;q=0.9"), ~p"/gallery/plans/week")

      assert render(en) =~ "Sign in"
      assert render(pt) =~ "Entrar"
      assert has_element?(en, "#gallery-plan-title", ~r/^Plan \d+$/)
      assert has_element?(pt, "#gallery-plan-title", ~r/^Plano \d+$/)
    end

    test "a plan with Portuguese text only is whole Portuguese for an English visitor", %{
      conn: conn
    } do
      load_plans!([
        plan_input(%{
          key: "so-pt",
          texts: %{"pt" => %{"title" => "Só português", "description" => "Descrição pt"}}
        })
      ])

      {:ok, view, _} = live(visitor(conn, "en-US"), ~p"/gallery/plans/so-pt")

      assert has_element?(view, "#gallery-plan-title", "Só português")
      assert has_element?(view, "#gallery-plan-description", "Descrição pt")
    end

    test "has the same body as for a signed-in reader", %{conn: conn} do
      {:ok, visitor_view, _} = live(conn, ~p"/gallery/plans/week")

      %{conn: signed_in} = register_and_sign_in(%{conn: conn})
      {:ok, member_view, _} = live(signed_in, ~p"/gallery/plans/week")

      strip = fn html ->
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query(
          "#gallery-week, #gallery-plan-title, #gallery-plan-totals, #gallery-included"
        )
        |> LazyHTML.to_html()
      end

      assert strip.(plan_body(visitor_view)) == strip.(plan_body(member_view))
    end
  end

  describe "a public publication" do
    setup do
      author = Fretmonk.AccountsFixtures.user_fixture()
      publication = publication_fixture(scope_fixture(author), nil, %{"title" => "Open week"})
      %{publication: publication, author: author}
    end

    test "is read with the author's display name and its exercise", %{
      conn: conn,
      publication: publication,
      author: author
    } do
      {:ok, view, html} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#gallery-plan-title", "Open week")
      assert has_element?(view, "#visitor-sign-in")
      refute has_element?(view, "#gallery-copy")
      refute has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#report-panel")

      # Nothing that identifies the account beyond the chosen display name (FR-004).
      refute html =~ author.email
      refute html =~ author.id |> to_string()

      ref = first_ref(publication)
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}/exercises/#{ref}")
      assert has_element?(view, "#gallery-exercise")
    end

    test "forged account events change nothing", %{conn: conn, publication: publication} do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      plans = Repo.aggregate(Fretmonk.Plans.Plan, :count)

      for event <- ["copy", "copy_again", "activate_copy", "open_report", "send_report"] do
        render_hook(view, event, %{"request_id" => Ecto.UUID.generate(), "report_form" => %{}})
      end

      assert Repo.aggregate(Fretmonk.Plans.Plan, :count) == plans
      assert Repo.aggregate(Fretmonk.Reports.Report, :count) == 0
      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#gallery-copy-question")
    end
  end

  describe "copy as a visitor (US2)" do
    defp return_to(view, selector) do
      [href] =
        view
        |> element(selector)
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("a")
        |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

      uri = URI.parse(href)
      assert uri.path == "/sign-in"
      URI.decode_query(uri.query)["return_to"]
    end

    test "#visitor-copy leads to sign-in and back to the plan, filters included", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week?level=beginner")

      assert return_to(view, "#visitor-copy") == "/gallery/plans/week?level=beginner"
      refute has_element?(view, "#gallery-copy")
    end

    test "#visitor-copy on a publication returns to the publication", %{conn: conn} do
      author = Fretmonk.AccountsFixtures.user_fixture()
      publication = publication_fixture(scope_fixture(author), nil, %{"title" => "Open week"})

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert return_to(view, "#visitor-copy") == "/gallery/publications/#{publication.id}"
    end

    test "the exercise page offers no copy and accepts no write event", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")
      plans = Repo.aggregate(Fretmonk.Plans.Plan, :count)

      refute has_element?(view, "#gallery-copy")
      refute has_element?(view, "#gallery-copy-question")

      for event <- ["copy", "copy_again", "activate_copy"] do
        render_hook(view, event, %{"request_id" => Ecto.UUID.generate()})
      end

      assert Repo.aggregate(Fretmonk.Plans.Plan, :count) == plans
      assert has_element?(view, "#gallery-exercise")
    end

    test "a forged copy on the plan page does not write", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")
      plans = Repo.aggregate(Fretmonk.Plans.Plan, :count)

      for event <- ["copy", "copy_again", "activate_copy", "cancel_copy"] do
        render_hook(view, event, %{"request_id" => Ecto.UUID.generate()})
      end

      assert Repo.aggregate(Fretmonk.Plans.Plan, :count) == plans
      refute has_element?(view, "#gallery-copy-question")
      assert has_element?(view, "#visitor-copy")
    end
  end

  describe "report as a visitor (US5)" do
    setup do
      author = Fretmonk.AccountsFixtures.user_fixture()
      publication = publication_fixture(scope_fixture(author), nil, %{"title" => "Open week"})
      %{publication: publication}
    end

    test "#visitor-report leads to sign-in and back to the publication", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert return_to(view, "#visitor-report") == "/gallery/publications/#{publication.id}"
      refute has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#report-panel")
    end

    test "a team plan offers no report, not even a link", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      refute has_element?(view, "#visitor-report")
      refute has_element?(view, "#gallery-report-button")
    end

    test "forged report events write nothing and open nothing", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      params = %{"report_form" => %{"reason" => "copyright", "comment" => "x"}}

      for event <- ["open_report", "validate_report", "send_report", "cancel_report"] do
        render_hook(view, event, params)
      end

      assert Repo.aggregate(Fretmonk.Reports.Report, :count) == 0
      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#report-received")
      assert has_element?(view, "#visitor-report")
    end
  end

  describe "records (FR-024)" do
    test "a visitor request writes no use event and no account", %{conn: conn} do
      users = Repo.aggregate(Fretmonk.Accounts.User, :count)

      {:ok, _view, _} = live(conn, ~p"/gallery/plans/week")
      {:ok, _view, _} = live(conn, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")

      assert Repo.aggregate(Fretmonk.Metrics.FeatureUse, :count) == 0
      assert Repo.aggregate(Fretmonk.Accounts.User, :count) == users
    end
  end

  describe "a plan that is not public (US4)" do
    setup do
      author = Fretmonk.AccountsFixtures.user_fixture()
      scope = scope_fixture(author)
      publication = publication_fixture(scope, nil, %{"title" => "Quiet Week"})
      %{scope: scope, publication: publication}
    end

    defp unavailable?(html),
      do:
        html |> LazyHTML.from_fragment() |> LazyHTML.query("#gallery-unavailable") |> Enum.any?()

    defp narrow(publication) do
      import Ecto.Query

      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    test "a signed-in-only publication shows the visitor only the sign-in request", %{
      conn: conn,
      publication: publication
    } do
      narrow(publication)
      {:ok, view, html} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#plan-sign-in-required")

      assert has_element?(
               view,
               "#plan-sign-in-required-action[href^='/sign-in?return_to=%2Fgallery%2Fpublications']"
             )

      assert has_element?(view, "#top-bar")
      refute has_element?(view, "#gallery-plan")
      refute html =~ "Quiet Week"
      assert html =~ ~s(name="robots" content="noindex")
    end

    test "a signed-in user reads the same publication as before", %{
      conn: conn,
      publication: publication
    } do
      narrow(publication)
      %{conn: conn} = register_and_sign_in(%{conn: conn})
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#gallery-plan-title", "Quiet Week")
      refute has_element?(view, "#plan-sign-in-required")
    end

    test "withdrawn by the author or the team is not available, for visitor and member", %{
      conn: conn,
      scope: scope,
      publication: publication
    } do
      by_team = publication_fixture(scope)
      {identity, _} = Fretmonk.ModerationFixtures.team_identity_fixture()
      {:ok, _} = Fretmonk.Moderation.withdraw(identity, by_team.id, %{})

      {:ok, _} =
        Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)

      %{conn: member} = register_and_sign_in(%{conn: conn})

      for reader <- [conn, member], target <- [publication, by_team] do
        response = get(reader, ~p"/gallery/publications/#{target.id}")
        html = html_response(response, 404)

        assert unavailable?(html)
        refute html =~ "plan-sign-in-required"
        refute html =~ "Quiet Week"
      end
    end

    test "an unknown or malformed address is the same page", %{conn: conn} do
      for path <- [
            ~p"/gallery/publications/#{Ecto.UUID.generate()}",
            ~p"/gallery/publications/nope",
            ~p"/gallery/plans/nope"
          ] do
        assert conn |> get(path) |> html_response(404) |> unavailable?()
      end
    end

    test "an open view moving to an exercise after a withdrawal shows not available", %{
      conn: conn,
      scope: scope,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      assert has_element?(view, "#gallery-plan")

      {:ok, _} =
        Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)

      render_patch(
        view,
        ~p"/gallery/publications/#{publication.id}/exercises/#{first_ref(publication)}"
      )

      assert has_element?(view, "#gallery-unavailable")
      refute has_element?(view, "#gallery-exercise")
      refute has_element?(view, "#gallery-plan")

      assert conn
             |> get(~p"/gallery/publications/#{publication.id}")
             |> html_response(404)
             |> unavailable?()
    end

    test "narrowing under an open view makes the next move ask for sign-in with no plan data", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      narrow(publication)

      html =
        render_patch(
          view,
          ~p"/gallery/publications/#{publication.id}/exercises/#{first_ref(publication)}"
        )

      assert has_element?(view, "#plan-sign-in-required")
      refute has_element?(view, "#gallery-exercise")
      refute html =~ "Quiet Week"
    end
  end

  describe "the rate limit on live navigation (US6)" do
    alias FretmonkWeb.PublicPlanLimiter

    defp fill(conn, times), do: for(_ <- 1..times, do: PublicPlanLimiter.hit(conn.remote_ip))

    test "the connected mount does not count again, a later patch does", %{conn: conn} do
      # 58 openings, then this page's dead render (59th); the connected mount counts nothing.
      fill(conn, 58)
      {:ok, view, _html} = live(conn, ~p"/gallery/plans/week")
      assert has_element?(view, "#gallery-plan")

      # 60th: still served.
      render_patch(view, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")
      assert has_element?(view, "#gallery-exercise")
      refute has_element?(view, "#plan-rate-limited")

      # 61st: refused inside the LiveView, with nothing of the plan.
      render_patch(view, ~p"/gallery/plans/week")
      assert has_element?(view, "#plan-rate-limited")
      refute has_element?(view, "#gallery-plan")
      refute has_element?(view, "#gallery-exercise")
    end

    test "copy and report events never count", %{conn: conn} do
      %{conn: signed_in} = register_and_sign_in(%{conn: conn})
      fill(signed_in, 58)
      {:ok, view, _html} = live(signed_in, ~p"/gallery/plans/week")

      for _ <- 1..5, do: render_hook(view, "cancel_copy", %{})

      render_patch(view, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")
      assert has_element?(view, "#gallery-exercise")
    end

    test "a limited address that waits reads again on the next navigation", %{conn: conn} do
      fill(conn, 59)
      {:ok, view, _html} = live(conn, ~p"/gallery/plans/week")

      render_patch(view, ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4")
      assert has_element?(view, "#plan-rate-limited")

      :ok = PublicPlanLimiter.reset()
      render_patch(view, ~p"/gallery/plans/week")
      assert has_element?(view, "#gallery-plan")
      refute has_element?(view, "#plan-rate-limited")
    end
  end
end
