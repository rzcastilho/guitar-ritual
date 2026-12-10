defmodule GuitarRitual.Accounts.SignInMonitorTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias GuitarRitual.Accounts.SignInMonitor

  @start ~U[2026-12-07 12:00:00Z]

  setup do
    monitor = start_supervised!({SignInMonitor, name: nil, threshold: 10, window: {15, :minute}})
    %{monitor: monitor}
  end

  defp record(monitor, count, category \\ :provider_error, offset \\ 0) do
    capture_log([level: :error], fn ->
      for i <- 1..count do
        SignInMonitor.record_failure(monitor, category, DateTime.add(@start, offset + i))
      end
    end)
  end

  defp alerts(log), do: log |> String.split("sign_in_failure_spike") |> length() |> Kernel.-(1)

  test "eleven counted failures in the window raise exactly one alert", %{monitor: monitor} do
    log = record(monitor, 11)
    assert alerts(log) == 1
    assert log =~ "[error]"
  end

  # The test formatter prints no custom metadata, so read the event itself.
  test "the alert carries only the allow-listed metadata", %{monitor: monitor} do
    test_pid = self()
    id = :"spike_capture_#{System.unique_integer([:positive])}"

    :ok =
      :logger.add_handler(id, __MODULE__, %{
        config: %{pid: test_pid},
        filters: [],
        level: :error
      })

    on_exit(fn -> :logger.remove_handler(id) end)

    record(monitor, 11)

    assert_receive {:logged, %{msg: {:string, _}, meta: meta}}
    assert meta.event == "sign_in_failure_spike"
    assert meta.alert == true
    assert meta.count == 11
    assert meta.window_seconds == 900
  end

  @doc false
  def log(%{meta: %{event: "sign_in_failure_spike"}} = event, %{config: %{pid: pid}}),
    do: send(pid, {:logged, event})

  def log(_event, _config), do: :ok

  # The captured log also holds errors that async tests elsewhere log at the same time, so
  # count the alerts instead of expecting an empty log.
  test "ten failures raise none", %{monitor: monitor} do
    assert alerts(record(monitor, 10)) == 0
  end

  test "every counted category counts", %{monitor: monitor} do
    first = record(monitor, 4, :provider_error)
    second = record(monitor, 4, :rejected, 10)
    third = record(monitor, 3, :account_error, 20)
    assert alerts(first <> second <> third) == 1
  end

  test "failures further apart than the window never add up", %{monitor: monitor} do
    log =
      capture_log([level: :error], fn ->
        for i <- 0..30 do
          SignInMonitor.record_failure(monitor, :rejected, DateTime.add(@start, i * 100))
        end
      end)

    assert log == ""
  end

  test "cancels are not counted", %{monitor: monitor} do
    assert_raise FunctionClauseError, fn ->
      apply(SignInMonitor, :record_failure, [monitor, :canceled])
    end
  end

  test "a continuing spike alerts once", %{monitor: monitor} do
    assert alerts(record(monitor, 30)) == 1
  end

  test "it re-arms after a full quiet window", %{monitor: monitor} do
    assert alerts(record(monitor, 11)) == 1

    # Still within the window of the spike: stays quiet
    assert alerts(record(monitor, 11, :rejected, 100)) == 0

    # A full quiet window later a new spike alerts again
    assert alerts(record(monitor, 11, :rejected, 2_000)) == 1
  end
end
