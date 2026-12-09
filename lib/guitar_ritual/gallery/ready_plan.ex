defmodule GuitarRitual.Gallery.ReadyPlan do
  @moduledoc """
  A ready-made plan published by the team (data-model.md § 1). Written only by
  `GuitarRitual.Gallery`; `team_key` is immutable and every field is derived from the validated
  team input, so nothing here is cast from user parameters.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Gallery.{ReadyBlock, ReadyPlanText}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "gallery_plans" do
    field :team_key, :string
    field :level, :string
    field :topics, {:array, :string}
    field :listed, :boolean, default: false
    field :title, :string
    field :title_key, :string
    field :description, :string, default: ""
    field :search_text, :string
    field :study_days, :integer
    field :weekly_minutes, :integer
    field :content_digest, :binary
    field :published_at, :utc_datetime_usec

    has_many :texts, ReadyPlanText, foreign_key: :gallery_plan_id
    has_many :blocks, ReadyBlock, foreign_key: :gallery_plan_id

    timestamps(type: :utc_datetime_usec)
  end

  @fields [
    :level,
    :topics,
    :listed,
    :title,
    :title_key,
    :description,
    :search_text,
    :study_days,
    :weekly_minutes,
    :content_digest
  ]

  @doc "Changeset for a first load; `attrs` come from the validated team input."
  def create_changeset(%__MODULE__{} = plan, team_key, published_at, attrs) do
    plan
    |> change(team_key: team_key, published_at: published_at)
    |> apply_attrs(attrs)
    |> unique_constraint(:team_key, name: :gallery_plans_team_key_index)
  end

  @doc "Changeset for an update; `team_key` and `published_at` are kept."
  def update_changeset(%__MODULE__{} = plan, attrs), do: apply_attrs(change(plan), attrs)

  defp apply_attrs(changeset, attrs) do
    changeset
    |> cast(attrs, @fields)
    |> validate_required(@fields -- [:description])
  end
end
