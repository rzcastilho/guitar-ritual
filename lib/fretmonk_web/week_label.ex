defmodule FretmonkWeb.WeekLabel do
  @moduledoc """
  The Monday-to-Sunday week label on the Progress screen, visible (short months) and
  accessible (long months). Month names come from Gettext msgids only (research.md R-07).
  """

  @doc "The short label, e.g. `Nov 24 – 30` or `24 – 30 de nov.`."
  @spec visible(Date.t(), Date.t()) :: String.t()
  def visible(monday, today), do: build("label", :short, monday, today)

  @doc "The spoken sentence, e.g. `Week of November 24 to 30`."
  @spec accessible(Date.t(), Date.t()) :: String.t()
  def accessible(monday, today), do: build("a11y", :long, monday, today)

  defp build(group, style, monday, today) do
    sunday = Date.add(monday, 6)

    same_month? = monday.month == sunday.month and monday.year == sunday.year
    with_year? = monday.year != today.year or sunday.year != today.year

    kind =
      cond do
        same_month? and with_year? -> "same_month_year"
        same_month? -> "same_month"
        with_year? -> "cross_year"
        true -> "cross_month"
      end

    Gettext.gettext(
      FretmonkWeb.Gettext,
      "progress.week.#{group}.#{kind}",
      %{
        month: month(style, monday),
        start_month: month(style, monday),
        end_month: month(style, sunday),
        start: monday.day,
        end: sunday.day,
        year: monday.year,
        start_year: monday.year,
        end_year: sunday.year
      }
    )
  end

  defp month(style, %Date{month: month}),
    do: Gettext.gettext(FretmonkWeb.Gettext, "progress.month.#{style}.#{month}")
end
