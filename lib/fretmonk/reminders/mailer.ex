defmodule Fretmonk.Reminders.Mailer do
  @moduledoc """
  The mail hand-over of the reminder emails (research R-01). The adapter is chosen by
  configuration: Postmark in production with credentials, `NotConfigured` in production
  without them, `FakeMailbox` in dev and the browser suite, `Swoosh.Adapters.Test` in ExUnit.
  """
  use Swoosh.Mailer, otp_app: :fretmonk
end
