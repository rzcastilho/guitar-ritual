defmodule Fretmonk.Exercises.AudioItem do
  @moduledoc """
  An audio link attached to an exercise (data-model.md § 1–2).

  `exercise_id` and `position` are never cast: the association sets the owner and the
  list index sets the position.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Exercises.{AudioLink, Exercise}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @max_seconds 43_200

  @type t :: %__MODULE__{}

  schema "audio_items" do
    belongs_to :exercise, Exercise
    field :position, :integer
    field :url, :string
    field :start_seconds, :integer
    field :end_seconds, :integer
    field :name, :string
    field :kind, Ecto.Enum, values: [:backing, :reference], default: :backing
    field :loop, :boolean, default: false

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Re-validates an item from form params; `position` is the index in the list."
  def changeset(%__MODULE__{} = item, attrs, position) do
    item
    |> cast(attrs, [:url, :start_seconds, :end_seconds, :name, :kind, :loop],
      message: fn
        :kind, _ -> "audio.error.kind_invalid"
        _, _ -> "audio.error.time_format"
      end
    )
    |> update_change(:url, &String.trim/1)
    |> update_change(:name, &normalize_name/1)
    |> put_change(:position, position)
    |> validate_url()
    |> validate_number(:start_seconds,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: @max_seconds,
      message: "audio.error.time_too_long"
    )
    |> validate_number(:end_seconds,
      less_than_or_equal_to: @max_seconds,
      message: "audio.error.time_too_long"
    )
    |> validate_end_after_start()
    |> validate_length(:name, max: 100, count: :codepoints, message: "audio.error.name_too_long")
    |> validate_required([:kind], message: "audio.error.kind_invalid")
    |> validate_number(:position,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 19,
      message: "audio.error.limit"
    )
    |> check_constraint(:position,
      name: :audio_items_position_range,
      message: "audio.error.limit"
    )
    |> check_constraint(:url,
      name: :audio_items_url_format,
      message: "audio.error.link_invalid"
    )
    |> check_constraint(:start_seconds,
      name: :audio_items_start_range,
      message: "audio.error.time_too_long"
    )
    |> check_constraint(:end_seconds,
      name: :audio_items_end_range,
      message: "audio.error.end_after_start"
    )
    |> check_constraint(:name,
      name: :audio_items_name_length,
      message: "audio.error.name_too_long"
    )
    |> check_constraint(:kind, name: :audio_items_kind_valid, message: "audio.error.kind_invalid")
  end

  defp normalize_name(nil), do: nil

  defp normalize_name(name) do
    case String.trim(name) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp validate_url(changeset) do
    case AudioLink.validate(get_field(changeset, :url)) do
      {:ok, _} -> changeset
      {:error, :required} -> add_error(changeset, :url, "audio.error.link_required")
      {:error, :invalid} -> add_error(changeset, :url, "audio.error.link_invalid")
      {:error, :too_long} -> add_error(changeset, :url, "audio.error.link_too_long")
    end
  end

  defp validate_end_after_start(changeset) do
    start = get_field(changeset, :start_seconds) || 0
    finish = get_field(changeset, :end_seconds)

    if is_integer(finish) and finish <= start and
         not Keyword.has_key?(changeset.errors, :end_seconds) do
      add_error(changeset, :end_seconds, "audio.error.end_after_start")
    else
      changeset
    end
  end
end
