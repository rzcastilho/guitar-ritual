defmodule FretmonkWeb.ProReminderOffHTML do
  @moduledoc """
  Pages of the Pix reminder stop link (spec 070, contracts/http-routes.md § 5): the confirmation
  with its button, the "stopped" page and the neutral "link no longer valid" page. None names the
  address or the plan.
  """
  use FretmonkWeb, :html

  embed_templates "pro_reminder_off_html/*"
end
