defmodule GuitarRitual.Accounts.Google do
  @moduledoc """
  The real Google identity provider: OpenID Connect authorization code flow
  with PKCE, `state` and `nonce` (R-01, contracts/identity-provider.md).

  The ID token arrives over TLS straight from the token endpoint, so its
  signature check is replaced by TLS validation (OIDC Core 3.1.3.7); its claims
  are validated and every token is discarded as soon as the claims are read.
  """
  @behaviour GuitarRitual.Accounts.IdentityProvider

  alias GuitarRitual.Clock

  @authorize_url "https://accounts.google.com/o/oauth2/v2/auth"
  @token_url "https://oauth2.googleapis.com/token"
  @issuers ["https://accounts.google.com", "accounts.google.com"]
  @clock_skew 60

  @impl true
  def authorize_url(attempt, redirect_uri) do
    with {:ok, client_id, _secret} <- credentials() do
      query =
        URI.encode_query(%{
          "response_type" => "code",
          "client_id" => client_id,
          "redirect_uri" => redirect_uri,
          "scope" => "openid email profile",
          "state" => attempt.state,
          "nonce" => attempt.nonce,
          "code_challenge" => code_challenge(attempt.verifier),
          "code_challenge_method" => "S256",
          "prompt" => "select_account",
          "access_type" => "online"
        })

      {:ok, @authorize_url <> "?" <> query}
    end
  end

  @impl true
  def exchange(%{"code" => code}, attempt, redirect_uri) when is_binary(code) do
    with {:ok, client_id, client_secret} <- credentials(),
         {:ok, id_token} <-
           request_token(code, attempt, redirect_uri, client_id, client_secret),
         {:ok, claims} <- decode_claims(id_token),
         :ok <- validate_claims(claims, attempt, client_id) do
      {:ok,
       %{
         sub: claims["sub"],
         email: claims["email"],
         name: claims["name"],
         picture: claims["picture"]
       }}
    end
  end

  def exchange(_params, _attempt, _redirect_uri), do: {:error, :rejected}

  @doc "The PKCE S256 challenge of `verifier`."
  def code_challenge(verifier),
    do: Base.url_encode64(:crypto.hash(:sha256, verifier), padding: false)

  @doc "Whether both Google credentials are set."
  def configured?, do: match?({:ok, _id, _secret}, credentials())

  defp credentials do
    config = Application.get_env(:guitar_ritual, __MODULE__, [])

    case {config[:client_id], config[:client_secret]} do
      {id, secret} when is_binary(id) and id != "" and is_binary(secret) and secret != "" ->
        {:ok, id, secret}

      _ ->
        {:error, :not_configured}
    end
  end

  defp request_token(code, attempt, redirect_uri, client_id, client_secret) do
    options =
      [
        url: @token_url,
        form: [
          grant_type: "authorization_code",
          code: code,
          code_verifier: attempt.verifier,
          redirect_uri: redirect_uri,
          client_id: client_id,
          client_secret: client_secret
        ],
        receive_timeout: 10_000,
        retry: false
      ] ++ Application.get_env(:guitar_ritual, :google_req_options, [])

    case Req.post(options) do
      {:ok, %Req.Response{status: status, body: %{"id_token" => id_token}}}
      when status in 200..299 and is_binary(id_token) ->
        {:ok, id_token}

      _ ->
        {:error, :provider_error}
    end
  rescue
    _ -> {:error, :provider_error}
  end

  defp decode_claims(id_token) do
    with [_header, payload, _signature] <- String.split(id_token, "."),
         {:ok, json} <- Base.url_decode64(payload, padding: false),
         {:ok, %{} = claims} <- Jason.decode(json) do
      {:ok, claims}
    else
      _ -> {:error, :rejected}
    end
  end

  defp validate_claims(claims, attempt, client_id) do
    now = DateTime.to_unix(Clock.utc_now())

    valid? =
      claims["iss"] in @issuers and
        audience?(claims["aud"], client_id) and
        is_number(claims["exp"]) and claims["exp"] > now and
        is_number(claims["iat"]) and claims["iat"] <= now + @clock_skew and
        is_binary(claims["nonce"]) and
        Plug.Crypto.secure_compare(claims["nonce"], attempt.nonce)

    if valid?, do: :ok, else: {:error, :rejected}
  end

  defp audience?(aud, client_id) when is_binary(aud), do: aud == client_id
  defp audience?(aud, client_id) when is_list(aud), do: client_id in aud
  defp audience?(_, _), do: false
end
