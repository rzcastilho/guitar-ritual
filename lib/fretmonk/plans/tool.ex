defmodule Fretmonk.Plans.Tool do
  @moduledoc """
  The tools a block can reference (data-model.md `Block.tools`, R-10).

  All four values are storable; only the metronome and fretboard & scales can be switched from the screen.
  """

  @values [:metronome, :tuner, :fretboard_scales, :recorder]
  @settable [:metronome, :fretboard_scales]

  @doc "Every stored value, for `Ecto.Enum`."
  def values, do: @values

  @doc "The values the Plan screen may set."
  def settable, do: @settable

  @doc "The settable tool for a client string, or `:error`."
  def cast_settable(value) when is_binary(value) do
    case Enum.find(@settable, &(Atom.to_string(&1) == value)) do
      nil -> :error
      tool -> {:ok, tool}
    end
  end

  def cast_settable(_), do: :error
end
