defmodule Fretmonk.Plans.Tool do
  @moduledoc """
  The tools a block can reference (data-model.md `Block.tools`, R-10).

  All five values are storable. Only the metronome, tuner, recorder and Note Reader can be set;
  `fretboard_scales` is a legacy value kept in stored rows and dropped on every read (`readable/1`).
  A community publication carries every readable tool except `note_reader` (`publishable/1`, R-12).
  """

  @values [:metronome, :tuner, :fretboard_scales, :recorder, :note_reader]
  @settable [:metronome, :tuner, :recorder, :note_reader]
  @readable [:metronome, :tuner, :recorder, :note_reader]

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

  @doc """
  The readable tools a community publication carries: `readable/1` minus `:note_reader`, so the
  frozen document and its fingerprint do not depend on it (R-12).
  """
  def publishable(tools), do: tools |> readable() |> List.delete(:note_reader)

  @doc "The settable tool for a client string, or `:error`."
  def cast_settable(value) when is_binary(value) do
    case Enum.find(@settable, &(Atom.to_string(&1) == value)) do
      nil -> :error
      tool -> {:ok, tool}
    end
  end

  def cast_settable(_), do: :error
end
