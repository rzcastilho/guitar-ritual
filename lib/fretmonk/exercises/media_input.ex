defmodule Fretmonk.Exercises.MediaInput do
  @moduledoc """
  The time, name and order rules shared by the add-clip and add-audio forms (issue #70).

  Start and end are optional `m:ss` texts, end must come after start (a missing start counts
  as 0), and a name is optional up to 100 characters. Error keys keep the form's prefix,
  `clip` or `audio`, so each form reports its own catalog texts. Link rules stay per form.
  """
  import Ecto.Changeset

  alias Fretmonk.Exercises.ClipTime

  @max_name 100

  @type prefix :: String.t()

  @doc "Adds the format or range error of an optional `m:ss` field."
  @spec validate_time(Ecto.Changeset.t(), atom(), prefix()) :: Ecto.Changeset.t()
  def validate_time(changeset, field, prefix) do
    case text(get_field(changeset, field)) do
      "" -> changeset
      value -> check_time(changeset, field, ClipTime.parse(value), prefix)
    end
  end

  @doc "Adds the too-long error of the optional name."
  @spec validate_name(Ecto.Changeset.t(), prefix()) :: Ecto.Changeset.t()
  def validate_name(changeset, prefix) do
    if String.length(text(get_field(changeset, :name))) > @max_name,
      do: add_error(changeset, :name, prefix <> ".error.name_too_long", count: @max_name),
      else: changeset
  end

  @doc "Adds the end-after-start error; a missing start counts as 0."
  @spec validate_order(Ecto.Changeset.t(), prefix()) :: Ecto.Changeset.t()
  def validate_order(changeset, prefix) do
    start = seconds(get_field(changeset, :start))
    finish = seconds(get_field(changeset, :end))

    if is_integer(finish) and finish <= (start || 0),
      do: add_error(changeset, :end, prefix <> ".error.end_after_start"),
      else: changeset
  end

  @doc "The start, end and name values of a valid changeset; blanks become nil."
  @spec values(Ecto.Changeset.t()) :: %{
          start_seconds: non_neg_integer() | nil,
          end_seconds: non_neg_integer() | nil,
          name: String.t() | nil
        }
  def values(changeset) do
    %{
      start_seconds: seconds(get_field(changeset, :start)),
      end_seconds: seconds(get_field(changeset, :end)),
      name: name(get_field(changeset, :name))
    }
  end

  @doc "A trimmed name, or nil when blank."
  @spec name(term()) :: String.t() | nil
  def name(value) do
    case text(value) do
      "" -> nil
      name -> name
    end
  end

  defp check_time(changeset, _field, {:ok, _}, _prefix), do: changeset

  defp check_time(changeset, field, {:error, :format}, prefix),
    do: add_error(changeset, field, prefix <> ".error.time_format")

  defp check_time(changeset, field, {:error, :too_long}, prefix),
    do: add_error(changeset, field, prefix <> ".error.time_too_long")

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
