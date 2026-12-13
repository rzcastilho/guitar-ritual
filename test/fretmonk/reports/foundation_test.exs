defmodule Fretmonk.Reports.FoundationTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.ReportsFixtures

  alias Fretmonk.Reports
  alias Fretmonk.Reports.BacklogAlert

  test "report row is stored and reported?/2 sees it" do
    reporter = Fretmonk.AccountsFixtures.user_fixture()
    publication = reportable_publication_fixture()
    refute Reports.reported?(scope_fixture(reporter), publication.id)
    report = report_fixture(reporter, publication)
    assert report.reason == :inappropriate_content
    assert Reports.reported?(scope_fixture(reporter), publication.id)
    refute Reports.reported?(scope_fixture(reporter), "nope")
  end

  test "form trims and normalizes the comment, requires a reason" do
    cs = Reports.change_form(%{"reason" => "other", "comment" => "   "})
    assert cs.valid?
    assert Ecto.Changeset.get_field(cs, :comment) == nil
    refute Reports.change_form(%{}).valid?

    long = Reports.change_form(%{"reason" => "other", "comment" => String.duplicate("a", 1001)})
    assert {"report.error.comment_too_long", _} = long.errors[:comment]
  end

  test "backlog alert row is seeded" do
    assert %BacklogAlert{id: 1, alerted_at: nil} = Repo.get!(BacklogAlert, 1)
  end
end
