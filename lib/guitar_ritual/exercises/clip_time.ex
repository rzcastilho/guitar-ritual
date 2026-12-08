defmodule GuitarRitual.Exercises.ClipTime do
  @moduledoc """
  The `m:ss` time grammar of clip start and end (research.md R-08).

  Minutes are unbounded in display; input is limited to 720:00 (43 200 s).
  """

  @max_seconds 43_200
  # More than 7 minute digits can never be ≤ 720:00, so they are refused unconverted.
  @max_minute_digits 7

  @doc "Parses `m:ss` into whole seconds."
  @spec parse(String.t()) :: {:ok, non_neg_integer()} | {:error, :format | :too_long}
  def parse(input) when is_binary(input) do
    case Regex.run(~r/\A(\d+):([0-5]\d)\z/, String.trim(input)) do
      [_, minutes, _seconds] when byte_size(minutes) > @max_minute_digits ->
        {:error, :too_long}

      [_, minutes, seconds] ->
        total = String.to_integer(minutes) * 60 + String.to_integer(seconds)
        if total > @max_seconds, do: {:error, :too_long}, else: {:ok, total}

      nil ->
        {:error, :format}
    end
  end

  @doc "Formats seconds as `m:ss` (minutes are not wrapped into hours)."
  @spec format(non_neg_integer()) :: String.t()
  def format(seconds) when is_integer(seconds) and seconds >= 0 do
    "#{div(seconds, 60)}:#{seconds |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end

  @doc "The interval `start–end` (U+2013)."
  @spec interval(non_neg_integer(), non_neg_integer()) :: String.t()
  def interval(start_seconds, end_seconds),
    do: format(start_seconds) <> "–" <> format(end_seconds)

  @doc "The duration `end - start` as `m:ss`."
  @spec duration(non_neg_integer(), non_neg_integer()) :: String.t()
  def duration(start_seconds, end_seconds), do: format(end_seconds - start_seconds)
end
