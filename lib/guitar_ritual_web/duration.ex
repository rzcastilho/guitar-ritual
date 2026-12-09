defmodule GuitarRitualWeb.Duration do
  @moduledoc """
  Formats a number of minutes for display: "45 min", "1 h", "4 h 5 min" (same texts as the
  client catalog keys `plan.minutes`, `plan.hours`, `plan.hours_minutes`).
  """
  use Gettext, backend: GuitarRitualWeb.Gettext

  @doc """
  Formats a positive whole number of minutes.

      iex> GuitarRitualWeb.Duration.format_minutes(45)
      "45 min"
  """
  @spec format_minutes(non_neg_integer()) :: String.t()
  def format_minutes(minutes) when is_integer(minutes) and minutes >= 0 do
    hours = div(minutes, 60)
    rest = rem(minutes, 60)

    cond do
      hours == 0 -> minutes_text(rest)
      rest == 0 -> hours_text(hours)
      true -> gettext("plan.hours_minutes", hours: hours_text(hours), minutes: minutes_text(rest))
    end
  end

  defp minutes_text(count),
    do: ngettext("plan.minutes.one", "plan.minutes.other", count, count: count)

  defp hours_text(count), do: ngettext("plan.hours.one", "plan.hours.other", count, count: count)
end
