defmodule GuitarRitual.Gallery.PlanChange do
  @moduledoc """
  One permanent record of a ready-made plan load or update (data-model.md § 4). The table is
  append-only at the database level.
  """
  use Ecto.Schema

  alias GuitarRitual.Templates.TeamIdentity

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "gallery_plan_changes" do
    belongs_to :team_identity, TeamIdentity
    field :identity_label, :string
    field :action, :string
    field :plan_key, :string

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
