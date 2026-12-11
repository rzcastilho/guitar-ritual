defmodule Fretmonk.Progress.Sample do
  @moduledoc """
  The fixed sample week shown while a user has no completed session and no tempo entry
  (research.md R-09): 45, 50 and 40 minutes on Monday to Wednesday, 3 sessions, 7 tempos and
  three exercises. Exercise names are Gettext msgids, translated when the rows are built.
  """

  @minutes [45, 50, 40, 0, 0, 0, 0]
  @sessions 3
  @exercises [
    %{
      name_key: "progress.sample.exercise.alternate_picking",
      first: 88,
      last: 96,
      entries: 3,
      target: 120
    },
    %{
      name_key: "progress.sample.exercise.sweep_arpeggios",
      first: 70,
      last: 74,
      entries: 2,
      target: 90
    },
    %{name_key: "progress.sample.exercise.chromatic", first: 60, last: 72, entries: 2, target: 80}
  ]

  @doc "Minutes of Monday to Sunday."
  @spec minutes() :: [non_neg_integer()]
  def minutes, do: @minutes

  @doc "Number of sample sessions."
  @spec sessions() :: non_neg_integer()
  def sessions, do: @sessions

  @doc "Number of sample tempo entries (the sum of the sample exercises' entries)."
  @spec tempos() :: non_neg_integer()
  def tempos, do: Enum.sum(Enum.map(@exercises, & &1.entries))

  @doc "The sample exercises, in display order, with untranslated `name_key`s."
  @spec exercises() :: [map()]
  def exercises, do: @exercises
end
