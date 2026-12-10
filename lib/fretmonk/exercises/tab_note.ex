defmodule Fretmonk.Exercises.TabNote do
  @moduledoc """
  One note of an exercise's tablature (data-model.md § 2). Embedded, no primary key.

  Range and shape rules are enforced by `Fretmonk.Exercises.Tablature` before a note is built.
  """
  use Ecto.Schema

  @primary_key false

  @type t :: %__MODULE__{}

  embedded_schema do
    field :string, :integer
    field :position, :integer
    field :fret, :integer
    field :muted, :boolean, default: false
    field :technique, :string
  end
end
