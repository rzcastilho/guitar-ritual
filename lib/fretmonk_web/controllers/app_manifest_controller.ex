defmodule FretmonkWeb.AppManifestController do
  @moduledoc """
  The web app manifest at `/manifest.webmanifest` (specs/064-installable-app/contracts/app-manifest.md).
  Same answer for everyone, no session; `no-cache` so a changed icon or color reaches installed
  copies the next time they open.
  """
  use FretmonkWeb, :controller

  alias FretmonkWeb.AppManifest

  def show(conn, _params) do
    conn
    |> put_resp_content_type("application/manifest+json")
    |> put_resp_header("cache-control", "no-cache")
    |> send_resp(200, Jason.encode!(AppManifest.manifest()))
  end
end
