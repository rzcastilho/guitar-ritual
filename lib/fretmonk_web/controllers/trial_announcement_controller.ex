defmodule FretmonkWeb.TrialAnnouncementController do
  @moduledoc """
  Dismisses the on-screen announcement of the opening (spec 072, R-09; contracts/ui-and-routes.md).

  A plain form post, so it works from a LiveView and from a controller page alike. The owner is the
  session's scope only. The answer is a redirect back to where the person was: the `return_to`
  param when it is a local path, else the path of the `Referer`, else the home page.
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Billing.Trials
  alias FretmonkWeb.ReturnTo

  @doc "`POST /account/trial-announcement/dismiss`: stores the dismissal once, idempotently."
  def dismiss(%{assigns: %{current_scope: scope}} = conn, params) do
    :ok = Trials.dismiss_announcement(scope)

    conn
    |> put_resp_header("cache-control", "no-store")
    |> redirect(to: destination(conn, params))
  end

  defp destination(conn, params) do
    ReturnTo.sanitize(params["return_to"]) || referer_path(conn) || ~p"/"
  end

  # Only the path of a referrer on this site counts; anything else is the home page.
  defp referer_path(conn) do
    with [referer | _] <- get_req_header(conn, "referer"),
         %URI{host: host} = uri when host == conn.host <- URI.parse(referer) do
      ReturnTo.sanitize(if uri.query, do: uri.path <> "?" <> uri.query, else: uri.path)
    else
      _ -> nil
    end
  end
end
