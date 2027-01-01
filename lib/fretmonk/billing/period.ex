defmodule Fretmonk.Billing.Period do
  @moduledoc """
  Calendar arithmetic of a paid period (R-06): one month or one year later, at the same instant of
  day, with the day clamped to the last day of a shorter month (31 Jan → 28/29 Feb, 29 Feb + 1 year
  → 28 Feb).
  """

  @type plan :: :monthly | :yearly

  @doc "`at` plus one period of `plan`, in UTC."
  @spec add(DateTime.t(), plan()) :: DateTime.t()
  def add(%DateTime{} = at, :monthly), do: shift_months(at, 1)
  def add(%DateTime{} = at, :yearly), do: shift_months(at, 12)

  defp shift_months(%DateTime{year: year, month: month, day: day} = at, months) do
    index = year * 12 + (month - 1) + months
    new_year = div(index, 12)
    new_month = rem(index, 12) + 1
    new_day = min(day, Calendar.ISO.days_in_month(new_year, new_month))

    %{at | year: new_year, month: new_month, day: new_day}
  end
end
