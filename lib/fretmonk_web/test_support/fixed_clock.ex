# Compiled only where the test-only routes exist (test, e2e).
if Application.compile_env(:fretmonk, :test_routes, false) do
  defmodule FretmonkWeb.TestSupport.FixedClock do
    @moduledoc """
    A `Fretmonk.Clock` source whose time the browser suite fixes through
    `POST /__test__/reminders/clock` (contracts/http-routes.md § 6).
    """

    @doc "Fixes the clock to `datetime`, or restores the real one with `nil`."
    def set(nil) do
      Application.delete_env(:fretmonk, :clock)
      Application.delete_env(:fretmonk, :fixed_now)
    end

    def set(%DateTime{} = datetime) do
      Application.put_env(:fretmonk, :fixed_now, datetime)
      Application.put_env(:fretmonk, :clock, __MODULE__)
    end

    @doc false
    def utc_now, do: Application.fetch_env!(:fretmonk, :fixed_now)
  end
end
