defmodule Fretmonk.Plans.Tool do
  @moduledoc """
  The tools a block can reference (data-model.md `Block.tools`, R-10).

  All four values are storable. Only the metronome, tuner and recorder can be set; `fretboard_scales`
  is a legacy value kept in stored rows and dropped on every read (`readable/1`).
  """

  @values [:metronome, :tuner, :fretboard_scales, :recorder]
  @settable [:metronome, :tuner, :recorder]
  @readable [:metronome, :tuner, :recorder]

  @doc "Every stored value, for `Ecto.Enum`."
  def values, do: @values

  @doc "The values the Plan screen may set."
  def settable, do: @settable

  @doc "The tools shown and used on read paths, in display order."
  def readable, do: @readable

  @doc """
  Filters a stored or snapshot tool list to the readable tools: ordered, deduped, unknown
  values (including legacy `fretboard_scales`) dropped. Accepts atoms or strings.
  """
  def readable(tools) when is_list(tools) do
    present = MapSet.new(tools, &to_string/1)
    Enum.filter(@readable, &MapSet.member?(present, Atom.to_string(&1)))
  end

  def readable(_), do: []

  @doc "The settable tool for a client string, or `:error`."
  def cast_settable(value) when is_binary(value) do
    case Enum.find(@settable, &(Atom.to_string(&1) == value)) do
      nil -> :error
      tool -> {:ok, tool}
    end
  end

  def cast_settable(_), do: :error
end
