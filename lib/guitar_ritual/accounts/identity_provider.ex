defmodule GuitarRitual.Accounts.IdentityProvider do
  @moduledoc """
  Behaviour between the web layer and Google or its simulator
  (contracts/identity-provider.md).
  """

  @type attempt :: %{
          state: String.t(),
          verifier: String.t(),
          nonce: String.t(),
          return_to: String.t() | nil,
          started_at: integer()
        }
  @type identity :: %{
          sub: String.t() | nil,
          email: String.t() | nil,
          name: String.t() | nil,
          picture: String.t() | nil
        }
  @type failure :: :not_configured | :provider_error | :rejected

  @callback authorize_url(attempt, redirect_uri :: String.t()) ::
              {:ok, String.t()} | {:error, :not_configured}

  @callback exchange(params :: map(), attempt, redirect_uri :: String.t()) ::
              {:ok, identity} | {:error, failure}
end
