defmodule FretmonkWeb.PublicPlanLimiterTest do
  @moduledoc """
  The sliding-window limit of the plan pages (spec 059, US6, data-model.md § 4): the clock is
  passed in, so no test waits.
  """
  use ExUnit.Case, async: false

  alias FretmonkWeb.PublicPlanLimiter

  @limit 60
  @window_us 60_000_000
  @a {203, 0, 113, 1}
  @b {203, 0, 113, 2}
  @t0 1_000_000_000

  setup do
    # The application starts the limiter; the table is shared, so every test starts empty.
    PublicPlanLimiter.reset()
    on_exit(&PublicPlanLimiter.reset/0)
    :ok
  end

  defp open(address, times, at \\ @t0) do
    for i <- 1..times, do: PublicPlanLimiter.hit(address, at + i)
  end

  test "allows the limit and refuses the next opening with a retry hint" do
    assert Enum.all?(open(@a, @limit), &(&1 == :ok))

    assert {:limited, retry_after} = PublicPlanLimiter.hit(@a, @t0 + @limit + 1)
    assert retry_after in 1..60
  end

  test "the retry hint is the time until the oldest opening leaves the window, at least 1" do
    open(@a, @limit)

    assert {:limited, 60} = PublicPlanLimiter.hit(@a, @t0 + 1)
    assert {:limited, 31} = PublicPlanLimiter.hit(@a, @t0 + 1 + 29_000_000)
    assert {:limited, 1} = PublicPlanLimiter.hit(@a, @t0 + @window_us - 1)
  end

  test "a refused opening is not recorded" do
    open(@a, @limit)

    for i <- 1..5, do: assert({:limited, _} = PublicPlanLimiter.hit(@a, @t0 + 100 + i))

    assert count(@a) == @limit
  end

  test "another address is not affected" do
    open(@a, @limit)

    assert {:limited, _} = PublicPlanLimiter.hit(@a, @t0 + 100)
    assert :ok = PublicPlanLimiter.hit(@b, @t0 + 100)
  end

  test "the window slides: openings leave one by one and the address recovers" do
    open(@a, @limit)
    assert {:limited, _} = PublicPlanLimiter.hit(@a, @t0 + 100)

    # The first opening (at @t0 + 1) is still inside the window until a full window has passed.
    assert {:limited, 1} = PublicPlanLimiter.hit(@a, @t0 + @window_us)
    assert :ok = PublicPlanLimiter.hit(@a, @t0 + 1 + @window_us)
    assert {:limited, 1} = PublicPlanLimiter.hit(@a, @t0 + 1 + @window_us)

    assert :ok = PublicPlanLimiter.hit(@a, @t0 + @limit + @window_us + 10)
  end

  test "the sweep deletes entries older than the window and nothing else" do
    open(@a, 3, @t0)
    PublicPlanLimiter.hit(@b, @t0 + @window_us)

    assert :ok = PublicPlanLimiter.sweep(@t0 + @window_us + 3)

    assert count(@a) == 0
    assert count(@b) == 1
  end

  test "an entry is its key alone: address, monotonic time and a unique number" do
    PublicPlanLimiter.hit(@a, @t0)

    assert [{{@a, @t0, unique}}] = :ets.tab2list(PublicPlanLimiter.table())
    assert is_integer(unique)
    assert :ets.info(PublicPlanLimiter.table(), :type) == :ordered_set
    assert :ets.info(PublicPlanLimiter.table(), :protection) == :public
  end

  test "exhaust/1 makes the address's next opening refused" do
    :ok = PublicPlanLimiter.exhaust(@a)

    assert {:limited, _} = PublicPlanLimiter.hit(@a)
    assert :ok = PublicPlanLimiter.hit(@b)
  end

  test "reset/0 forgets every hit" do
    open(@a, @limit)
    :ok = PublicPlanLimiter.reset()

    assert :ok = PublicPlanLimiter.hit(@a, @t0 + 100)
  end

  defp count(address),
    do: Enum.count(:ets.tab2list(PublicPlanLimiter.table()), fn {{a, _, _}} -> a == address end)
end
