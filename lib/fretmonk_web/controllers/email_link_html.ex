defmodule FretmonkWeb.EmailLinkHTML do
  @moduledoc """
  The page of a sign-in link that no longer works (spec 066, contracts/http-routes.md
  `/auth/email/open`).
  """
  use FretmonkWeb, :html

  embed_templates "email_link_html/*"
end
