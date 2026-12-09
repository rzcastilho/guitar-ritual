defmodule GuitarRitualWeb.AuthHTML do
  @moduledoc """
  The sign-in outcome page shown inside the popup.
  """
  use GuitarRitualWeb, :html

  embed_templates "auth_html/*"

  @doc "Where the no-JS fallback link goes: the destination, or the sign-in screen."
  def continue_href(:success, destination), do: destination
  def continue_href(outcome, _destination), do: ~p"/sign-in?#{[outcome: outcome]}"
end
