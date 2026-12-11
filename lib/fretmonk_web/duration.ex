defmodule FretmonkWeb.Duration do
  @moduledoc """
  The server's one formatter for durations (`04-patterns.md` § 5.3; constitution VIII, rule 3).

  - A block duration is a number and "min": "15 min", "90 min".
  - A total is "45 min" below an hour and hours, "h" and two-digit minutes from an hour on:
    "1h 00", "3h 05".

  The client twin is `formatTotal` / `formatBlock` in `assets/js/i18n/format.ts`; both read the
  same catalog texts (`duration.minutes`, `duration.hours`).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  @doc """
  Formats a block duration.

      iex> FretmonkWeb.Duration.format_block(15)
      "15 min"
  """
  @spec format_block(non_neg_integer()) :: String.t()
  def format_block(minutes) when is_integer(minutes) and minutes >= 0,
    do: ngettext("duration.minutes.one", "duration.minutes.other", minutes, count: minutes)

  @doc """
  Formats a total (a day, a week, a plan).

      iex> FretmonkWeb.Duration.format_total(195)
      "3h 15"
  """
  @spec format_total(non_neg_integer()) :: String.t()
  def format_total(minutes) when is_integer(minutes) and minutes < 60, do: format_block(minutes)

  def format_total(minutes) when is_integer(minutes) do
    gettext("duration.hours",
      hours: div(minutes, 60),
      minutes: minutes |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    )
  end
end
