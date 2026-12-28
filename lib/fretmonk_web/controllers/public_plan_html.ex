defmodule FretmonkWeb.PublicPlanHTML do
  @moduledoc """
  Pages the plan addresses answer with before the LiveView runs: the "too many requests" page
  of the rate limit (spec 059, FR-023).
  """
  use FretmonkWeb, :html

  embed_templates "public_plan_html/*"
end
