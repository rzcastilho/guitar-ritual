defmodule Fretmonk.Exercises.ClipInput do
  @moduledoc """
  The add-clip form input (data-model.md § 3). Schemaless and never persisted: `apply/1`
  turns valid text into the values of a clip, and every field error is reported at once.

  Start, end and name are optional, with the same rules as an audio item (`MediaInput`).
  """
  import Ecto.Changeset

  alias Fretmonk.Exercises.{MediaInput, YouTubeLink}

  @types %{url: :string, start: :string, end: :string, name: :string}

  @doc "A changeset of the typed `url`, `start`, `end` and `name`."
  def changeset(params) when is_map(params) do
    {%{}, @types}
    |> cast(params, Map.keys(@types), empty_values: [nil])
    |> validate_link()
    |> MediaInput.validate_time(:start, "clip")
    |> MediaInput.validate_time(:end, "clip")
    |> MediaInput.validate_name("clip")
    |> MediaInput.validate_order("clip")
  end

  @doc "The clip values of a valid changeset, or the changeset with its errors."
  def apply(%Ecto.Changeset{} = changeset) do
    case apply_action(changeset, :validate) do
      {:ok, _} -> {:ok, values(changeset)}
      {:error, changeset} -> {:error, changeset}
    end
  end

  defp values(changeset) do
    {:ok, video_id} = YouTubeLink.video_id(get_field(changeset, :url))
    Map.put(MediaInput.values(changeset), :video_id, video_id)
  end

  defp validate_link(changeset) do
    case YouTubeLink.video_id(get_field(changeset, :url)) do
      {:ok, _} -> changeset
      {:error, :required} -> add_error(changeset, :url, "clip.error.link_required")
      {:error, :not_recognized} -> add_error(changeset, :url, "clip.error.link_not_recognized")
    end
  end
end
