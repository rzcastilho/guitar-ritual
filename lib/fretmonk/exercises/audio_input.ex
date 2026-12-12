defmodule Fretmonk.Exercises.AudioInput do
  @moduledoc """
  The add-audio form input (data-model.md § 4). Schemaless and never persisted: `apply/1`
  turns valid text into the values of an audio item, and every field error is reported at once.

  Start, end and name follow the rules shared with clips (`MediaInput`).
  """
  import Ecto.Changeset

  alias Fretmonk.Exercises.{AudioLink, MediaInput}

  @types %{url: :string, start: :string, end: :string, name: :string}

  @doc "A changeset of the typed `url`, `start`, `end` and `name`."
  def changeset(params) when is_map(params) do
    {%{}, @types}
    |> cast(params, Map.keys(@types), empty_values: [nil])
    |> validate_link()
    |> MediaInput.validate_time(:start, "audio")
    |> MediaInput.validate_time(:end, "audio")
    |> MediaInput.validate_name("audio")
    |> MediaInput.validate_order("audio")
  end

  @doc "The audio values of a valid changeset, or the changeset with its errors."
  def apply(%Ecto.Changeset{} = changeset) do
    case apply_action(changeset, :validate) do
      {:ok, _} -> {:ok, values(changeset)}
      {:error, changeset} -> {:error, changeset}
    end
  end

  defp values(changeset) do
    {:ok, url} = AudioLink.validate(get_field(changeset, :url))
    Map.put(MediaInput.values(changeset), :url, url)
  end

  defp validate_link(changeset) do
    case AudioLink.validate(get_field(changeset, :url)) do
      {:ok, _} -> changeset
      {:error, :required} -> add_error(changeset, :url, "audio.error.link_required")
      {:error, :invalid} -> add_error(changeset, :url, "audio.error.link_invalid")
      {:error, :too_long} -> add_error(changeset, :url, "audio.error.link_too_long")
    end
  end
end
