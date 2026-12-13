defmodule Fretmonk.ReportsTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.ReportsFixtures
  import Fretmonk.AccountsFixtures, only: [user_fixture: 1]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  import Ecto.Query

  alias Fretmonk.{Gallery, Reports, Repo}
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Reports.Report
  alias Fretmonk.Reports.Workers.ForwardReport

  @url "https://fretmonk.test/gallery/publications/"

  setup do
    author = user_fixture(%{name: "Ana Souza"})
    publication = reportable_publication_fixture(author)
    reporter = user_fixture(%{name: "Bruno Lima"})
    %{publication: publication, scope: scope_fixture(reporter), reporter: reporter}
  end

  defp submit(scope, publication, params) do
    Reports.submit(scope, publication.id, params, url: @url <> publication.id)
  end

  describe "submit/4" do
    test "stores the report with its snapshot and enqueues one forwarding job", ctx do
      assert {:ok, %Report{} = report} =
               submit(ctx.scope, ctx.publication, report_params(%{comment: "  Spam here  "}))

      stored = Repo.get!(Report, report.id)
      assert stored.reason == :inappropriate_content
      assert stored.comment == "Spam here"
      assert stored.publication_id == ctx.publication.id
      assert stored.reporter_id == ctx.reporter.id
      assert stored.reporter_name == "Bruno Lima"
      assert stored.author_name == "Ana Souza"
      assert stored.publication_title == ctx.publication.title
      assert stored.publication_url == @url <> ctx.publication.id
      assert is_nil(stored.forwarded_at)

      assert_enqueued(worker: ForwardReport, args: %{report_id: report.id})
      assert [_one] = all_enqueued(worker: ForwardReport)
    end

    test "a blank comment is stored as nil", ctx do
      assert {:ok, report} = submit(ctx.scope, ctx.publication, report_params(%{comment: "   "}))
      assert is_nil(Repo.get!(Report, report.id).comment)
    end

    test "a missing reason is refused and nothing is written", ctx do
      assert {:error, %Ecto.Changeset{} = changeset} =
               submit(ctx.scope, ctx.publication, report_params(%{reason: ""}))

      assert %{reason: [_ | _]} = errors_on(changeset)
      assert Repo.aggregate(Report, :count) == 0
      refute_enqueued(worker: ForwardReport)
    end

    test "a comment over 1,000 characters is refused", ctx do
      too_long = String.duplicate("é", 1_001)

      assert {:error, %Ecto.Changeset{}} =
               submit(ctx.scope, ctx.publication, report_params(%{comment: too_long}))

      assert {:ok, _} =
               submit(
                 ctx.scope,
                 ctx.publication,
                 report_params(%{comment: String.duplicate("é", 1_000)})
               )

      assert Repo.aggregate(Report, :count) == 1
    end

    test "an unknown publication id is unavailable, a malformed one not found; nothing is written",
         ctx do
      assert {:error, :unavailable} =
               Reports.submit(ctx.scope, Ecto.UUID.generate(), report_params(), url: @url)

      assert {:error, :not_found} = Reports.submit(ctx.scope, "nope", report_params(), url: @url)
      assert Repo.aggregate(Report, :count) == 0
    end

    test "reported?/2 turns true and the publication stays listed", ctx do
      refute Reports.reported?(ctx.scope, ctx.publication.id)
      assert {:ok, _} = submit(ctx.scope, ctx.publication, report_params())
      assert Reports.reported?(ctx.scope, ctx.publication.id)
      refute Reports.reported?(scope_fixture(user_fixture(%{})), ctx.publication.id)

      assert {:ok, _plan} = Gallery.get_publication(ctx.scope, ctx.publication.id)
    end
  end

  describe "for_team/1" do
    test "lists explicit columns oldest first, without any email", ctx do
      now = DateTime.utc_now()

      second =
        report_fixture(user_fixture(%{name: "Carla"}), ctx.publication,
          inserted_at: DateTime.add(now, -60, :second),
          comment: "<b>markup</b>",
          reason: :copyright
        )

      first =
        report_fixture(ctx.reporter, ctx.publication,
          inserted_at: DateTime.add(now, -120, :second),
          forwarded_at: now
        )

      assert {:ok, %{publication: publication, reports: [one, two]}} =
               Reports.for_team(ctx.publication.id)

      assert publication.id == ctx.publication.id
      assert publication.state == :published
      assert publication.title == ctx.publication.title

      assert publication.author == %{
               account_id: ctx.publication.user_id,
               display_name: "Ana Souza"
             }

      assert one.id == first.id
      assert one.forwarded
      assert one.reporter == %{account_id: ctx.reporter.id, display_name: "Bruno Lima"}
      assert one.reason_label == "Inappropriate content"
      assert two.id == second.id
      refute two.forwarded
      assert two.comment == "<b>markup</b>"
      assert two.reason_label == "Copyright infringement"
      assert %DateTime{} = two.submitted_at

      assert inspect(publication) <> inspect([one, two]) =~ "Ana Souza"
      refute inspect({publication, [one, two]}) =~ "@"
    end

    test "is empty without reports", ctx do
      assert {:ok, %{reports: []}} = Reports.for_team(ctx.publication.id)
    end

    test "a deleted reporter becomes \"deleted account\"", ctx do
      report_fixture(ctx.reporter, ctx.publication)
      {:ok, _} = Fretmonk.Accounts.delete_account(ctx.reporter)

      assert {:ok, %{reports: [%{reporter: %{account_id: nil, display_name: "deleted account"}}]}} =
               Reports.for_team(ctx.publication.id)
    end

    test "an unknown or malformed id is :not_found" do
      assert Reports.for_team(Ecto.UUID.generate()) == :not_found
      assert Reports.for_team("not-a-uuid") == :not_found
    end

    test "submit/4 still refuses a publication that is not published", ctx do
      {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()
      {:ok, _} = Fretmonk.Moderation.withdraw(identity, ctx.publication.id, %{})

      assert {:error, :unavailable} = submit(ctx.scope, ctx.publication, report_params())
      assert {:ok, %{reports: []}} = Reports.for_team(ctx.publication.id)
    end
  end

  describe "submit/4 limits" do
    test "a repeat report writes nothing and enqueues nothing", ctx do
      assert {:ok, %Report{}} = submit(ctx.scope, ctx.publication, report_params())
      assert {:ok, :already_reported} = submit(ctx.scope, ctx.publication, report_params())

      assert Repo.aggregate(Report, :count) == 1
      assert [_one] = all_enqueued(worker: ForwardReport)
    end

    test "two concurrent submissions create one row", ctx do
      parent = self()

      tasks =
        for _ <- 1..2 do
          Task.async(fn ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
            submit(ctx.scope, ctx.publication, report_params())
          end)
        end

      results = Enum.map(tasks, &Task.await/1)

      assert Enum.count(results, &match?({:ok, %Report{}}, &1)) == 1
      assert Enum.count(results, &(&1 == {:ok, :already_reported})) == 1
      assert Repo.aggregate(Report, :count) == 1
      assert [_one] = all_enqueued(worker: ForwardReport)
    end

    test "the 11th report in 24 hours is refused with a rounded-up wait", ctx do
      for _ <- 1..10, do: report_fixture(ctx.reporter, reportable_publication_fixture())
      before = Repo.aggregate(Report, :count)

      assert {:rate_limited, {:hours, 24}} = submit(ctx.scope, ctx.publication, report_params())
      assert Repo.aggregate(Report, :count) == before
      refute Reports.reported?(ctx.scope, ctx.publication.id)
    end

    test "the wait is in minutes when the oldest report is about to leave the window", ctx do
      old = DateTime.add(DateTime.utc_now(), -86_400 + 90, :second)
      report_fixture(ctx.reporter, reportable_publication_fixture(), inserted_at: old)

      for _ <- 1..9, do: report_fixture(ctx.reporter, reportable_publication_fixture())

      assert {:rate_limited, {:minutes, 2}} = submit(ctx.scope, ctx.publication, report_params())
    end

    test "reports older than the window are not counted", ctx do
      old = DateTime.add(DateTime.utc_now(), -86_401, :second)

      for _ <- 1..10,
          do: report_fixture(ctx.reporter, reportable_publication_fixture(), inserted_at: old)

      assert {:ok, %Report{}} = submit(ctx.scope, ctx.publication, report_params())
    end

    test "refused attempts are not counted", ctx do
      own = reportable_publication_fixture(ctx.reporter)

      for _ <- 1..12 do
        assert {:error, :not_found} = submit(ctx.scope, own, report_params())
        assert {:error, %Ecto.Changeset{}} = submit(ctx.scope, ctx.publication, %{})
      end

      assert {:ok, %Report{}} = submit(ctx.scope, ctx.publication, report_params())
      assert {:ok, :already_reported} = submit(ctx.scope, ctx.publication, report_params())

      for _ <- 1..8, do: report_fixture(ctx.reporter, reportable_publication_fixture())

      assert {:ok, %Report{}} =
               submit(ctx.scope, reportable_publication_fixture(), report_params())
    end

    test "an own publication is not found and nothing is written", ctx do
      own = reportable_publication_fixture(ctx.reporter)

      assert {:error, :not_found} = submit(ctx.scope, own, report_params())
      assert Repo.aggregate(Report, :count) == 0
      refute_enqueued(worker: ForwardReport)
    end
  end

  describe "submit/4 on a publication that changed" do
    defp set_status(publication, status) do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: status,
          team_prior_status: if(status == :withdrawn_by_team, do: :published),
          withdrawn_at: if(status == :published, do: nil, else: DateTime.utc_now())
        ]
      )
    end

    test "withdrawn by the author or by the team is unavailable and writes nothing", ctx do
      for status <- [:withdrawn_by_author, :withdrawn_by_team] do
        set_status(ctx.publication, status)

        assert {:error, :unavailable} = submit(ctx.scope, ctx.publication, report_params())
        assert Repo.aggregate(Report, :count) == 0
        refute_enqueued(worker: ForwardReport)
      end
    end

    test "an updated publication is accepted and the snapshot reflects it", ctx do
      Repo.update_all(from(p in Publication, where: p.id == ^ctx.publication.id),
        set: [title: "Retitled plan"]
      )

      assert {:ok, report} = submit(ctx.scope, ctx.publication, report_params())
      assert Repo.get!(Report, report.id).publication_title == "Retitled plan"
    end

    test "a submit racing a withdraw never leaves a report on a non-published publication",
         ctx do
      parent = self()

      tasks = [
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
          submit(ctx.scope, ctx.publication, report_params())
        end),
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
          set_status(ctx.publication, :withdrawn_by_author)
        end)
      ]

      [result, _] = Enum.map(tasks, &Task.await/1)

      case result do
        {:ok, %Report{}} -> assert Repo.aggregate(Report, :count) == 1
        {:error, :unavailable} -> assert Repo.aggregate(Report, :count) == 0
      end

      assert Repo.get!(Publication, ctx.publication.id).status == :withdrawn_by_author
    end

    test "the report is kept after withdraw and republish and still counts as reported", ctx do
      assert {:ok, %Report{}} = submit(ctx.scope, ctx.publication, report_params())

      set_status(ctx.publication, :withdrawn_by_author)
      assert Repo.aggregate(Report, :count) == 1
      assert Reports.reported?(ctx.scope, ctx.publication.id)

      set_status(ctx.publication, :published)
      assert Reports.reported?(ctx.scope, ctx.publication.id)
      assert {:ok, :already_reported} = submit(ctx.scope, ctx.publication, report_params())
      assert Repo.aggregate(Report, :count) == 1
    end
  end
end
