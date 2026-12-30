defmodule Fretmonk.Reminders.Schedule do
  @moduledoc """
  The pure schedule math of the reminders (research R-05): the due instant of a local date and
  the local date of an instant, both in the account's saved IANA zone.
  """

  @doc """
  The UTC instant at which `date` at `time` happens in `zone`. A time that does not exist
  (clock moved forward) is the first moment after the gap; a repeated time (clock moved back)
  is its first occurrence (FR-012).
  """
  @spec due_at(Date.t(), Time.t(), String.t()) :: DateTime.t()
  def due_at(%Date{} = date, %Time{} = time, zone) when is_binary(zone) do
    local =
      case DateTime.new(date, time, zone, Tz.TimeZoneDatabase) do
        {:ok, datetime} -> datetime
        {:gap, _just_before, just_after} -> just_after
        {:ambiguous, first, _second} -> first
      end

    DateTime.shift_zone!(local, "Etc/UTC", Tz.TimeZoneDatabase)
  end

  @doc "The calendar date of `instant` in `zone`."
  @spec local_date(DateTime.t(), String.t()) :: Date.t()
  def local_date(%DateTime{} = instant, zone) when is_binary(zone) do
    instant
    |> DateTime.shift_zone!(zone, Tz.TimeZoneDatabase)
    |> DateTime.to_date()
  end
end
