defmodule Fretmonk.Progress.Meter do
  @moduledoc """
  Pure calculations for the progress screen: the per-exercise goal meter and its
  rounding (contracts/progress-context.md).

  The fill is integer-only so halves always round up and no division happens when the target
  is not above the first tempo (research.md R-08).
  """

  @doc """
  The bar fill, 0 to 100, from the first and last logged tempo towards the target.

  A reached target is 100; a target at or below the first tempo that was not reached is 0;
  a last tempo below the first tempo is 0.
  """
  @spec fill(pos_integer(), pos_integer(), pos_integer()) :: 0..100
  def fill(_first, last, target) when last >= target, do: 100
  def fill(first, _last, target) when target <= first, do: 0
  def fill(first, last, _target) when last <= first, do: 0

  def fill(first, last, target) do
    span = target - first
    (200 * (last - first) + span) |> div(2 * span) |> max(0) |> min(100)
  end

  @doc "Whether the last tempo reached the target."
  @spec reached?(pos_integer(), pos_integer()) :: boolean()
  def reached?(last, target), do: last >= target

  @doc "The bpm left to the target, or `nil` when it was reached."
  @spec remaining(pos_integer(), pos_integer()) :: pos_integer() | nil
  def remaining(last, target) when last >= target, do: nil
  def remaining(last, target), do: target - last
end
