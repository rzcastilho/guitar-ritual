defmodule Fretmonk.Clock do
  @moduledoc """
  The current time, from an overridable source so tests can age sessions (R-11).

  `config :fretmonk, :clock, MyClock` selects a module exposing `utc_now/0`.
  """

  @doc "Current UTC time, truncated to seconds."
  def utc_now do
    :fretmonk
    |> Application.get_env(:clock, DateTime)
    |> then(& &1.utc_now())
    |> DateTime.truncate(:second)
  end
end
