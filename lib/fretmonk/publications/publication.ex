defmodule Fretmonk.Publications.Publication do
  @moduledoc """
  A plan published to the community gallery (data-model.md § 1): card columns plus one frozen
  snapshot document (§ 2) that no later edit of the source plan changes.

  `user_id`, `source_plan_id`, `published_at`, `reach` and `made_public_at` come from the
  caller, never from input (never in a `cast` list); the derived card values are computed and
  validated by `Fretmonk.Publications`. Reach only widens (`:signed_in` to `:public`); no
  changeset here narrows it, and the team and withdraw changesets never touch it.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Exercises.NameKey
  alias Fretmonk.Gallery.{Level, Topic}
  alias Fretmonk.Plans.Plan

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "publications" do
    belongs_to :user, User
    belongs_to :source_plan, Plan
    field :title, :string
    field :title_key, :string
    field :description, :string
    field :level, :string
    field :topics, {:array, :string}
    field :search_text, :string
    field :study_days, :integer
    field :weekly_minutes, :integer
    field :content, :map
    field :content_digest, :binary
    field :published_at, :utc_datetime_usec

    field :reach, Ecto.Enum, values: [:signed_in, :public], default: :signed_in
    field :made_public_at, :utc_datetime_usec

    field :status, Ecto.Enum,
      values: [:published, :withdrawn_by_author, :withdrawn_by_team],
      default: :published

    field :withdrawn_at, :utc_datetime_usec
    field :team_prior_status, Ecto.Enum, values: [:published, :withdrawn_by_author]

    timestamps(type: :utc_datetime_usec)
  end

  @fields [
    :title,
    :description,
    :level,
    :topics,
    :study_days,
    :weekly_minutes,
    :content,
    :content_digest
  ]

  @doc """
  A new publication of `source_plan_id` by `user_id`. `attrs` holds the validated form values
  and the values derived from the snapshot (`:study_days`, `:weekly_minutes`, `:content`,
  `:content_digest`); `title_key` and `search_text` are derived here from title and description.
  """
  def create_changeset(user_id, source_plan_id, attrs) do
    now = DateTime.utc_now()

    %__MODULE__{
      user_id: user_id,
      source_plan_id: source_plan_id,
      published_at: now,
      reach: :public,
      made_public_at: now
    }
    |> validated(attrs)
    |> unique_constraint(:source_plan_id,
      name: :publications_source_plan_id_index,
      message: "publish.error.already_published"
    )
    |> assoc_constraint(:user)
  end

  @doc """
  Replaces the card values and the snapshot of `publication` with `attrs` (same keys as
  `create_changeset/3`). `published_at` and `status` are kept. A `:signed_in` publication
  becomes public in the same changeset (the author confirmed the notice); a public one keeps
  its `made_public_at`.
  """
  def update_changeset(%__MODULE__{} = publication, attrs) do
    publication |> validated(attrs) |> put_public(DateTime.utc_now()) |> source_constraint()
  end

  @doc """
  Makes a `:signed_in` `publication` public at `now`. Only `reach` and `made_public_at` change;
  a public one is returned unchanged.
  """
  def make_public_changeset(%__MODULE__{} = publication, %DateTime{} = now) do
    publication |> change() |> put_public(now) |> reach_constraints()
  end

  @doc """
  Publishes a withdrawn `publication` again with `attrs`: same row, `status: :published`,
  `withdrawn_at` cleared and `published_at` reset to `now`. Reach becomes public, keeping an
  earlier `made_public_at`.
  """
  def republish_changeset(%__MODULE__{} = publication, attrs, %DateTime{} = now) do
    publication
    |> validated(attrs)
    |> put_change(:status, :published)
    |> put_change(:withdrawn_at, nil)
    |> put_change(:team_prior_status, nil)
    |> put_change(:published_at, now)
    |> put_change(:reach, :public)
    |> put_change(:made_public_at, publication.made_public_at || now)
    |> source_constraint()
  end

  @doc "Withdraws `publication` by its author at `now`; content is kept."
  def withdraw_changeset(%__MODULE__{} = publication, %DateTime{} = now) do
    publication
    |> change(status: :withdrawn_by_author, withdrawn_at: now)
    |> check_constraint(:status,
      name: :publications_status_valid,
      message: "publish.error.invalid"
    )
    |> check_constraint(:withdrawn_at,
      name: :publications_withdrawn_at_coherent,
      message: "publish.error.invalid"
    )
    |> check_constraint(:source_plan_id,
      name: :publications_published_has_source,
      message: "publish.error.invalid"
    )
  end

  @doc """
  Withdraws `publication` by the team at `now`, remembering the status it had. An existing
  `withdrawn_at` is kept; content is never touched.
  """
  def team_withdraw_changeset(%__MODULE__{} = publication, %DateTime{} = now) do
    publication
    |> change(
      status: :withdrawn_by_team,
      team_prior_status: publication.status,
      withdrawn_at: publication.withdrawn_at || now
    )
    |> team_constraints()
  end

  @doc """
  Restores a team-withdrawn `publication` to `:published` when it was published before and its
  source plan still exists, otherwise to `:withdrawn_by_author` (`withdrawn_at` kept). Only the
  status columns change.
  """
  def team_restore_changeset(%__MODULE__{} = publication) do
    publication
    |> change(restored_values(publication))
    |> team_constraints()
  end

  defp restored_values(%__MODULE__{team_prior_status: :published, source_plan_id: plan_id})
       when not is_nil(plan_id),
       do: [status: :published, withdrawn_at: nil, team_prior_status: nil]

  defp restored_values(_publication), do: [status: :withdrawn_by_author, team_prior_status: nil]

  defp team_constraints(changeset) do
    changeset
    |> source_constraint()
    |> check_constraint(:team_prior_status,
      name: :publications_team_prior_status_valid,
      message: "publish.error.invalid"
    )
    |> check_constraint(:team_prior_status,
      name: :publications_team_prior_status_coherent,
      message: "publish.error.invalid"
    )
  end

  defp put_public(changeset, now) do
    case changeset.data.reach do
      :signed_in ->
        changeset |> put_change(:reach, :public) |> put_change(:made_public_at, now)

      _public ->
        changeset
    end
  end

  defp reach_constraints(changeset) do
    changeset
    |> check_constraint(:reach,
      name: :publications_reach_valid,
      message: "publish.error.invalid"
    )
    |> check_constraint(:made_public_at,
      name: :publications_reach_agreement_coherent,
      message: "publish.error.invalid"
    )
  end

  defp source_constraint(changeset) do
    changeset
    |> reach_constraints()
    |> unique_constraint(:source_plan_id,
      name: :publications_source_plan_id_index,
      message: "publish.error.already_published"
    )
    |> check_constraint(:source_plan_id,
      name: :publications_published_has_source,
      message: "publish.error.invalid"
    )
    |> check_constraint(:withdrawn_at,
      name: :publications_withdrawn_at_coherent,
      message: "publish.error.invalid"
    )
    |> check_constraint(:status,
      name: :publications_status_valid,
      message: "publish.error.invalid"
    )
  end

  defp validated(publication, attrs) do
    publication
    |> cast(attrs, @fields)
    |> update_change(:title, &trim/1)
    |> update_change(:description, &trim/1)
    |> validate_required(@fields)
    |> validate_text(:title, 100, "publish.error.title_too_long")
    |> validate_text(:description, 2000, "publish.error.description_too_long")
    |> validate_inclusion(:level, Level.values(), message: "publish.error.level_invalid")
    |> validate_topics()
    |> validate_number(:study_days, greater_than_or_equal_to: 1, less_than_or_equal_to: 7)
    |> validate_number(:weekly_minutes,
      greater_than_or_equal_to: 5,
      less_than_or_equal_to: 25_200
    )
    |> put_derived()
    |> check_constraint(:title,
      name: :publications_title_length,
      message: "publish.error.title_invalid"
    )
    |> check_constraint(:description,
      name: :publications_description_length,
      message: "publish.error.description_invalid"
    )
    |> check_constraint(:level,
      name: :publications_level_valid,
      message: "publish.error.level_invalid"
    )
    |> check_constraint(:topics,
      name: :publications_topics_valid,
      message: "publish.error.topics_invalid"
    )
    |> check_constraint(:study_days,
      name: :publications_study_days_range,
      message: "publish.error.invalid"
    )
    |> check_constraint(:weekly_minutes,
      name: :publications_weekly_minutes_range,
      message: "publish.error.invalid"
    )
  end

  defp trim(nil), do: nil
  defp trim(value), do: String.trim(value)

  defp validate_text(changeset, field, max, message) do
    validate_change(changeset, field, fn ^field, value ->
      if String.length(value) > max, do: [{field, {message, limit: max}}], else: []
    end)
  end

  defp validate_topics(changeset) do
    validate_change(changeset, :topics, fn :topics, topics ->
      cond do
        topics == [] ->
          [topics: "publish.error.topics_required"]

        length(topics) > 8 or Enum.uniq(topics) != topics ->
          [topics: "publish.error.topics_invalid"]

        Enum.any?(topics, &(Topic.cast(&1) == :error)) ->
          [topics: "publish.error.topics_invalid"]

        topics != Enum.filter(Topic.values(), &(&1 in topics)) ->
          [topics: "publish.error.topics_invalid"]

        true ->
          []
      end
    end)
  end

  defp put_derived(changeset) do
    title = get_field(changeset, :title)
    description = get_field(changeset, :description)

    if is_binary(title) and is_binary(description) do
      changeset
      |> put_change(:title_key, NameKey.normalize(title))
      |> put_change(:search_text, NameKey.normalize(title <> " " <> description))
    else
      changeset
    end
  end
end
