defmodule Mix.Tasks.Sales.Status do
  @shortdoc "Shows whether sales are open, and the trials and emails per state"
  @moduledoc """
  Prints whether sales are open, when they first opened, the trials per state and the
  announcement and ending emails per state (`pending`, `sent`, `failed`).

      mix sales.status
  """
  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")
    Fretmonk.Release.sales_status()
    :ok
  end
end
