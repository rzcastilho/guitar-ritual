defmodule Fretmonk.Reports.Report do
  @moduledoc """
  A user's report of a publication (data-model.md § 1), with the publication and author details
  copied at report time so the team message stays complete.

  Only `reason` and `comment` come from input (via `Fretmonk.Reports.ReportForm`); every other
  field is set on the struct by `Fretmonk.Reports`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Reports.ReportForm

  @primary_key {:id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @reasons [:inappropriate_content, :copyright, :broken_or_malicious_link, :other]

  @type t :: %__MODULE__{}

  schema "publication_reports" do
    belongs_to :publication, Publication
    belongs_to :reporter, User
    field :reporter_name, :string
    field :reason, Ecto.Enum, values: @reasons
    field :comment, :string
    field :publication_title, :string
    field :publication_url, :string
    field :author_name, :string
    field :forwarded_at, :utc_datetime_usec

    field :inserted_at, :utc_datetime_usec
  end

  @doc "The reason codes."
  def reasons, do: @reasons

  @doc "Changeset from the programmatic fields on `report` and the validated `form`."
  def create_changeset(%__MODULE__{} = report, attrs) do
    attrs = if match?(%ReportForm{}, attrs), do: Map.take(attrs, [:reason, :comment]), else: attrs

    report
    |> cast(attrs, [:reason, :comment])
    |> validate_required([:reason])
    |> validate_length(:comment, max: 1_000)
    |> check_constraint(:reason, name: :publication_reports_reason_valid)
    |> check_constraint(:comment, name: :publication_reports_comment_length)
    |> unique_constraint(:publication_id,
      name: :publication_reports_publication_id_reporter_id_index
    )
  end

  @doc "English reason label used in the team payload, independent of gettext."
  def reason_label_en(:inappropriate_content), do: "Inappropriate content"
  def reason_label_en(:copyright), do: "Copyright infringement"
  def reason_label_en(:broken_or_malicious_link), do: "Broken or malicious link"
  def reason_label_en(:other), do: "Other"
end
