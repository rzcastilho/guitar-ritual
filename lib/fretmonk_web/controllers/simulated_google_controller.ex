# Compiled only with the simulated Google (dev, test, e2e; R-02, FR-019).
if Application.compile_env(:fretmonk, :simulated_google, false) do
  defmodule FretmonkWeb.SimulatedGoogleController do
    @moduledoc """
    The simulated Google consent screen and its decisions: continue, decline or
    fail, with knobs to tamper with the returned state or replay a code.
    """
    use FretmonkWeb, :controller

    alias Fretmonk.Accounts.SimulatedGoogle.Store

    @authorize_params ~w(client_id redirect_uri state nonce code_challenge)
    @callback_path "/auth/google/callback"
    @persona %{
      "sub" => "sim-0001",
      "name" => "Ana Simulada",
      "email" => "ana@example.test",
      # No default picture (#52): an unresolvable URL logged a console error on every page.
      # The avatar falls back to initials; a spec that needs a picture fills one in.
      "picture" => ""
    }

    def authorize(conn, params) do
      if valid_request?(params) do
        conn
        |> put_resp_header("cache-control", "no-store")
        # The provider's page is not ours: it follows the system, whoever is signed in.
        |> assign(:current_scope, nil)
        |> render(:authorize,
          request: Map.take(params, @authorize_params),
          persona: @persona
        )
      else
        conn |> put_status(:bad_request) |> text("invalid authorize request")
      end
    end

    def decide(conn, %{"action" => action} = params) do
      if valid_request?(params) do
        state = if params["tamper_state"] == "1", do: "tampered-state", else: params["state"]

        redirect(conn,
          external: callback_url(params["redirect_uri"], answer(action, state, params))
        )
      else
        conn |> put_status(:bad_request) |> text("invalid authorize request")
      end
    end

    defp answer("continue", state, params) do
      code =
        case params["reuse_code"] do
          reuse when is_binary(reuse) and reuse != "" ->
            reuse

          _ ->
            Store.issue(%{
              identity: identity(params),
              nonce: params["nonce"],
              code_challenge: params["code_challenge"]
            })
        end

      [code: code, state: state]
    end

    defp answer("decline", state, _params), do: [error: "access_denied", state: state]
    defp answer(_fail, state, _params), do: [error: "temporarily_unavailable", state: state]

    defp identity(params) do
      %{
        sub: field(params, "sub"),
        name: field(params, "name"),
        email: field(params, "email"),
        picture: field(params, "picture")
      }
    end

    defp field(params, name) do
      if params["omit_" <> name] in ["true", "on", "1"], do: nil, else: params[name]
    end

    defp valid_request?(params) do
      Enum.all?(@authorize_params, &is_binary(params[&1])) and
        match?(%URI{path: @callback_path}, URI.parse(params["redirect_uri"]))
    end

    defp callback_url(redirect_uri, query), do: redirect_uri <> "?" <> URI.encode_query(query)
  end
end
