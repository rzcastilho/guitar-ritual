defmodule Mix.Tasks.Sales.Close do
  @shortdoc "Closes Pro sales and pauses running trials"
  @moduledoc """
  Closes sales again (spec 072): running trials pause with their days left and every account is
  Pro. Safe to run again.

      mix sales.close --by "Name"
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, _argv, _invalid} = OptionParser.parse(args, strict: [by: :string])

    Mix.Task.run("app.start")
    Fretmonk.Release.close_sales(opts)
    :ok
  end
end
