defmodule FretmonkWeb.PublicPlanHTML do
  @moduledoc """
  Pages the plan addresses answer with before the LiveView runs: the "too many requests" page
  of the rate limit (spec 059, FR-023). `reject_rate_limited/2` is the one answer shared by
  `FretmonkWeb.Plugs.PublicPlanGate` and `FretmonkWeb.Plugs.GalleryListGate` (spec 060).
  """
  use FretmonkWeb, :html

  import Plug.Conn, only: [halt: 1, put_resp_header: 3, put_status: 2]

  embed_templates "public_plan_html/*"

  @doc """
  Halts `conn` with status 429, `retry-after`, `cache-control: no-store, private`,
  `x-robots-tag: noindex` and the "too many requests" page, which holds nothing of the page asked
  for.
  """
  @spec reject_rate_limited(Plug.Conn.t(), pos_integer()) :: Plug.Conn.t()
  def reject_rate_limited(conn, retry_after_s) do
    conn
    |> put_status(429)
    |> put_resp_header("retry-after", Integer.to_string(retry_after_s))
    |> put_resp_header("cache-control", "no-store, private")
    |> put_resp_header("x-robots-tag", "noindex")
    |> Phoenix.Controller.put_view(html: __MODULE__)
    |> Plug.Conn.assign(:page_title, gettext("gallery.rate_limited.heading"))
    |> Phoenix.Controller.render(:rate_limited)
    |> halt()
  end
end
