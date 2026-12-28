defmodule FretmonkWeb.GalleryReportLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query
  import Fretmonk.ReportsFixtures

  alias Fretmonk.Repo
  alias Fretmonk.Reports.Report

  @reasons ~w(inappropriate_content copyright broken_or_malicious_link other)

  setup :register_and_sign_in

  setup do
    %{publication: reportable_publication_fixture()}
  end

  defp open_panel(view) do
    view |> element("#gallery-report-button") |> render_click()
  end

  describe "report flow" do
    test "shows the control and opens the panel with four unchecked reasons", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")

      assert has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#gallery-report-sent")

      open_panel(view)

      assert has_element?(view, "#report-panel")
      assert has_element?(view, "#report-form")
      assert has_element?(view, "#report-comment")
      assert has_element?(view, "#report-send")

      for reason <- @reasons do
        assert has_element?(view, "#report-reason-#{reason}")
        refute has_element?(view, "#report-reason-#{reason}[checked]")
      end

      view |> element("#report-cancel") |> render_click()
      refute has_element?(view, "#report-panel")
      assert has_element?(view, "#gallery-report-button")
    end

    test "sending without a reason shows the error and keeps the comment", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      open_panel(view)

      view
      |> form("#report-form", report_form: %{comment: "Please look at this"})
      |> render_submit()

      assert has_element?(view, "#report-reason-error")
      assert has_element?(view, "#report-reason[aria-describedby='report-reason-error']")
      refute has_element?(view, "#report-form-error")
      assert has_element?(view, "#report-panel")
      assert render(view) =~ "Please look at this"
      assert Repo.aggregate(Report, :count) == 0
    end

    test "a valid send stores the report, confirms and keeps the sent state after reload", %{
      conn: conn,
      user: user,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      open_panel(view)

      view
      |> form("#report-form", report_form: %{reason: "copyright", comment: "Copied song"})
      |> render_submit()

      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#gallery-report-button")
      assert has_element?(view, "#report-received")
      assert has_element?(view, "#gallery-report-sent")

      assert [%Report{reason: :copyright, comment: "Copied song", reporter_id: reporter_id}] =
               Repo.all(Report)

      assert reporter_id == user.id

      {:ok, reloaded, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      assert has_element?(reloaded, "#gallery-report-sent")
      refute has_element?(reloaded, "#gallery-report-button")
      refute has_element?(reloaded, "#report-received")
    end

    test "the author's view shows no report indicator", %{publication: publication} do
      publication = Repo.preload(publication, :user)
      report_fixture(Fretmonk.AccountsFixtures.user_fixture(), publication)

      author_conn = log_in_user(Phoenix.ConnTest.build_conn(), publication.user)
      {:ok, view, _} = live(author_conn, ~p"/gallery/publications/#{publication.id}")

      refute has_element?(view, "#gallery-report-button")
      refute has_element?(view, "#gallery-report-sent")
      refute has_element?(view, "#report-received")
      refute has_element?(view, "#report-panel")

      {:ok, list, _} = live(author_conn, ~p"/gallery?source=community")
      refute has_element?(list, "[id*=report]")
    end
  end

  describe "publication withdrawn meanwhile" do
    test "sending shows the unavailable state and writes nothing", %{
      conn: conn,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      open_panel(view)

      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [status: :withdrawn_by_author, withdrawn_at: DateTime.utc_now()]
      )

      view
      |> form("#report-form", report_form: %{reason: "other", comment: "gone?"})
      |> render_submit()

      assert has_element?(view, "#gallery-unavailable")
      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#report-received")
      assert Repo.aggregate(Report, :count) == 0
    end

    test "an update in the meantime does not matter", %{conn: conn, publication: publication} do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      open_panel(view)

      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [title: "Changed meanwhile"]
      )

      view
      |> form("#report-form", report_form: %{reason: "other", comment: ""})
      |> render_submit()

      assert has_element?(view, "#report-received")
      assert Repo.aggregate(Report, :count) == 1
    end
  end

  describe "limits" do
    test "an own publication offers no report control and forged events create nothing", %{
      conn: conn,
      user: user
    } do
      own = reportable_publication_fixture(user)
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{own.id}")

      refute has_element?(view, "#gallery-report-button")

      render_hook(view, "open_report", %{})

      render_hook(view, "send_report", %{"report_form" => %{"reason" => "other", "comment" => ""}})

      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#report-received")
      refute has_element?(view, "#gallery-report-sent")
      assert Repo.aggregate(Report, :count) == 0
    end

    test "a team plan offers no report control and forged events create nothing", %{conn: conn} do
      Fretmonk.TemplatesFixtures.template_fixture(%{key: "chromatic-1-2-3-4"})
      Fretmonk.GalleryFixtures.load_plans!([Fretmonk.GalleryFixtures.plan_input(%{key: "week"})])

      {:ok, view, _} = live(conn, ~p"/gallery/plans/week")

      refute has_element?(view, "#gallery-report-button")

      render_hook(view, "open_report", %{})

      render_hook(view, "send_report", %{"report_form" => %{"reason" => "other", "comment" => ""}})

      refute has_element?(view, "#report-panel")
      refute has_element?(view, "#report-received")
      assert Repo.aggregate(Report, :count) == 0
    end

    test "a duplicate send shows the received message and the sent tag", %{
      conn: conn,
      user: user,
      publication: publication
    } do
      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      open_panel(view)

      # Reported elsewhere (another tab) after the panel was opened.
      report_fixture(user, publication)

      view
      |> form("#report-form", report_form: %{reason: "other", comment: "again"})
      |> render_submit()

      assert has_element?(view, "#report-received")
      assert has_element?(view, "#gallery-report-sent")
      refute has_element?(view, "#report-panel")
      assert Repo.aggregate(Report, :count) == 1
    end

    test "a rate-limited send keeps the reason and comment and shows the error", %{
      conn: conn,
      user: user,
      publication: publication
    } do
      for _ <- 1..10, do: report_fixture(user, reportable_publication_fixture())

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      open_panel(view)

      view
      |> form("#report-form", report_form: %{reason: "copyright", comment: "Keep this text"})
      |> render_submit()

      assert has_element?(view, "#report-form-error")
      assert has_element?(view, "#report-panel")
      assert has_element?(view, "#report-reason-copyright[checked]")
      assert render(view) =~ "Keep this text"
      assert Repo.aggregate(Report, :count) == 10
    end
  end

  describe "signed out" do
    test "a visitor is offered no report, and a forged one is ignored", %{
      publication: publication
    } do
      conn = Phoenix.ConnTest.build_conn()
      reports = Repo.aggregate(Report, :count)

      {:ok, view, _} = live(conn, ~p"/gallery/publications/#{publication.id}")
      refute has_element?(view, "#gallery-report-button")

      render_hook(view, "send_report", %{"report_form" => %{"reason" => "other"}})
      assert Repo.aggregate(Report, :count) == reports
    end
  end
end
