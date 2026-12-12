defmodule Fretmonk.Publications.PublishForm do
  @moduledoc """
  The values an owner enters to publish a plan (data-model.md § 6). In memory only: it is
  validated, previewed and then copied into a `Publication`.

  Topics are deduplicated and reordered to `Topic.values/0`, so the stored order is stable.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Gallery.{Level, Topic}

  @primary_key false

  @type t :: %__MODULE__{}

  embedded_schema do
    field :title, :string
    field :description, :string
    field :level, :string
    field :topics, {:array, :string}, default: []
  end

  @doc "Casts and validates `attrs`; `form` is an empty or prefilled `%PublishForm{}`."
  def changeset(%__MODULE__{} = form, attrs) do
    form
    |> cast(attrs, [:title, :description, :level, :topics])
    |> update_change(:title, &trim/1)
    |> update_change(:description, &trim/1)
    |> update_change(:topics, &normalize_topics/1)
    |> validate_text(:title, 100, "publish.error.title_required", "publish.error.title_too_long")
    |> validate_text(
      :description,
      2000,
      "publish.error.description_required",
      "publish.error.description_too_long"
    )
    |> validate_level()
    |> validate_topics()
  end

  @doc "The validated values as a plain map, or `{:error, changeset}`."
  def apply(changeset) do
    case apply_action(changeset, :insert) do
      {:ok, form} -> {:ok, Map.take(form, [:title, :description, :level, :topics])}
      {:error, changeset} -> {:error, changeset}
    end
  end

  defp trim(nil), do: nil
  defp trim(value), do: String.trim(value)

  # Blank input casts to nil over a prefilled value, so "required" reads the final field.
  defp validate_text(changeset, field, max, required, too_long) do
    value = get_field(changeset, field)

    cond do
      value in [nil, ""] -> add_error(changeset, field, required)
      String.length(value) > max -> add_error(changeset, field, too_long, limit: max)
      true -> changeset
    end
  end

  defp validate_level(changeset) do
    case Level.cast(get_field(changeset, :level)) do
      {:ok, _} -> changeset
      :error -> add_error(changeset, :level, "publish.error.level_invalid")
    end
  end

  # Anything outside the fixed list is dropped by `normalize_topics/1` only when it is a
  # string; a non-list or non-string entry is refused as invalid.
  defp validate_topics(changeset) do
    topics = get_field(changeset, :topics) || []

    cond do
      topics == [] ->
        add_error(changeset, :topics, "publish.error.topics_required")

      Enum.any?(topics, &(Topic.cast(&1) == :error)) ->
        add_error(changeset, :topics, "publish.error.topics_invalid")

      true ->
        changeset
    end
  end

  # Trim, drop blanks, deduplicate; valid topics go in `Topic.values/0` order and unknown ones
  # stay at the end so validation can refuse them.
  defp normalize_topics(topics) when is_list(topics) do
    topics =
      topics |> Enum.filter(&is_binary/1) |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    {known, unknown} = topics |> Enum.uniq() |> Enum.split_with(&(Topic.cast(&1) != :error))
    Enum.filter(Topic.values(), &(&1 in known)) ++ unknown
  end

  defp normalize_topics(_), do: []
end
