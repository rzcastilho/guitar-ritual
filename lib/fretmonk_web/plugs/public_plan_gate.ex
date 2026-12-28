defmodule FretmonkWeb.Plugs.PublicPlanGate do
  @moduledoc """
  Status and robots header of the four plan addresses a visitor may open (spec 059,
  contracts/http-routes.md "Responses of the four addresses", R-07).

  The target comes from the route params and `Fretmonk.Gallery.access/2` decides, for the
  conn's scope or `nil`:

  - `:unavailable`: status 404 and `x-robots-tag: noindex`; the page still renders the "plan not
    available" component, so every cause looks the same.
  - `:sign_in_required`: `x-robots-tag: noindex`, status unchanged (the sign-in-required page).
  - `:readable`: nothing is set.

  Before that, the opening is counted against the client address (`FretmonkWeb.PublicPlanLimiter`,
  FR-023): over the limit the conn is halted with status 429, `retry-after`, `no-store` and
  `noindex`, and the page holds nothing of the plan. Otherwise the conn is never halted: the
  LiveView renders every case.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Plug.Conn

  alias Fretmonk.Gallery
  alias FretmonkWeb.{ClientAddress, PublicPlanHTML, PublicPlanLimiter}

  def init(opts), do: opts

  def call(conn, _opts) do
    case PublicPlanLimiter.hit(ClientAddress.from_conn(conn)) do
      :ok -> authorize(conn)
      {:limited, retry_after_s} -> rate_limited(conn, retry_after_s)
    end
  end

  defp rate_limited(conn, retry_after_s) do
    conn
    |> put_status(429)
    |> put_resp_header("retry-after", Integer.to_string(retry_after_s))
    |> put_resp_header("cache-control", "no-store, private")
    |> noindex()
    |> Phoenix.Controller.put_view(html: PublicPlanHTML)
    |> assign(:page_title, gettext("gallery.rate_limited.heading"))
    |> Phoenix.Controller.render(:rate_limited)
    |> halt()
  end

  defp authorize(conn) do
    case Gallery.access(conn.assigns[:current_scope], target(conn.path_params)) do
      :readable -> conn
      :sign_in_required -> noindex(conn)
      :unavailable -> conn |> put_status(404) |> noindex()
    end
  end

  defp noindex(conn), do: put_resp_header(conn, "x-robots-tag", "noindex")

  defp target(%{"key" => key, "template_key" => template_key}),
    do: {:team_exercise, key, template_key}

  defp target(%{"key" => key}), do: {:team_plan, key}
  defp target(%{"id" => id, "ref" => ref}), do: {:publication_exercise, id, ref}
  defp target(%{"id" => id}), do: {:publication, id}
  defp target(_params), do: :none
end
