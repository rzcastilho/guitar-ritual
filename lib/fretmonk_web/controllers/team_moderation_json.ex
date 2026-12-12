defmodule FretmonkWeb.TeamModerationJSON do
  @moduledoc "JSON bodies of the team moderation API (contracts/team-moderation-api.md)."

  @doc "The publication representation: its id and moderation state."
  def publication(%{id: id, state: state}), do: %{id: id, state: state}

  @doc "ISO 8601 UTC with microseconds."
  def timestamp(%DateTime{} = at) do
    at |> DateTime.shift_zone!("Etc/UTC") |> DateTime.to_iso8601() |> pad_micro()
  end

  def timestamp(nil), do: nil

  defp pad_micro(iso) do
    case Regex.run(~r/\.(\d+)Z\z/, iso) do
      [_, frac] ->
        String.replace(iso, "." <> frac <> "Z", "." <> String.pad_trailing(frac, 6, "0") <> "Z")

      nil ->
        String.replace(iso, "Z", ".000000Z")
    end
  end

  @doc "Body of a withdraw or restore."
  def operation(%{result: result}) do
    %{
      publication: publication(result.publication),
      outcome: result.outcome,
      prior_state: result.prior_state,
      record_id: result.record_id
    }
  end

  @doc "Body of the reports reading: no field carries an email address."
  def reports(%{data: %{publication: pub, reports: reports, record_id: record_id}}) do
    %{
      publication: %{
        id: pub.id,
        state: pub.state,
        title: pub.title,
        author: pub.author
      },
      reports: Enum.map(reports, &report/1),
      record_id: record_id
    }
  end

  defp report(report) do
    %{
      id: report.id,
      reason: report.reason,
      reason_label: report.reason_label,
      comment: report.comment,
      reporter: report.reporter,
      submitted_at: timestamp(report.submitted_at),
      forwarded: report.forwarded
    }
  end

  @doc "Body of the records listing."
  def records(%{page: %{records: records, next_cursor: next_cursor}}) do
    %{records: Enum.map(records, &record/1), next_cursor: next_cursor}
  end

  def not_found(_assigns), do: %{error: "publication_not_found"}

  def errors(%{errors: errors}), do: %{errors: errors}

  defp record(record) do
    %{
      id: record.id,
      occurred_at: timestamp(record.occurred_at),
      action: record.action,
      outcome: record.outcome,
      refusal: record.refusal,
      identity_label: record.identity_label,
      publication_id: record.publication_id,
      prior_state: record.prior_state,
      resulting_state: record.resulting_state,
      reason: record.reason
    }
  end

  def unavailable(_assigns), do: %{error: "unavailable"}
end
