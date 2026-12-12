defmodule Fretmonk.Gallery.ReadyPlanText do
  @moduledoc """
  The title and description of a ready-made plan in one language (data-model.md § 2). Written
  only by `Fretmonk.Gallery`.
  """
  use Ecto.Schema

  alias Fretmonk.Gallery.ReadyPlan

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "gallery_plan_texts" do
    belongs_to :gallery_plan, ReadyPlan
    field :language, :string
    field :title, :string
    field :description, :string, default: ""
    field :search_text, :string

    timestamps(type: :utc_datetime_usec)
  end
end
