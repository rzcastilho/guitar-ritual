defmodule Mix.Tasks.Sales.Open do
  @shortdoc "Opens Pro sales and starts every account's 14-day trial"
  @moduledoc """
  Opens sales (spec 072). Refuses, naming what is missing and changing nothing, unless the prices,
  the seller name and in-product cancelling are in place and both statements are given. Safe to
  run again.

      mix sales.open --by "Name" --terms-published --test-purchase-passed

  Exits with status 1 when refused.
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, _argv, _invalid} =
      OptionParser.parse(args,
        strict: [by: :string, terms_published: :boolean, test_purchase_passed: :boolean]
      )

    Mix.Task.run("app.start")

    case Fretmonk.Release.open_sales(opts) do
      :ok -> :ok
      {:error, :refused} -> exit({:shutdown, 1})
    end
  end
end
