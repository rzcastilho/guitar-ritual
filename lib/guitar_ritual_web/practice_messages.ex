defmodule GuitarRitualWeb.PracticeMessages do
  @moduledoc """
  Server-side texts of the Practice screen (contracts/ui-practice-screen.md §§ 1, 8): the
  shell around the engine and the messages of the `load` / `load_day` replies. Everything
  else on the screen is drawn by the client from `pt-BR.json`.
  """
  use Gettext, backend: GuitarRitualWeb.Gettext

  @doc "The page's h1."
  def heading, do: gettext("practice.heading")

  @doc "Shown inside the engine until `load` replies."
  def loading, do: gettext("practice.loading")

  @doc "The no-plan state (FR-001)."
  def no_plan, do: gettext("practice.no_plan.body")

  @doc "Label of the link from the no-plan state to the Plan."
  def no_plan_link, do: gettext("practice.no_plan.link")

  @doc "The no-active-plan state: plans exist but none is active."
  def no_active_plan, do: gettext("practice.no_active_plan")

  @doc "Label of the link from the no-active state to the plan list."
  def choose_plan, do: gettext("practice.choose_plan")

  @doc "The device date is outside the accepted window."
  def invalid_date, do: dgettext("errors", "practice.error.invalid_date")

  @doc "The session could not be loaded; the hook retries."
  def load_failed, do: dgettext("errors", "practice.error.load_failed")

  @doc "The chosen weekday has no blocks."
  def empty_day, do: dgettext("errors", "practice.error.empty_day")
end
