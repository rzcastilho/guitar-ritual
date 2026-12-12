defmodule Fretmonk.Repo.Migrations.CreatePublicationReports do
  use Ecto.Migration

  def up do
    create table(:publication_reports, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :publication_id, references(:publications, type: :binary_id, on_delete: :delete_all),
        null: false

      add :reporter_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :reporter_name, :text
      add :reason, :text, null: false
      add :comment, :text
      add :publication_title, :text, null: false
      add :publication_url, :text, null: false
      add :author_name, :text, null: false
      add :forwarded_at, :utc_datetime_usec
      add :inserted_at, :utc_datetime_usec, null: false
    end

    create constraint(:publication_reports, :publication_reports_reason_valid,
             check:
               "reason IN ('inappropriate_content','copyright','broken_or_malicious_link','other')"
           )

    create constraint(:publication_reports, :publication_reports_comment_length,
             check: "comment IS NULL OR char_length(comment) <= 1000"
           )

    create unique_index(:publication_reports, [:publication_id, :reporter_id],
             name: :publication_reports_publication_id_reporter_id_index
           )

    create index(:publication_reports, [:inserted_at],
             where: "forwarded_at IS NULL",
             name: :publication_reports_pending_index
           )

    create index(:publication_reports, [:reporter_id, :inserted_at],
             name: :publication_reports_reporter_id_inserted_at_index
           )

    create table(:report_backlog_alerts, primary_key: false) do
      add :id, :smallint, primary_key: true
      add :alerted_at, :utc_datetime_usec
    end

    create constraint(:report_backlog_alerts, :report_backlog_alerts_single_row, check: "id = 1")

    execute("INSERT INTO report_backlog_alerts (id) VALUES (1)", "")
  end

  def down do
    drop table(:report_backlog_alerts)
    drop table(:publication_reports)
  end
end
