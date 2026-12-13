defmodule FretmonkWeb.PublishCatalog do
  @moduledoc """
  Declares the Gettext ids shared by the publish-a-plan stories (037): form and refusal
  messages that arrive as changeset error keys, the gallery source labels, the author line and
  the copy mark. Declared here so `mix gettext.extract` keeps them in `default.pot` while their
  callers are added story by story; an id leaves this list when a caller uses it directly, and
  the module goes with the dead-code pass.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  @doc "The ids the contexts return as error keys or the screens look up later."
  def ids do
    [
      gettext_noop("publish.error.title_required"),
      gettext_noop("publish.error.title_too_long"),
      gettext_noop("publish.error.title_invalid"),
      gettext_noop("publish.error.description_required"),
      gettext_noop("publish.error.description_too_long"),
      gettext_noop("publish.error.description_invalid"),
      gettext_noop("publish.error.level_invalid"),
      gettext_noop("publish.error.topics_required"),
      gettext_noop("publish.error.topics_invalid"),
      gettext_noop("publish.error.invalid"),
      gettext_noop("publish.error.already_published"),
      gettext_noop("publish.error.no_blocks"),
      gettext_noop("publish.error.invalid_media"),
      gettext_noop("publish.error.not_found"),
      gettext_noop("publish.error.failed"),
      ngettext_noop(
        "publish.error.rate_limited_minutes",
        "publish.error.rate_limited_minutes.other"
      ),
      ngettext_noop("publish.error.rate_limited_hours", "publish.error.rate_limited_hours.other"),
      gettext_noop("gallery.source.label"),
      gettext_noop("gallery.source.all"),
      gettext_noop("gallery.source.team"),
      gettext_noop("gallery.source.community"),
      gettext_noop("gallery.author.by"),
      gettext_noop("gallery.tag.yours"),
      gettext_noop("plan.copy.community_mark")
    ]
  end
end
