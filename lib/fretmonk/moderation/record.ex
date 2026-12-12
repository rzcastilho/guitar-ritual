defmodule Fretmonk.Moderation.Record do
  @moduledoc """
  One permanent entry of the team's moderation trail (data-model.md § 2). Insert-only: built from
  a map assembled by `Fretmonk.Moderation`, never from request params. The database refuses
  deletes and refuses updates other than clearing `reason`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Templates.TeamIdentity

  @primary_key {:id, :id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  @states [:published, :withdrawn_by_author, :withdrawn_by_team]

  schema "moderation_records" do
    field :occurred_at, :utc_datetime_usec
    belongs_to :team_identity, TeamIdentity
    field :identity_label, :string
    field :action, Ecto.Enum, values: [:withdraw, :restore, :read_reports, :read_records]
    field :outcome, Ecto.Enum, values: [:changed, :no_change, :refused]

    field :refusal, Ecto.Enum,
      values: [
        :missing_credential,
        :invalid_credential,
        :revoked_credential,
        :publication_not_found,
        :invalid_input
      ]

    field :publication_id, :binary_id
    field :prior_state, Ecto.Enum, values: @states
    field :resulting_state, Ecto.Enum, values: @states
    field :reason, :string
  end

  @fields [
    :occurred_at,
    :team_identity_id,
    :identity_label,
    :action,
    :outcome,
    :refusal,
    :publication_id,
    :prior_state,
    :resulting_state,
    :reason
  ]

  @doc "Changeset for a new record from a programmatic `attrs` map."
  def create_changeset(attrs) when is_map(attrs) do
    %__MODULE__{}
    |> cast(attrs, @fields)
    |> validate_required([:occurred_at, :action, :outcome])
    |> validate_length(:reason, min: 1, max: 500)
    |> check_constraint(:action, name: :moderation_records_action_valid)
    |> check_constraint(:outcome, name: :moderation_records_outcome_valid)
    |> check_constraint(:refusal, name: :moderation_records_refusal_coherent)
    |> check_constraint(:identity_label, name: :moderation_records_identity_coherent)
    |> check_constraint(:team_identity_id, name: :moderation_records_identity_required)
    |> check_constraint(:refusal, name: :moderation_records_credential_refusal_anonymous)
    |> check_constraint(:prior_state, name: :moderation_records_states_valid)
    |> check_constraint(:resulting_state, name: :moderation_records_states_valid)
    |> check_constraint(:reason, name: :moderation_records_reason_length)
    |> check_constraint(:action, name: :moderation_records_read_records_unrecorded)
    |> assoc_constraint(:team_identity)
  end
end
