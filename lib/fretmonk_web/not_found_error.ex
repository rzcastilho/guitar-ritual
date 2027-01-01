defmodule FretmonkWeb.NotFoundError do
  @moduledoc """
  Raised by a LiveView for an address that must look unknown (an id that is not the account's, an
  account that never paid while sales are closed). Its status is 404, so the error page is the one
  of an unknown address and nothing tells the visitor the route exists.
  """
  defexception message: "not found", plug_status: 404
end
