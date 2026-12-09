defmodule GuitarRitual.Exercises.Category do
  @moduledoc """
  The fixed, ordered list of exercise categories (data-model.md § 2).
  """
  use Gettext, backend: GuitarRitualWeb.Gettext

  @values [:warm_up, :technique, :theory, :repertoire, :improvisation, :ear_training]
  @by_string Map.new(@values, &{Atom.to_string(&1), &1})

  @type t :: :warm_up | :technique | :theory | :repertoire | :improvisation | :ear_training

  @doc "The categories in display order."
  def all, do: @values

  @doc "Alias of `all/0`, for `Ecto.Enum`."
  def values, do: @values

  @doc "Translated name, looked up at render time."
  def label(:warm_up), do: gettext("exercise.category.warm_up")
  def label(:technique), do: gettext("exercise.category.technique")
  def label(:theory), do: gettext("exercise.category.theory")
  def label(:repertoire), do: gettext("exercise.category.repertoire")
  def label(:improvisation), do: gettext("exercise.category.improvisation")
  def label(:ear_training), do: gettext("exercise.category.ear_training")

  @doc "The CSS custom property holding the category colour."
  def css_token(category) when category in @values do
    "--gr-color-category-" <> suffix(category)
  end

  defp suffix(:warm_up), do: "warmup"
  defp suffix(:ear_training), do: "ear"
  defp suffix(category), do: Atom.to_string(category)

  @doc "Parses a string from the fixed list; anything else is `nil`."
  def parse(string) when is_binary(string), do: Map.get(@by_string, string)
  def parse(category) when category in @values, do: category
  def parse(_), do: nil
end
