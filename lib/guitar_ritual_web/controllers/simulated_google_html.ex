# Compiled only with the simulated Google. Not product UI, so its text is not
# in the catalog (the catalog-coverage test skips it by path).
if Application.compile_env(:guitar_ritual, :simulated_google, false) do
  defmodule GuitarRitualWeb.SimulatedGoogleHTML do
    @moduledoc false
    use GuitarRitualWeb, :html

    embed_templates "simulated_google_html/*"
  end
end
