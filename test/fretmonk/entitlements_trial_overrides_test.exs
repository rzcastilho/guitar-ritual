defmodule Fretmonk.EntitlementsTrialOverridesTest do
  # Changes the application environment, so it cannot run beside other tests.
  use ExUnit.Case, async: false

  alias Fretmonk.Entitlements

  setup do
    previous = Application.get_env(:fretmonk, Entitlements)
    on_exit(fn -> Application.put_env(:fretmonk, Entitlements, previous) end)
    :ok
  end

  test "each trial value follows the configuration" do
    Application.put_env(
      :fretmonk,
      Entitlements,
      Keyword.merge(Application.get_env(:fretmonk, Entitlements),
        trial_days: 30,
        trial_notice_hours: 48,
        session_bound_ms: 60_000,
        conversion_window_days: 3,
        email_retry_window_hours: 6
      )
    )

    assert Entitlements.trial_days() == 30
    assert Entitlements.trial_notice_hours() == 48
    assert Entitlements.session_bound_ms() == 60_000
    assert Entitlements.conversion_window_days() == 3
    assert Entitlements.email_retry_window_hours() == 6
  end

  test "an unconfigured value falls back to its default" do
    Application.put_env(:fretmonk, Entitlements, [])

    assert Entitlements.trial_days() == 14
    assert Entitlements.trial_notice_hours() == 72
    assert Entitlements.session_bound_ms() == 14_400_000
    assert Entitlements.conversion_window_days() == 7
    assert Entitlements.email_retry_window_hours() == 24
  end
end
