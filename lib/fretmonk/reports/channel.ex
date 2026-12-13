defmodule Fretmonk.Reports.Channel do
  @moduledoc """
  The team channel a report is forwarded to (contracts/contexts.md § 2).

  `config :fretmonk, Fretmonk.Reports, channel: Module` selects the implementation.
  """

  @callback deliver(payload :: map()) :: :ok | {:error, term()}

  @doc "Delivers `payload` through the configured channel."
  @spec deliver(map()) :: :ok | {:error, term()}
  def deliver(payload) do
    :fretmonk
    |> Application.get_env(Fretmonk.Reports, [])
    |> Keyword.get(:channel, __MODULE__.Http)
    |> then(& &1.deliver(payload))
  end
end
