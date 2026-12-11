defmodule Fretmonk.Progress.MeterTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Progress.Meter

  # first, last, target, fill, reached?, remaining (contracts/progress-context.md)
  @examples [
    {80, 104, 120, 60, false, 16},
    {80, 120, 120, 100, true, nil},
    {80, 130, 120, 100, true, nil},
    {100, 90, 120, 0, false, 30},
    {80, 80, 120, 0, false, 40},
    {110, 105, 100, 100, true, nil},
    {120, 120, 120, 100, true, nil},
    {120, 110, 100, 100, true, nil},
    {120, 90, 100, 0, false, 10},
    {80, 81, 120, 3, false, 39}
  ]

  for {first, last, target, fill, reached?, remaining} <- @examples do
    test "#{first} -> #{last} of #{target} fills #{fill}" do
      assert Meter.fill(unquote(first), unquote(last), unquote(target)) == unquote(fill)
      assert Meter.reached?(unquote(last), unquote(target)) == unquote(reached?)
      assert Meter.remaining(unquote(last), unquote(target)) == unquote(remaining)
    end
  end

  test "invariants hold over a grid of 40..240 triples" do
    for first <- 40..240//20, last <- 40..240//10, target <- 40..240//10 do
      fill = Meter.fill(first, last, target)

      assert fill in 0..100
      if Meter.reached?(last, target), do: assert(fill == 100)
      if last < first and not Meter.reached?(last, target), do: assert(fill == 0)
      if target <= first, do: assert(fill in [0, 100])
    end
  end
end
