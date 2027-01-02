defmodule FretmonkWeb.Plugs.RequireSalesOpen do
  @moduledoc """
  Makes every buying address look unknown while sales are closed (spec 070, R-12, FR-017).

  Runs in the `:sales_open` router pipeline **before** authentication, so a signed-out visitor
  learns nothing either. It raises `FretmonkWeb.SalesClosedError` (status 404, the page of an
  unknown address). Webhooks and the Pix reminders stop page never go through it: a payment already
  made must still count, and a reminder must still stop.
  """
  alias Fretmonk.Billing.Sales
  alias FretmonkWeb.SalesClosedError

  def init(opts), do: opts

  def call(conn, _opts) do
    if Sales.open?(), do: conn, else: raise(SalesClosedError)
  end
end
