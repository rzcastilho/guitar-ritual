defmodule Fretmonk.Reminders.NotConfigured do
  @moduledoc """
  The production adapter when no sending credentials are set (contracts/contexts.md § 3): every
  send is a temporary error, so the app still boots and a reminder is dropped after 2 hours
  instead of being lost silently or counted against the address.
  """
  use Swoosh.Adapter

  @impl true
  def deliver(_email, _config), do: {:error, :email_not_configured}
end
