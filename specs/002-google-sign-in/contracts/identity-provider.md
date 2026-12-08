# Contract: Identity provider adapter (002-google-sign-in)

Internal Elixir behaviour between the web layer and Google / the simulator (R-01, R-02).

```elixir
@type attempt :: %{state: String.t(), verifier: String.t(), nonce: String.t(),
                   return_to: String.t() | nil, started_at: integer()}
@type identity :: %{sub: String.t() | nil, email: String.t() | nil,
                    name: String.t() | nil, picture: String.t() | nil}
@type failure :: :not_configured | :provider_error | :rejected

@callback authorize_url(attempt, redirect_uri :: String.t()) ::
            {:ok, String.t()} | {:error, :not_configured}
@callback exchange(params :: map(), attempt, redirect_uri :: String.t()) ::
            {:ok, identity} | {:error, failure}
```

- `params` is the callback query **after** `state` has been validated and `error` handled by the controller; adapters only see `%{"code" => code}`.
- `exchange/3` must: send `code`, `code_verifier`, `redirect_uri`, `client_id`, `client_secret`, `grant_type=authorization_code`; validate ID-token `iss`, `aud`, `exp`, `iat`, `nonce`; return raw claims as `identity` (normalisation is the `Accounts` context's job, R-06); discard all tokens. Network errors, timeouts (Req `receive_timeout: 10_000`, `retry: false`) and non-2xx → `{:error, :provider_error}`; claim failures → `{:error, :rejected}`.
- Implementations: `GuitarRitual.Accounts.Google` (all builds), `GuitarRitual.Accounts.SimulatedGoogle` (compiled only with `simulated_google: true`). The simulator's `exchange/3` returns `{:error, :rejected}` for unknown or already-redeemed codes and for a `code_challenge` that does not match `sha256(verifier)`, so replay/mismatch scenarios run through the same checks.

## Google OAuth client (manual, outside the backlog)

- Type: Web application. Authorised redirect URI: `https://<PHX_HOST>/auth/google/callback`. Scopes: `openid`, `email`, `profile` (non-sensitive; no verification review needed).
- Runtime env: `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`. Documented in `docs/operations/` by this feature.
