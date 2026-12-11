defmodule FretmonkWeb.TeamMetricsJSON do
  @moduledoc "JSON bodies of the team metrics API (contracts/team-metrics-api.md)."

  def index(%{signals: signals}) do
    %{
      as_of: Date.to_iso8601(signals.as_of),
      consistency: %{
        weeks:
          Enum.map(signals.consistency.weeks, fn w ->
            %{
              week_start: Date.to_iso8601(w.week_start),
              sessions: w.sessions,
              active_users: w.active_users,
              sessions_per_active_user: number(w.sessions_per_active_user)
            }
          end)
      },
      tempo_progress: %{
        pairs: signals.tempo_progress.pairs,
        mean_percent: number(signals.tempo_progress.mean_percent),
        median_percent: number(signals.tempo_progress.median_percent)
      },
      retention: %{
        cohorts:
          Enum.map(signals.retention.cohorts, fn c ->
            %{
              month: month(c.month),
              cohort_size: c.cohort_size,
              matured: c.matured,
              retained: c.retained,
              retention_percent: number(c.retention_percent)
            }
          end)
      },
      growth: %{
        months: Enum.map(signals.growth.months, &%{month: month(&1.month), accounts: &1.accounts})
      }
    }
  end

  def unavailable(_assigns), do: %{error: "unavailable"}

  defp month(%Date{year: year, month: month}) do
    "#{year}-#{month |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end

  defp number(nil), do: nil
  defp number(%Decimal{} = decimal), do: Decimal.to_float(decimal)
end
