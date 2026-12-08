defmodule GuitarRitual.Clock do
  @moduledoc """
  The current time, from an overridable source so tests can age sessions (R-11).

  `config :guitar_ritual, :clock, MyClock` selects a module exposing `utc_now/0`.
  """

  @doc "Current UTC time, truncated to seconds."
  def utc_now do
    :guitar_ritual
    |> Application.get_env(:clock, DateTime)
    |> then(& &1.utc_now())
    |> DateTime.truncate(:second)
  end
end
