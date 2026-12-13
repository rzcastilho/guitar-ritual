defmodule Fretmonk.Reports.ReportForm do
  @moduledoc """
  The report dialog's form (data-model.md § 3): a required reason and an optional comment of at
  most 1,000 characters. Not persisted.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Reports.Report

  @comment_max 1_000

  @primary_key false

  @type t :: %__MODULE__{}

  embedded_schema do
    field :reason, Ecto.Enum, values: Report.reasons()
    field :comment, :string
  end

  @doc "The maximum comment length in characters."
  def comment_max, do: @comment_max

  @doc "Casts and validates `params`; a blank comment becomes `nil`."
  def changeset(%__MODULE__{} = form \\ %__MODULE__{}, params) do
    form
    |> cast(params, [:reason, :comment])
    |> update_change(:comment, &String.trim/1)
    |> normalize_blank_comment()
    |> validate_required(:reason, message: "report.error.reason_required")
    |> validate_length(:comment,
      max: @comment_max,
      message: "report.error.comment_too_long",
      count: :codepoints
    )
  end

  defp normalize_blank_comment(changeset) do
    case get_change(changeset, :comment) do
      "" -> put_change(changeset, :comment, nil)
      _ -> changeset
    end
  end
end
