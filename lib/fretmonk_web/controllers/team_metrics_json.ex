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
      },
      feature_use: %{
        weeks:
          Enum.map(signals.feature_use.weeks, fn w ->
            %{
              week_start: Date.to_iso8601(w.week_start),
              active_accounts: w.active_accounts,
              features:
                Enum.map(w.features, fn f ->
                  %{
                    feature: f.feature,
                    accounts: f.accounts,
                    share_percent: number(f.share_percent)
                  }
                end)
            }
          end)
      },
      tiers: tiers(signals.tiers)
    }
  end

  defp tiers(%{accounts: accounts, trials: trials}) do
    %{
      accounts: Map.take(accounts, [:on_trial, :free, :pro_subscribed, :pro_other, :total]),
      trials: Map.new(trials, fn {origin, counts} -> {origin, trial_figures(counts)} end)
    }
  end

  defp trial_figures(%{conversion_share: share} = counts) do
    %{
      decided: counts.decided,
      undecided: counts.undecided,
      converted: counts.converted,
      conversion_share: conversion_share(share)
    }
  end

  defp conversion_share(nil), do: %{available: false, percent: nil}

  defp conversion_share(%Decimal{} = share),
    do: %{available: true, percent: Decimal.to_string(share, :normal)}

  def unavailable(_assigns), do: %{error: "unavailable"}

  defp month(%Date{year: year, month: month}) do
    "#{year}-#{month |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end

  defp number(nil), do: nil
  defp number(%Decimal{} = decimal), do: Decimal.to_float(decimal)
end
