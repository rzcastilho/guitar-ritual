defmodule GuitarRitual.Exercises.FaultInjectionTest do
  # The seams live in :persistent_term, so this file does not run concurrently.
  use ExUnit.Case, async: false

  alias GuitarRitual.Exercises.FaultInjection

  # contracts/live-events.md § 6

  test "fail_next!({:load, screen}) raises DBConnection.ConnectionError once" do
    key = {:load, "exercises"}
    assert FaultInjection.maybe_fail!(key) == :ok

    FaultInjection.fail_next!(key)
    assert_raise DBConnection.ConnectionError, fn -> FaultInjection.maybe_fail!(key) end
    assert FaultInjection.maybe_fail!(key) == :ok
  end

  test "the :exercise_delete seam fails once and leaves the save seam alone" do
    assert FaultInjection.maybe_fail!(:exercise_delete) == :ok

    FaultInjection.fail_next!(:exercise_delete)
    assert FaultInjection.maybe_fail!() == :ok

    assert_raise DBConnection.ConnectionError, fn ->
      FaultInjection.maybe_fail!(:exercise_delete)
    end

    assert FaultInjection.maybe_fail!(:exercise_delete) == :ok
  end

  test "a load seam does not fire for another screen" do
    FaultInjection.fail_next!({:load, "plan"})
    assert FaultInjection.maybe_fail!({:load, "exercises"}) == :ok

    assert_raise DBConnection.ConnectionError, fn ->
      FaultInjection.maybe_fail!({:load, "plan"})
    end
  end

  test "maybe_delay!({:load, screen}) sleeps once for the armed time" do
    key = {:load, "practice"}
    {fast, :ok} = :timer.tc(fn -> FaultInjection.maybe_delay!(key) end, :millisecond)
    assert fast < 50

    FaultInjection.delay_next!(key, 80)
    {slow, _} = :timer.tc(fn -> FaultInjection.maybe_delay!(key) end, :millisecond)
    assert slow >= 80

    {again, :ok} = :timer.tc(fn -> FaultInjection.maybe_delay!(key) end, :millisecond)
    assert again < 50
  end
end
