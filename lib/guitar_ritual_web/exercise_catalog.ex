defmodule GuitarRitualWeb.ExerciseCatalog do
  @moduledoc """
  Declares the Gettext ids that the reworked exercise list and editor render (014,
  `contracts/catalog-keys.md` § 1), so `mix gettext.extract` keeps them in `default.pot` while
  their callers are added story by story. Each id leaves this list when its caller lands; the
  module itself is deleted by the dead-code pass (T051).
  """
  use Gettext, backend: GuitarRitualWeb.Gettext

  @doc "The ids still waiting for a caller."
  def pending_ids do
    [
      gettext_noop("exercises.delete_named"),
      gettext_noop("exercises.confirm_delete_named"),
      gettext_noop("common.delete"),
      gettext_noop("common.confirm_delete"),
      gettext_noop("common.decrease"),
      gettext_noop("common.increase"),
      gettext_noop("exercises.delete_failed"),
      gettext_noop("editor.summary.in_plan"),
      gettext_noop("editor.summary.videos"),
      gettext_noop("editor.video.title"),
      gettext_noop("editor.video.length"),
      gettext_noop("editor.video.loop"),
      gettext_noop("editor.video.remove"),
      gettext_noop("editor.video.name_placeholder"),
      gettext_noop("editor.error.name"),
      gettext_noop("brand.home_link"),
      gettext_noop("exercises.search.placeholder")
    ]
  end
end
