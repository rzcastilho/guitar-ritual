defmodule GuitarRitual.Gallery.Level do
  @moduledoc "The fixed list of ready-made plan levels (data-model.md § 8)."
  use Gettext, backend: GuitarRitualWeb.Gettext

  @values ["beginner", "intermediate", "advanced"]

  @type t :: String.t()

  @doc "The levels in display order."
  @spec values() :: [t()]
  def values, do: @values

  @doc "Parses a value of the fixed list; anything else is `:error`."
  @spec cast(term()) :: {:ok, t()} | :error
  def cast(value) when value in @values, do: {:ok, value}
  def cast(_), do: :error

  @doc "Translated name, looked up at render time."
  @spec label(t()) :: String.t()
  def label("beginner"), do: gettext("gallery.level.beginner")
  def label("intermediate"), do: gettext("gallery.level.intermediate")
  def label("advanced"), do: gettext("gallery.level.advanced")
end
