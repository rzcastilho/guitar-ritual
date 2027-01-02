defmodule FretmonkWeb.TierCopy do
  @moduledoc """
  The words of the Free and Pro comparison, shared by the plans page (070) and the landing page
  (072): the name of each limit, its value and the name of each Pro tool. The numbers and the tool
  list come from `Fretmonk.Entitlements.comparison/0`; only their labels live here.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  alias FretmonkWeb.Format

  @limit_keys [
    :exercises,
    :plans,
    :active_plans,
    :clips_per_exercise,
    :audio_links_per_exercise,
    :tablatures_per_exercise,
    :kept_takes_per_exercise,
    :history_weeks
  ]

  @doc "The limits the comparison lists, in display order."
  @spec limit_keys() :: [atom()]
  def limit_keys, do: @limit_keys

  @doc "A limit's value: a number, \"Unlimited\" or \"None\"."
  def limit_value(:unlimited), do: gettext("pro_page.value.unlimited")
  def limit_value(0), do: gettext("pro_page.value.none")
  def limit_value(number) when is_integer(number), do: Format.decimal(number, 0)

  @doc "The name of a limit."
  def limit_label(:exercises), do: gettext("pro_page.limit.exercises")
  def limit_label(:plans), do: gettext("pro_page.limit.plans")
  def limit_label(:active_plans), do: gettext("pro_page.limit.active_plans")
  def limit_label(:clips_per_exercise), do: gettext("pro_page.limit.clips_per_exercise")

  def limit_label(:audio_links_per_exercise),
    do: gettext("pro_page.limit.audio_links_per_exercise")

  def limit_label(:tablatures_per_exercise),
    do: gettext("pro_page.limit.tablatures_per_exercise")

  def limit_label(:kept_takes_per_exercise),
    do: gettext("pro_page.limit.kept_takes_per_exercise")

  def limit_label(:history_weeks), do: gettext("pro_page.limit.history_weeks")

  @doc "The name of a Pro tool, given as `Entitlements.locked_tools/1` lists it."
  def tool_label("add_backing_audio"), do: gettext("pro_page.tool.add_backing_audio")
  def tool_label("audio_speed"), do: gettext("pro_page.tool.audio_speed")
  def tool_label("clip_speed"), do: gettext("pro_page.tool.clip_speed")
  def tool_label("edit_caged"), do: gettext("pro_page.tool.edit_caged")
  def tool_label("edit_drawings"), do: gettext("pro_page.tool.edit_drawings")
  def tool_label("edit_fretboard_regions"), do: gettext("pro_page.tool.edit_fretboard_regions")
  def tool_label("note_reader"), do: gettext("pro_page.tool.note_reader")
  def tool_label("speed_trainer"), do: gettext("pro_page.tool.speed_trainer")
end
