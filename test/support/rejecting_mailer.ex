defmodule Fretmonk.Reminders.RejectingMailer do
  @moduledoc """
  A Swoosh adapter for tests that answers like the sending service refusing an address for good:
  `{:error, {422, %{"ErrorCode" => code}}}`, with `code` from the adapter config (default `406`).
  """
  use Swoosh.Adapter

  @impl Swoosh.Adapter
  def deliver(_email, config),
    do: {:error, {422, %{"ErrorCode" => Keyword.get(config, :code, 406)}}}
end
