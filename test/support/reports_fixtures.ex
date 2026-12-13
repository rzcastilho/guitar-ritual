defmodule Fretmonk.ReportsFixtures do
  @moduledoc "Test helpers for reporting publications."

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.Scope
  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Reports.Report

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.PublicationsFixtures, only: [publication_fixture: 1]

  @doc "A published publication by a new user other than any reporter; returns the `Publication`."
  def reportable_publication_fixture(author \\ user_fixture()),
    do: publication_fixture(scope_fixture(author))

  @doc "Valid report form params; `overrides` replace single keys."
  def report_params(overrides \\ %{}) do
    Map.merge(
      %{"reason" => "inappropriate_content", "comment" => "Not suitable for the gallery."},
      Map.new(overrides, fn {k, v} -> {to_string(k), v} end)
    )
  end

  @doc """
  Inserts a report row of `reporter` (default: a new user) on `publication` (default: a new
  one). Accepts `:reason`, `:comment`, `:inserted_at` and `:forwarded_at` overrides.
  """
  def report_fixture(reporter \\ user_fixture(), publication \\ nil, overrides \\ []) do
    publication = publication || reportable_publication_fixture()
    publication = Repo.preload(publication, :user)

    %Report{
      id: Ecto.UUID.generate(),
      publication_id: publication.id,
      reporter_id: reporter.id,
      reporter_name: Accounts.display_name(reporter),
      publication_title: publication.title,
      publication_url: "https://fretmonk.test/gallery/publications/#{publication.id}",
      author_name: Accounts.display_name(publication.user),
      inserted_at: Keyword.get(overrides, :inserted_at, DateTime.utc_now()),
      forwarded_at: Keyword.get(overrides, :forwarded_at)
    }
    |> Report.create_changeset(%{
      reason: Keyword.get(overrides, :reason, :inappropriate_content),
      comment: Keyword.get(overrides, :comment, "Not suitable for the gallery.")
    })
    |> Repo.insert!()
  end

  @doc "A team-channel payload (contracts/team-channel.md) for `report`, built by hand."
  def payload_fixture(%Report{} = report, %Publication{} = publication) do
    %{
      "type" => "publication_report",
      "version" => 1,
      "report_id" => report.id,
      "submitted_at" => report.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      "publication" => %{
        "id" => publication.id,
        "title" => report.publication_title,
        "url" => report.publication_url
      },
      "author" => %{"id" => publication.user_id, "name" => report.author_name},
      "reason" => %{
        "code" => Atom.to_string(report.reason),
        "label" => Report.reason_label_en(report.reason)
      },
      "comment" => %{"content_type" => "text/plain", "text" => report.comment || "none"},
      "reporter" => %{"id" => report.reporter_id, "name" => report.reporter_name}
    }
  end

  @doc "The scope of a new user, for reporting."
  def reporter_scope_fixture, do: %Scope{user: user_fixture(), session_id: Ecto.UUID.generate()}

  @doc false
  def now, do: Clock.utc_now()
end
