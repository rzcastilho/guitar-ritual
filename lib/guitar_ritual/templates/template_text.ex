defmodule GuitarRitual.Templates.TemplateText do
  @moduledoc """
  The text of a template in one language (data-model.md § 2). Written only by
  `GuitarRitual.Templates`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Exercises.Exercise

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "exercise_template_texts" do
    belongs_to :exercise, Exercise
    field :language, :string
    field :name, :string
    field :instructions, :string, default: ""

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(%__MODULE__{} = text, attrs) do
    text
    |> cast(attrs, [:language, :name, :instructions])
    |> validate_required([:language, :name])
    |> validate_inclusion(:language, ["pt", "en"])
    |> validate_length(:name, min: 1, max: 100, count: :codepoints)
    |> validate_length(:instructions, max: 10_000, count: :codepoints)
    |> unique_constraint([:exercise_id, :language])
  end
end
