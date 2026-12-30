defmodule FretmonkWeb.ReminderOffHTML do
  @moduledoc """
  Pages of the turn-off link of a reminder email: the confirmation and the neutral "link no
  longer valid" page (spec 063, contracts/ui-reminders.md §§ 2–3).
  """
  use FretmonkWeb, :html

  embed_templates "reminder_off_html/*"
end
