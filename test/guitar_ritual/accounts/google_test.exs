defmodule GuitarRitual.Accounts.GoogleTest do
  # Changes application env (credentials), so it cannot run concurrently.
  use ExUnit.Case, async: false

  alias GuitarRitual.Accounts.Google

  @client_id "client-123"
  @redirect_uri "https://guitar.example/auth/google/callback"

  setup do
    previous = Application.get_env(:guitar_ritual, Google)

    Application.put_env(:guitar_ritual, Google,
      client_id: @client_id,
      client_secret: "secret-456"
    )

    on_exit(fn ->
      if previous,
        do: Application.put_env(:guitar_ritual, Google, previous),
        else: Application.delete_env(:guitar_ritual, Google)
    end)

    attempt = %{
      state: "state-1",
      verifier: String.duplicate("v", 86),
      nonce: "nonce-1",
      return_to: nil,
      started_at: System.os_time(:second)
    }

    %{attempt: attempt}
  end

  defp id_token(claims) do
    now = System.os_time(:second)

    claims =
      Map.merge(
        %{
          "iss" => "https://accounts.google.com",
          "aud" => @client_id,
          "exp" => now + 3600,
          "iat" => now,
          "nonce" => "nonce-1",
          "sub" => "google-sub-1",
          "email" => "ana@example.com",
          "name" => "Ana",
          "picture" => "https://example.com/ana.png"
        },
        claims
      )

    encode = &Base.url_encode64(Jason.encode!(&1), padding: false)
    Enum.join([encode.(%{"alg" => "RS256"}), encode.(claims), "signature"], ".")
  end

  defp stub_token(claims) do
    Req.Test.stub(Google, fn conn ->
      Req.Test.json(conn, %{
        "access_token" => "access-token",
        "id_token" => id_token(claims),
        "token_type" => "Bearer"
      })
    end)
  end

  describe "authorize_url/2" do
    test "builds the PKCE authorization request", %{attempt: attempt} do
      assert {:ok, url} = Google.authorize_url(attempt, @redirect_uri)
      assert %URI{host: "accounts.google.com", path: "/o/oauth2/v2/auth"} = URI.parse(url)

      query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
      assert query["response_type"] == "code"
      assert query["client_id"] == @client_id
      assert query["redirect_uri"] == @redirect_uri
      assert query["scope"] == "openid email profile"
      assert query["state"] == attempt.state
      assert query["nonce"] == attempt.nonce
      assert query["code_challenge_method"] == "S256"
      assert query["code_challenge"] == Google.code_challenge(attempt.verifier)
      assert query["prompt"] == "select_account"
    end

    test "is not configured without credentials", %{attempt: attempt} do
      Application.put_env(:guitar_ritual, Google, client_id: nil, client_secret: nil)
      assert {:error, :not_configured} = Google.authorize_url(attempt, @redirect_uri)
    end
  end

  describe "exchange/3" do
    test "returns the raw claims of a valid ID token", %{attempt: attempt} do
      stub_token(%{})

      assert {:ok, identity} = Google.exchange(%{"code" => "the-code"}, attempt, @redirect_uri)

      assert identity == %{
               sub: "google-sub-1",
               email: "ana@example.com",
               name: "Ana",
               picture: "https://example.com/ana.png"
             }
    end

    test "sends the PKCE verifier and the credentials, and keeps no token", %{attempt: attempt} do
      test_pid = self()

      Req.Test.stub(Google, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(test_pid, {:request, conn.method, conn.request_path, URI.decode_query(body)})
        Req.Test.json(conn, %{"id_token" => id_token(%{})})
      end)

      assert {:ok, identity} = Google.exchange(%{"code" => "the-code"}, attempt, @redirect_uri)

      assert_received {:request, "POST", "/token", body}
      assert body["code_verifier"] == attempt.verifier
      assert body["code"] == "the-code"
      assert body["grant_type"] == "authorization_code"
      assert body["redirect_uri"] == @redirect_uri
      assert body["client_id"] == @client_id
      assert body["client_secret"] == "secret-456"

      refute inspect(identity) =~ "access-token"
      assert Map.keys(identity) |> Enum.sort() == [:email, :name, :picture, :sub]
    end

    test "accepts the issuer without a scheme and an audience list", %{attempt: attempt} do
      stub_token(%{"iss" => "accounts.google.com", "aud" => ["other", @client_id]})
      assert {:ok, _} = Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
    end

    for status <- [400, 401, 500, 503] do
      test "a #{status} from the token endpoint is a provider error", %{attempt: attempt} do
        Req.Test.stub(Google, fn conn ->
          conn |> Plug.Conn.put_status(unquote(status)) |> Req.Test.json(%{"error" => "nope"})
        end)

        assert {:error, :provider_error} =
                 Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
      end
    end

    test "a timeout is a provider error", %{attempt: attempt} do
      Req.Test.stub(Google, &Req.Test.transport_error(&1, :timeout))
      assert {:error, :provider_error} = Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
    end

    test "a response without an ID token is a provider error", %{attempt: attempt} do
      Req.Test.stub(Google, &Req.Test.json(&1, %{"access_token" => "x"}))
      assert {:error, :provider_error} = Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
    end

    test "an ID token that is not a JWT is rejected", %{attempt: attempt} do
      Req.Test.stub(Google, &Req.Test.json(&1, %{"id_token" => "garbage"}))
      assert {:error, :rejected} = Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
    end

    @now System.os_time(:second)

    for {name, claims} <- [
          issuer: %{"iss" => "https://evil.example"},
          audience: %{"aud" => "someone-else"},
          expired: %{"exp" => @now - 10},
          issued_in_the_future: %{"iat" => @now + 3600},
          nonce: %{"nonce" => "other-nonce"},
          missing_nonce: %{"nonce" => nil}
        ] do
      test "a bad #{name} claim is rejected", %{attempt: attempt} do
        stub_token(unquote(Macro.escape(claims)))
        assert {:error, :rejected} = Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
      end
    end

    test "is not configured without credentials", %{attempt: attempt} do
      Application.put_env(:guitar_ritual, Google, client_id: "", client_secret: "")

      assert {:error, :not_configured} =
               Google.exchange(%{"code" => "c"}, attempt, @redirect_uri)
    end
  end
end
