defmodule FretmonkWeb.FretboardCatalog do
  @moduledoc """
  Declares the Gettext ids of the fretboard feature (022, `contracts/ui-fretboard.md` § 5), so
  `mix gettext.extract` keeps them in the catalogs while their callers are added story by story.
  Each id leaves this list when its caller lands.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  @doc "The ids still waiting for a caller (the error id is only ever looked up by name)."
  def pending_ids do
    [
      gettext_noop("fretboard.summary"),
      gettext_noop("fretboard.summary.blank"),
      gettext_noop("plan.block.fretboard"),
      gettext_noop("exercise.material.fretboard"),
      gettext_noop("exercise.material.tablature_and_fretboard"),
      ngettext_noop(
        "exercise.material.videos_and_fretboard.one",
        "exercise.material.videos_and_fretboard.other"
      ),
      ngettext_noop(
        "exercise.material.videos_tablature_and_fretboard.one",
        "exercise.material.videos_tablature_and_fretboard.other"
      ),
      dgettext_noop("errors", "fretboard.error.invalid")
    ]
  end
end
