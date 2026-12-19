defmodule Fretmonk.Exercises.TabVariation do
  @moduledoc """
  One tablature of an exercise (data-model.md § 2). Embedded in `Exercise.tablatures`, no
  primary key. The order of the list is the display order.

  Shape and range rules are enforced by `Fretmonk.Exercises.Tablature` before a variation is
  built.
  """
  use Ecto.Schema

  alias Fretmonk.Exercises.TabNote

  @primary_key false

  @type t :: %__MODULE__{}

  embedded_schema do
    field :label, :string
    field :signature, :string, default: "4/4"
    field :measures, :integer, default: 2
    field :tempo_hint, :integer

    embeds_many :notes, TabNote, on_replace: :delete
  end

  @doc """
  Builds a variation from a decoded value (`Tablature.decode_list/1`, or validated team input):
  maps with atom keys whose `notes` are note maps or `TabNote` structs. A struct passes through.
  """
  @spec from_decoded(map()) :: t()
  def from_decoded(%__MODULE__{} = variation), do: variation

  def from_decoded(%{} = variation) do
    {notes, rest} = Map.pop(variation, :notes, [])
    struct!(__MODULE__, Map.put(rest, :notes, Enum.map(notes, &tab_note/1)))
  end

  defp tab_note(%TabNote{} = note), do: note
  defp tab_note(note), do: struct!(TabNote, note)
end
