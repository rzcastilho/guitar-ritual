defmodule FretmonkWeb.SalesClosedError do
  @moduledoc """
  Raised by `FretmonkWeb.Plugs.RequireSalesOpen` while sales are closed. Its status is 404, so the
  error page is the one of an unknown address and nothing tells a visitor the route exists (R-12).
  """
  defexception message: "sales are closed", plug_status: 404
end
