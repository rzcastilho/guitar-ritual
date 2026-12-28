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
    for i <- 1..times, do: PublicPlanLimiter.hit(:plan_page, address, at + i)
  end

  test "allows the limit and refuses the next opening with a retry hint" do
    assert Enum.all?(open(@a, @limit), &(&1 == :ok))

    assert {:limited, retry_after} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + @limit + 1)
    assert retry_after in 1..60
  end

  test "the retry hint is the time until the oldest opening leaves the window, at least 1" do
    open(@a, @limit)

    assert {:limited, 60} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 1)
    assert {:limited, 31} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 1 + 29_000_000)
    assert {:limited, 1} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + @window_us - 1)
  end

  test "a refused opening is not recorded" do
    open(@a, @limit)

    for i <- 1..5,
        do: assert({:limited, _} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 100 + i))

    assert count(@a) == @limit
  end

  test "another address is not affected" do
    open(@a, @limit)

    assert {:limited, _} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 100)
    assert :ok = PublicPlanLimiter.hit(:plan_page, @b, @t0 + 100)
  end

  test "the window slides: openings leave one by one and the address recovers" do
    open(@a, @limit)
    assert {:limited, _} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 100)

    # The first opening (at @t0 + 1) is still inside the window until a full window has passed.
    assert {:limited, 1} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + @window_us)
    assert :ok = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 1 + @window_us)
    assert {:limited, 1} = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 1 + @window_us)

    assert :ok = PublicPlanLimiter.hit(:plan_page, @a, @t0 + @limit + @window_us + 10)
  end

  test "the sweep deletes entries older than the window and nothing else" do
    open(@a, 3, @t0)
    PublicPlanLimiter.hit(:plan_page, @b, @t0 + @window_us)

    assert :ok = PublicPlanLimiter.sweep(@t0 + @window_us + 3)

    assert count(@a) == 0
    assert count(@b) == 1
  end

  test "an entry is its key alone: address, monotonic time and a unique number" do
    PublicPlanLimiter.hit(:plan_page, @a, @t0)

    assert [{{{:plan_page, @a}, @t0, unique}}] = :ets.tab2list(PublicPlanLimiter.table())
    assert is_integer(unique)
    assert :ets.info(PublicPlanLimiter.table(), :type) == :ordered_set
    assert :ets.info(PublicPlanLimiter.table(), :protection) == :public
  end

  describe "buckets" do
    test ":gallery_list and :plan_page are independent for the same address" do
      :ok = PublicPlanLimiter.exhaust(:gallery_list, @a)

      assert {:limited, _} = PublicPlanLimiter.hit(:gallery_list, @a)
      assert :ok = PublicPlanLimiter.hit(:plan_page, @a)

      :ok = PublicPlanLimiter.exhaust(:plan_page, @b)

      assert {:limited, _} = PublicPlanLimiter.hit(:plan_page, @b)
      assert :ok = PublicPlanLimiter.hit(:gallery_list, @b)
    end

    test "hit/1 is hit(:plan_page, address)" do
      :ok = PublicPlanLimiter.exhaust(:plan_page, @a)
      assert {:limited, _} = PublicPlanLimiter.hit(@a)

      :ok = PublicPlanLimiter.exhaust(:gallery_list, @b)
      assert :ok = PublicPlanLimiter.hit(@b)

      for _ <- 1..@limit, do: assert(:ok = PublicPlanLimiter.hit({203, 0, 113, 3}))
      assert {:limited, _} = PublicPlanLimiter.hit(:plan_page, {203, 0, 113, 3})
      assert :ok = PublicPlanLimiter.hit(:gallery_list, {203, 0, 113, 3})
    end

    test "the 61st hit in the window is limited with a retry hint of 1..60 on either bucket" do
      for bucket <- [:plan_page, :gallery_list] do
        for i <- 1..@limit, do: assert(:ok = PublicPlanLimiter.hit(bucket, @a, @t0 + i))

        assert {:limited, s} = PublicPlanLimiter.hit(bucket, @a, @t0 + @limit + 1)
        assert s in 1..60
      end
    end

    test "a refused hit is not recorded in either bucket" do
      for bucket <- [:plan_page, :gallery_list] do
        for i <- 1..@limit, do: PublicPlanLimiter.hit(bucket, @a, @t0 + i)

        for i <- 1..3,
            do: assert({:limited, _} = PublicPlanLimiter.hit(bucket, @a, @t0 + 100 + i))

        assert count(@a, bucket) == @limit
      end
    end

    test "the sweep covers both buckets" do
      PublicPlanLimiter.hit(:plan_page, @a, @t0)
      PublicPlanLimiter.hit(:gallery_list, @a, @t0)
      PublicPlanLimiter.hit(:gallery_list, @b, @t0 + @window_us)

      assert :ok = PublicPlanLimiter.sweep(@t0 + @window_us + 3)

      assert count(@a, :plan_page) == 0
      assert count(@a, :gallery_list) == 0
      assert count(@b, :gallery_list) == 1
    end

    test "reset/0 forgets the hits of both buckets" do
      :ok = PublicPlanLimiter.exhaust(:plan_page, @a)
      :ok = PublicPlanLimiter.exhaust(:gallery_list, @a)
      :ok = PublicPlanLimiter.reset()

      assert :ok = PublicPlanLimiter.hit(:plan_page, @a)
      assert :ok = PublicPlanLimiter.hit(:gallery_list, @a)
    end
  end

  test "exhaust/1 makes the address's next opening refused" do
    :ok = PublicPlanLimiter.exhaust(@a)

    assert {:limited, _} = PublicPlanLimiter.hit(@a)
    assert :ok = PublicPlanLimiter.hit(@b)
  end

  test "reset/0 forgets every hit" do
    open(@a, @limit)
    :ok = PublicPlanLimiter.reset()

    assert :ok = PublicPlanLimiter.hit(:plan_page, @a, @t0 + 100)
  end

  defp count(address, bucket \\ :plan_page) do
    Enum.count(:ets.tab2list(PublicPlanLimiter.table()), fn {{key, _, _}} ->
      key == {bucket, address}
    end)
  end
end
