defmodule GuitarRitual.Plans.Day do
  @moduledoc """
  The seven days of the week plan, Monday = 1 … Sunday = 7 (data-model.md `Block.day`).
  """
  use Gettext, backend: GuitarRitualWeb.Gettext

  @days 1..7

  @doc "The translated day name, looked up at render time."
  def label(1), do: gettext("plan.day.monday")
  def label(2), do: gettext("plan.day.tuesday")
  def label(3), do: gettext("plan.day.wednesday")
  def label(4), do: gettext("plan.day.thursday")
  def label(5), do: gettext("plan.day.friday")
  def label(6), do: gettext("plan.day.saturday")
  def label(7), do: gettext("plan.day.sunday")

  @doc "The day numbers in display order."
  def all, do: Enum.to_list(@days)

  @doc "True when `day` is an integer from 1 to 7."
  def valid?(day), do: is_integer(day) and day in @days

  @doc "The catalog key of the day name."
  def name_key(1), do: "plan.day.monday"
  def name_key(2), do: "plan.day.tuesday"
  def name_key(3), do: "plan.day.wednesday"
  def name_key(4), do: "plan.day.thursday"
  def name_key(5), do: "plan.day.friday"
  def name_key(6), do: "plan.day.saturday"
  def name_key(7), do: "plan.day.sunday"
end
