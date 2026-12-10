# Compiled only with the simulated Google. Not product UI, so its text is not
# in the catalog (the catalog-coverage test skips it by path).
if Application.compile_env(:fretmonk, :simulated_google, false) do
  defmodule FretmonkWeb.SimulatedGoogleHTML do
    @moduledoc false
    use FretmonkWeb, :html

    embed_templates "simulated_google_html/*"
  end
end
