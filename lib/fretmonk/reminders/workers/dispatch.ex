defmodule Fretmonk.Reminders.Workers.Dispatch do
  @moduledoc """
  The per-minute scan (research R-04): for every enabled, not stopped setting, finds the dates
  (today and yesterday in the saved zone) whose reminder is due, still inside its two-hour
  window, armed, and not handled yet, and enqueues one `Deliver` job for each.
  """
  use Oban.Worker, queue: :reminders, unique: [period: 50]

  import Ecto.Query

  alias Fretmonk.Clock
  alias Fretmonk.Reminders.{Day, Schedule, Settings}
  alias Fretmonk.Reminders.Workers.Deliver
  alias Fretmonk.Repo

  @window_seconds 2 * 60 * 60

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    now = Clock.utc_now()

    due =
      from(s in Settings, where: s.enabled and is_nil(s.stopped_reason))
      |> Repo.all(log: false)
      |> Enum.flat_map(&due_dates(&1, now))

    due
    |> reject_handled()
    |> Enum.each(fn {settings, date, due_at} ->
      # One by one: `Oban.insert_all/1` does not apply the worker's uniqueness, and a second scan
      # must not queue a second job for the same account and date.
      %{user_id: settings.user_id, date: Date.to_iso8601(date), due_at: due_at}
      |> Deliver.new()
      |> Oban.insert()
    end)

    :ok
  end

  # The dates of `settings` whose reminder may be sent now.
  defp due_dates(%Settings{} = settings, now) do
    today = Schedule.local_date(now, settings.time_zone)

    for date <- [Date.add(today, -1), today],
        due_at = Schedule.due_at(date, settings.time_of_day, settings.time_zone),
        DateTime.compare(due_at, now) != :gt,
        DateTime.compare(now, DateTime.add(due_at, @window_seconds)) == :lt,
        DateTime.compare(due_at, settings.armed_at) == :gt do
      {settings, date, due_at}
    end
  end

  defp reject_handled([]), do: []

  defp reject_handled(candidates) do
    user_ids = candidates |> Enum.map(fn {settings, _, _} -> settings.user_id end) |> Enum.uniq()
    dates = candidates |> Enum.map(fn {_, date, _} -> date end) |> Enum.uniq()

    handled =
      from(d in Day,
        where: d.user_id in ^user_ids and d.date in ^dates,
        select: {d.user_id, d.date}
      )
      |> Repo.all(log: false)
      |> MapSet.new()

    Enum.reject(candidates, fn {settings, date, _} ->
      MapSet.member?(handled, {settings.user_id, date})
    end)
  end
end
