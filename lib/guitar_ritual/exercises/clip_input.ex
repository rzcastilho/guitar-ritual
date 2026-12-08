defmodule GuitarRitual.Exercises.ClipInput do
  @moduledoc """
  The add-clip form input (data-model.md § 3). Schemaless and never persisted: `apply/1`
  turns valid text into the values of a clip, and every field error is reported at once.
  """
  import Ecto.Changeset

  alias GuitarRitual.Exercises.{ClipTime, YouTubeLink}

  @types %{url: :string, start: :string, end: :string, name: :string}
  @max_name 100

  @doc "A changeset of the typed `url`, `start`, `end` and `name`."
  def changeset(params) when is_map(params) do
    {%{}, @types}
    |> cast(params, Map.keys(@types), empty_values: [nil])
    |> validate_link()
    |> validate_time(:start, required?: false)
    |> validate_time(:end, required?: true)
    |> validate_name()
    |> validate_order()
  end

  @doc "The clip values of a valid changeset, or the changeset with its errors."
  def apply(%Ecto.Changeset{} = changeset) do
    case apply_action(changeset, :validate) do
      {:ok, _} ->
        {:ok, values(changeset)}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  defp values(changeset) do
    {:ok, video_id} = YouTubeLink.video_id(get_field(changeset, :url))
    {:ok, start_seconds} = parse_start(get_field(changeset, :start))
    {:ok, end_seconds} = ClipTime.parse(get_field(changeset, :end))

    name =
      case changeset |> get_field(:name) |> to_string() |> String.trim() do
        "" -> nil
        name -> name
      end

    %{video_id: video_id, start_seconds: start_seconds, end_seconds: end_seconds, name: name}
  end

  defp validate_link(changeset) do
    case YouTubeLink.video_id(get_field(changeset, :url)) do
      {:ok, _} -> changeset
      {:error, :required} -> add_error(changeset, :url, "clip.error.link_required")
      {:error, :not_recognized} -> add_error(changeset, :url, "clip.error.link_not_recognized")
    end
  end

  defp validate_time(changeset, field, required?: required?) do
    value = get_field(changeset, field) |> to_string() |> String.trim()

    cond do
      value == "" and required? -> add_error(changeset, field, "clip.error.end_required")
      value == "" -> changeset
      true -> check_time(changeset, field, ClipTime.parse(value))
    end
  end

  defp check_time(changeset, _field, {:ok, _}), do: changeset

  defp check_time(changeset, field, {:error, :format}),
    do: add_error(changeset, field, "clip.error.time_format")

  defp check_time(changeset, field, {:error, :too_long}),
    do: add_error(changeset, field, "clip.error.time_too_long")

  defp validate_name(changeset) do
    name = get_field(changeset, :name) |> to_string() |> String.trim()

    if String.length(name) > @max_name,
      do: add_error(changeset, :name, "clip.error.name_too_long", count: @max_name),
      else: changeset
  end

  defp validate_order(changeset) do
    with {:ok, start} <- parse_start(get_field(changeset, :start)),
         {:ok, finish} <- ClipTime.parse(get_field(changeset, :end) |> to_string()),
         true <- finish <= start do
      add_error(changeset, :end, "clip.error.end_after_start")
    else
      _ -> changeset
    end
  end

  defp parse_start(value) do
    case value |> to_string() |> String.trim() do
      "" -> {:ok, 0}
      text -> ClipTime.parse(text)
    end
  end
end
