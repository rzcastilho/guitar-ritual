defmodule GuitarRitual.Exercises.VideoClip do
  @moduledoc """
  A clip of a YouTube video attached to an exercise (data-model.md § 1).

  `exercise_id` and `position` are never cast: the association sets the owner and the
  list index sets the position. Only the video id is stored, never the typed link.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Exercises.Exercise

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @max_seconds 43_200
  @id_format ~r/\A[A-Za-z0-9_-]{11}\z/

  @type t :: %__MODULE__{}

  schema "video_clips" do
    belongs_to :exercise, Exercise
    field :position, :integer
    field :video_id, :string
    field :start_seconds, :integer, default: 0
    field :end_seconds, :integer
    field :name, :string
    field :loop, :boolean, default: false

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Re-validates a clip from form params; `position` is the index in the list."
  def changeset(%__MODULE__{} = clip, attrs, position) do
    clip
    |> cast(attrs, [:video_id, :start_seconds, :end_seconds, :name, :loop])
    |> update_change(:name, &String.trim/1)
    |> put_change(:position, position)
    |> validate_required([:video_id], message: "clip.error.link_not_recognized")
    |> validate_required([:end_seconds], message: "clip.error.end_required")
    |> validate_required([:name])
    |> validate_format(:video_id, @id_format, message: "clip.error.link_not_recognized")
    |> validate_number(:start_seconds,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: @max_seconds,
      message: "clip.error.time_too_long"
    )
    |> validate_number(:end_seconds,
      less_than_or_equal_to: @max_seconds,
      message: "clip.error.time_too_long"
    )
    |> validate_end_after_start()
    |> validate_length(:name, max: 100, count: :codepoints, message: "clip.error.name_too_long")
    |> validate_number(:position,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 19,
      message: "clip.error.limit"
    )
    |> check_constraint(:position, name: :video_clips_position_range, message: "clip.error.limit")
    |> check_constraint(:video_id,
      name: :video_clips_video_id_format,
      message: "clip.error.link_not_recognized"
    )
    |> check_constraint(:start_seconds,
      name: :video_clips_start_range,
      message: "clip.error.time_too_long"
    )
    |> check_constraint(:end_seconds,
      name: :video_clips_end_range,
      message: "clip.error.end_after_start"
    )
    |> check_constraint(:name,
      name: :video_clips_name_length,
      message: "clip.error.name_too_long"
    )
  end

  defp validate_end_after_start(changeset) do
    start = get_field(changeset, :start_seconds)
    finish = get_field(changeset, :end_seconds)

    if is_integer(start) and is_integer(finish) and finish <= start and
         not Keyword.has_key?(changeset.errors, :end_seconds) do
      add_error(changeset, :end_seconds, "clip.error.end_after_start")
    else
      changeset
    end
  end
end
