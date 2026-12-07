# Compiled only when the simulated Google is enabled (dev, test, e2e); a
# production build has no such module (R-02, FR-019).
if Application.compile_env(:guitar_ritual, :simulated_google, false) do
  defmodule GuitarRitual.Accounts.SimulatedGoogle do
    @moduledoc """
    A local stand-in for Google: its consent screen is an in-app page and its
    authorization codes are redeemed from `SimulatedGoogle.Store`, with the same
    PKCE and nonce checks the real provider is held to (R-02).
    """
    @behaviour GuitarRitual.Accounts.IdentityProvider

    alias GuitarRitual.Accounts.Google
    alias GuitarRitual.Accounts.SimulatedGoogle.Store

    @client_id "simulated-google-client"

    @doc "The client id the simulator's consent screen is addressed with."
    def client_id, do: @client_id

    @impl true
    def authorize_url(attempt, redirect_uri) do
      query =
        URI.encode_query(%{
          "response_type" => "code",
          "client_id" => @client_id,
          "redirect_uri" => redirect_uri,
          "state" => attempt.state,
          "nonce" => attempt.nonce,
          "code_challenge" => Google.code_challenge(attempt.verifier)
        })

      {:ok, "/__simulated_google/authorize?" <> query}
    end

    @impl true
    def exchange(%{"code" => code}, attempt, _redirect_uri) when is_binary(code) do
      with {:ok, grant} <- Store.redeem(code),
           true <- grant.code_challenge == Google.code_challenge(attempt.verifier),
           true <- grant.nonce == attempt.nonce do
        {:ok, grant.identity}
      else
        _ -> {:error, :rejected}
      end
    end

    def exchange(_params, _attempt, _redirect_uri), do: {:error, :rejected}
  end
end
