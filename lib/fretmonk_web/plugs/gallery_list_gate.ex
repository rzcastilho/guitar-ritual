defmodule FretmonkWeb.Plugs.GalleryListGate do
  @moduledoc """
  Counts each opening of the gallery list against the client address (spec 060, FR-021).

  The `:gallery_list` bucket of `FretmonkWeb.PublicPlanLimiter` is independent of the
  `:plan_page` bucket of the plan addresses. An accepted opening leaves the conn untouched (the
  list is indexable and its status is whatever the LiveView sets); over the limit the conn is
  halted with the shared 429 answer, which holds nothing of the list.

  Only requests that pass the router pipeline are counted: `push_patch`, `show_more` and socket
  reconnects never reach this plug.
  """
  alias FretmonkWeb.{ClientAddress, PublicPlanHTML, PublicPlanLimiter}

  def init(opts), do: opts

  def call(conn, _opts) do
    case PublicPlanLimiter.hit(:gallery_list, ClientAddress.from_conn(conn)) do
      :ok -> conn
      {:limited, retry_after_s} -> PublicPlanHTML.reject_rate_limited(conn, retry_after_s)
    end
  end
end
