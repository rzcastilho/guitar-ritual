defmodule GuitarRitual.Gallery.Topic do
  @moduledoc "The fixed list of ready-made plan topics (data-model.md § 8)."
  use Gettext, backend: GuitarRitualWeb.Gettext

  @values ~w(technique scales chords rhythm improvisation music-theory ear-training repertoire)

  @type t :: String.t()

  @doc "The topics in display order."
  @spec values() :: [t()]
  def values, do: @values

  @doc "Parses a value of the fixed list; anything else is `:error`."
  @spec cast(term()) :: {:ok, t()} | :error
  def cast(value) when value in @values, do: {:ok, value}
  def cast(_), do: :error

  @doc "Translated name, looked up at render time."
  @spec label(t()) :: String.t()
  def label("technique"), do: gettext("gallery.topic.technique")
  def label("scales"), do: gettext("gallery.topic.scales")
  def label("chords"), do: gettext("gallery.topic.chords")
  def label("rhythm"), do: gettext("gallery.topic.rhythm")
  def label("improvisation"), do: gettext("gallery.topic.improvisation")
  def label("music-theory"), do: gettext("gallery.topic.music_theory")
  def label("ear-training"), do: gettext("gallery.topic.ear_training")
  def label("repertoire"), do: gettext("gallery.topic.repertoire")
end
