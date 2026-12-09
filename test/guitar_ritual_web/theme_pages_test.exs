defmodule GuitarRitualWeb.ThemePagesTest do
  use GuitarRitualWeb.ConnCase, async: true

  import GuitarRitual.AccountsFixtures

  defp html_attrs(conn, status \\ 200) do
    [{"html", attrs, _}] =
      conn
      |> html_response(status)
      |> LazyHTML.from_document()
      |> LazyHTML.query("html")
      |> LazyHTML.to_tree()

    Map.new(attrs)
  end

  describe "signed in" do
    for path <- ["/terms", "/privacy"] do
      test "#{path} renders the stored preference", %{conn: conn} do
        user = user_fixture(%{theme: :light})
        attrs = conn |> log_in_user(user) |> get(unquote(path)) |> html_attrs()
        assert attrs["data-theme"] == "light"
        assert attrs["data-theme-preference"] == "light"
      end
    end
  end

  describe "prose pages" do
    for path <- ["/terms", "/privacy"] do
      test "#{path} is an article.prose-page with the provisional note", %{conn: conn} do
        doc = conn |> get(unquote(path)) |> html_response(200) |> LazyHTML.from_document()

        assert doc |> LazyHTML.query("main article.prose-page h1") |> Enum.count() == 1
        assert doc |> LazyHTML.query("[role=note] #provisional-notice") |> Enum.count() == 1
        assert doc |> LazyHTML.query("#back-link") |> Enum.count() == 1
      end
    end
  end

  describe "signed out" do
    for path <- ["/", "/sign-in", "/terms", "/privacy"] do
      test "#{path} renders neither theme attribute", %{conn: conn} do
        conn = get(conn, unquote(path))
        attrs = html_attrs(conn, conn.status)
        refute Map.has_key?(attrs, "data-theme")
        refute Map.has_key?(attrs, "data-theme-preference")
      end
    end

    test "the auth outcome page renders neither theme attribute", %{conn: conn} do
      conn = get(conn, ~p"/auth/google/callback", %{"error" => "access_denied"})
      attrs = html_attrs(conn)
      refute Map.has_key?(attrs, "data-theme")
      refute Map.has_key?(attrs, "data-theme-preference")
    end
  end

  @consent_params %{
    "client_id" => "c",
    "redirect_uri" => "http://localhost/auth/google/callback",
    "state" => "s",
    "nonce" => "n",
    "code_challenge" => "cc"
  }

  test "the consent page renders no theme attribute, signed out or in", %{conn: conn} do
    signed_out = get(conn, "/__simulated_google/authorize", @consent_params)

    signed_in =
      conn
      |> log_in_user(user_fixture(%{theme: :light}))
      |> get("/__simulated_google/authorize", @consent_params)

    for conn <- [signed_out, signed_in] do
      attrs = html_attrs(conn)
      refute Map.has_key?(attrs, "data-theme")
      refute Map.has_key?(attrs, "data-theme-preference")
    end
  end
end
