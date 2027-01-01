defmodule Fretmonk.LaunchHelpers do
  @moduledoc """
  Test helpers for opening sales and counting what an opening sends (spec 072).

  `open_sales_fixture/1` opens sales the way the team does, with every precondition met (the test
  configuration already carries the four prices, the seller name and `:cancel_in_product`).
  `emails_sent/0` and `enqueued_count/2` count the emails delivered to the calling test process
  (Swoosh's test adapter) and the jobs waiting in Oban (`testing: :manual`).
  """
  import ExUnit.Assertions, only: [assert: 2]

  alias Fretmonk.Billing.Sales

  @doc """
  Opens sales at `:now` (default the current time) by `:by` (default `"test"`) and returns the
  result of `Fretmonk.Billing.Launch.open/1`. The preconditions are asserted, not forced: an
  unset price or seller fails here, where the cause is, and not in a later assertion. Extra
  options are passed through.
  """
  @spec open_sales_fixture(keyword()) :: term()
  def open_sales_fixture(opts \\ []) do
    assert Sales.openable?(), "sales are not openable: prices, seller name or cancel_in_product"

    opts =
      Keyword.merge(
        [by: "test", terms_published: true, test_purchase_passed: true],
        opts
      )

    # Resolved at runtime: the module is written by the story that owns the action (US2).
    apply(Fretmonk.Billing.Launch, :open, [opts])
  end

  @doc "Takes every email delivered to the calling process so far and returns them."
  @spec emails_sent() :: [Swoosh.Email.t()]
  def emails_sent, do: drain([])

  defp drain(acc) do
    receive do
      {:email, email} -> drain([email | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @doc "How many jobs of `worker` wait in Oban, optionally only those whose args include `args`."
  @spec enqueued_count(module(), map()) :: non_neg_integer()
  def enqueued_count(worker, args \\ %{}) do
    [repo: Fretmonk.Repo, worker: worker, args: args]
    |> Oban.Testing.all_enqueued()
    |> length()
  end
end
