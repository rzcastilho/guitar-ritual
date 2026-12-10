defmodule FretmonkWeb.TablatureCatalog do
  @moduledoc """
  Declares the Gettext ids of the tablature feature (021, `contracts/ui-tablature.md` § 3), so
  `mix gettext.extract` keeps them in the catalogs while their callers are added story by story.
  Each id leaves this list when its caller lands.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  @doc "The ids still waiting for a caller (the error ids are only ever looked up by name)."
  def pending_ids do
    [
      gettext_noop("tablature.dialog.signature.title"),
      gettext_noop("tablature.dialog.tuning.title"),
      gettext_noop("tablature.tuning.standard"),
      gettext_noop("tablature.tuning.drop_d"),
      gettext_noop("tablature.tuning.half_step_down"),
      dgettext_noop("errors", "tablature.error.invalid"),
      dgettext_noop("errors", "tablature.error.tuning_invalid")
    ]
  end
end
