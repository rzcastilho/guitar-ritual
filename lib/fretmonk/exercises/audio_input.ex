defmodule Fretmonk.Exercises.AudioInput do
  @moduledoc """
  The add-audio form input (data-model.md § 4). Schemaless and never persisted: `apply/1`
  turns valid text into the values of an audio item, and every field error is reported at once.
  """
  import Ecto.Changeset

  alias Fretmonk.Exercises.{AudioLink, ClipTime}

  @types %{url: :string, start: :string, end: :string, name: :string}
  @max_name 100

  @doc "A changeset of the typed `url`, `start`, `end` and `name`."
  def changeset(params) when is_map(params) do
    {%{}, @types}
    |> cast(params, Map.keys(@types), empty_values: [nil])
    |> validate_link()
    |> validate_time(:start)
    |> validate_time(:end)
    |> validate_name()
    |> validate_order()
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

    name =
      case changeset |> get_field(:name) |> to_string() |> String.trim() do
        "" -> nil
        name -> name
      end

    %{
      url: url,
      start_seconds: seconds(get_field(changeset, :start)),
      end_seconds: seconds(get_field(changeset, :end)),
      name: name
    }
  end

  defp validate_link(changeset) do
    case AudioLink.validate(get_field(changeset, :url)) do
      {:ok, _} -> changeset
      {:error, :required} -> add_error(changeset, :url, "audio.error.link_required")
      {:error, :invalid} -> add_error(changeset, :url, "audio.error.link_invalid")
      {:error, :too_long} -> add_error(changeset, :url, "audio.error.link_too_long")
    end
  end

  defp validate_time(changeset, field) do
    case text(get_field(changeset, field)) do
      "" -> changeset
      value -> check_time(changeset, field, ClipTime.parse(value))
    end
  end

  defp check_time(changeset, _field, {:ok, _}), do: changeset

  defp check_time(changeset, field, {:error, :format}),
    do: add_error(changeset, field, "audio.error.time_format")

  defp check_time(changeset, field, {:error, :too_long}),
    do: add_error(changeset, field, "audio.error.time_too_long")

  defp validate_name(changeset) do
    if String.length(text(get_field(changeset, :name))) > @max_name,
      do: add_error(changeset, :name, "audio.error.name_too_long", count: @max_name),
      else: changeset
  end

  defp validate_order(changeset) do
    start = seconds(get_field(changeset, :start))
    finish = seconds(get_field(changeset, :end))

    if is_integer(finish) and finish <= (start || 0),
      do: add_error(changeset, :end, "audio.error.end_after_start"),
      else: changeset
  end

  defp text(value), do: value |> to_string() |> String.trim()

  # Seconds of a typed time, or nil when empty or unparsable.
  defp seconds(value) do
    with value when value != "" <- text(value),
         {:ok, seconds} <- ClipTime.parse(value) do
      seconds
    else
      _ -> nil
    end
  end
end
