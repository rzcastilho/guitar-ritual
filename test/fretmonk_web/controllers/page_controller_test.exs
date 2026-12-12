defmodule FretmonkWeb.PageControllerTest do
  use FretmonkWeb.ConnCase, async: true

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp titles do
    for path <- ["/", "/terms", "/privacy"] do
      doc = build_conn() |> get(path) |> document()
      doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.trim()
    end
  end

  describe "static pages" do
    for path <- ["/terms", "/privacy"] do
      test "#{path} is one article.prose-page of heading, note, paragraph and back link", %{
        conn: conn
      } do
        doc = conn |> get(unquote(path)) |> document()

        assert has_selector?(doc, "main article.prose-page > h1")
        assert has_selector?(doc, "article.prose-page > div[role='note']")
        assert has_selector?(doc, "article.prose-page > p")
        assert has_selector?(doc, "article.prose-page > a#back-link")
      end
    end
  end

  describe "GET /" do
    test "shows the landing page to a signed-out visitor", %{conn: conn} do
      doc = conn |> get(~p"/") |> document()
      assert has_selector?(doc, "#landing-hero")
      refute has_selector?(doc, "#google-sign-in")
    end

    test "sends a signed-in visitor to the Plan" do
      conn = build_conn() |> log_in_user(user_fixture()) |> get(~p"/")
      assert redirected_to(conn) == "/plan"
    end

    test "a revoked token shows the landing page without a notice and drops the token", %{
      conn: conn
    } do
      user = user_fixture()
      conn = log_in_user(conn, user)
      token = Plug.Conn.get_session(conn, :user_token)
      Fretmonk.Accounts.delete_session(token)

      conn = get(conn, ~p"/")
      doc = document(conn)

      assert has_selector?(doc, "#landing-hero")
      refute has_selector?(doc, "#notice-restricted")
      assert Plug.Conn.get_session(conn, :user_token) == nil
    end

    test "forwards a safe return_to to the sign-in screen", %{conn: conn} do
      conn = get(conn, ~p"/", %{"return_to" => "/practice"})
      assert redirected_to(conn) == "/sign-in?return_to=%2Fpractice"
    end

    test "drops an unsafe, excluded or self-referencing return_to", %{conn: conn} do
      for value <- ["https://evil.example", "/sign-in", "/"] do
        conn = get(conn, ~p"/", %{"return_to" => value})
        assert redirected_to(conn) == "/sign-in", "return_to #{value}"
      end
    end

    test "ignores an outcome", %{conn: conn} do
      doc = conn |> get(~p"/", %{"outcome" => "failed"}) |> document()
      assert has_selector?(doc, "#landing-hero")
      refute has_selector?(doc, "#notice-failed")
    end
  end

  describe "the sign-in screen at /sign-in" do
    test "shows the brand-only bar, the introduction and the card in contract order", %{
      conn: conn
    } do
      doc = conn |> get(~p"/sign-in") |> document()

      assert LazyHTML.query(doc, "html[lang='pt-BR']") |> Enum.count() == 1
      assert LazyHTML.query(doc, "main#main h1#sign-in-headline") |> Enum.count() == 1

      assert [bar_child] = doc |> LazyHTML.query("#top-bar .top-bar-inner > *") |> Enum.to_list()
      assert LazyHTML.attribute(bar_child, "id") == ["brand-lockup"]
      # The sign-in lockup is the one public lockup that links home (018 R-17).
      assert LazyHTML.attribute(bar_child, "href") == ["/"]
      assert [label] = LazyHTML.attribute(bar_child, "aria-label")
      assert label != ""
      refute has_selector?(doc, "#top-bar button")

      agreement = doc |> LazyHTML.query("#sign-in-agreement") |> LazyHTML.text()
      refute agreement =~ ~r/\s\.\s*$/

      assert LazyHTML.query(doc, "#sign-in-features li") |> Enum.count() == 3
      refute has_selector?(doc, "main#main.page-main-centered")
      refute has_selector?(doc, ".public-page")
      assert has_selector?(doc, "#sign-in-features li#feature-practice .hero-clock")
      refute has_selector?(doc, "#sign-in-features .hero-musical-note")

      for id <- ~w(feature-plan feature-practice feature-progress) do
        assert has_selector?(doc, "#sign-in-features li##{id} strong")
      end

      ids =
        doc
        |> LazyHTML.query("#sign-in-card > *")
        |> Enum.map(&(&1 |> LazyHTML.attribute("id") |> List.first()))

      assert ids == ~w(sign-in-notice sign-in-alert sign-in-title sign-in-explain
                       google-sign-in sign-in-data-use sign-in-divider sign-in-agreement)

      assert doc |> LazyHTML.query("#terms-link") |> LazyHTML.attribute("href") == ["/terms"]
      assert doc |> LazyHTML.query("#privacy-link") |> LazyHTML.attribute("href") == ["/privacy"]
      refute has_selector?(doc, "#sign-in-header, #introduction, .legal-links")

      for selector <- ["form", "input", "a[href='/plan']", "a[href^='/plan']"] do
        refute has_selector?(doc, selector), "unexpected #{selector}"
      end
    end

    test "shows no visible notice on a plain visit", %{conn: conn} do
      doc = conn |> get(~p"/sign-in") |> document()
      refute has_selector?(doc, ".notice:not([hidden])")
    end

    test "the Google button is the only button in main", %{conn: conn} do
      doc = conn |> get(~p"/sign-in") |> document()

      assert [button] = doc |> LazyHTML.query("main button") |> Enum.to_list()
      assert LazyHTML.attribute(button, "id") == ["google-sign-in"]
      assert LazyHTML.attribute(button, "type") == ["button"]
      assert has_selector?(doc, "#google-sign-in img[src^='/images/google-g.svg'][alt='']")
      assert has_selector?(doc, "#google-sign-in #google-sign-in-label")
      assert LazyHTML.attribute(button, "data-label-initial") != [""]
      assert LazyHTML.attribute(button, "data-label-retry") != [""]
    end

    test "lets the popup keep its opener", %{conn: conn} do
      conn = get(conn, ~p"/sign-in")
      assert get_resp_header(conn, "cross-origin-opener-policy") == ["same-origin-allow-popups"]
    end

    test "hands a safe return_to to the button, and drops an unsafe one", %{conn: conn} do
      doc = conn |> get(~p"/sign-in", %{"return_to" => "/practice"}) |> document()

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") == [
               "/practice"
             ]

      doc =
        build_conn() |> get(~p"/sign-in", %{"return_to" => "https://evil.example"}) |> document()

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") ==
               []
    end

    test "shows the restricted notice in the status region after a redirect", %{conn: conn} do
      doc =
        conn
        |> with_restricted_flash()
        |> get(~p"/sign-in", %{"return_to" => "/plan"})
        |> document()

      assert has_selector?(doc, "#sign-in-notice[role='status'] #notice-restricted.notice-info")
      refute has_selector?(doc, "#notice-restricted[hidden]")
      assert has_selector?(doc, "#notice-restricted strong.notice-title")

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") ==
               ["/plan"]

      refute doc |> LazyHTML.text() |> String.contains?("/plan")
    end

    test "shows the account-deleted notice in the deletion language, once", %{conn: conn} do
      for {code, title} <- [
            {"en-US", "Your account was deleted."},
            {"pt-BR", "Sua conta foi excluída."}
          ] do
        conn = with_flash(conn, %{"account_deleted" => code})
        doc = conn |> get(~p"/sign-in") |> document()

        assert has_selector?(
                 doc,
                 "#sign-in-notice #notice-account-deleted.notice-info[lang='#{code}']"
               )

        assert doc |> LazyHTML.query("#notice-account-deleted") |> LazyHTML.text() =~ title

        again = conn |> recycle() |> get(~p"/sign-in") |> document()
        refute has_selector?(again, "#notice-account-deleted")
      end
    end

    test "the account-deleted notice replaces the restricted one", %{conn: conn} do
      doc =
        conn
        |> with_flash(%{"account_deleted" => "en-US", "restricted" => "restricted"})
        |> get(~p"/sign-in")
        |> document()

      assert has_selector?(doc, "#notice-account-deleted")
      refute has_selector?(doc, "#notice-restricted")
    end

    test "an unsupported or tampered language shows no account-deleted notice", %{conn: conn} do
      for value <- ["xx", "<b>", "", 1] do
        doc = conn |> with_flash(%{"account_deleted" => value}) |> get(~p"/sign-in") |> document()
        refute has_selector?(doc, "#notice-account-deleted")
      end
    end

    test "shows no restricted notice on a direct visit", %{conn: conn} do
      doc = conn |> get(~p"/sign-in") |> document()
      refute has_selector?(doc, "#notice-restricted")

      doc = build_conn() |> get(~p"/sign-in", %{"return_to" => "/plan"}) |> document()
      refute has_selector?(doc, "#notice-restricted")
    end

    test "an outcome replaces the restricted notice", %{conn: conn} do
      doc =
        conn
        |> with_restricted_flash()
        |> get(~p"/sign-in", %{"return_to" => "/plan", "outcome" => "canceled"})
        |> document()

      refute has_selector?(doc, "#notice-restricted")
    end

    test "a failed outcome shows the failed notice in the alert region with the retry label", %{
      conn: conn
    } do
      doc = conn |> get(~p"/sign-in", %{"outcome" => "failed"}) |> document()

      assert has_selector?(doc, "#sign-in-alert[role='alert'] #notice-failed.notice-error")
      refute has_selector?(doc, "#notice-failed[hidden]")
      refute has_selector?(doc, ".notice:not([hidden]):not(#notice-failed)")
      assert has_selector?(doc, "#notice-canceled[hidden]")

      assert doc |> LazyHTML.query("#google-sign-in-label") |> LazyHTML.text() |> String.trim() ==
               Gettext.with_locale(FretmonkWeb.Gettext, "pt_BR", fn ->
                 Gettext.gettext(FretmonkWeb.Gettext, "login.retry_with_google")
               end)
    end

    test "a canceled outcome shows the neutral notice in the status region", %{conn: conn} do
      doc = conn |> get(~p"/sign-in", %{"outcome" => "canceled"}) |> document()

      assert has_selector?(doc, "#sign-in-notice[role='status'] #notice-canceled.notice-neutral")
      refute has_selector?(doc, "#notice-canceled[hidden]")
      refute has_selector?(doc, ".notice:not([hidden]):not(#notice-canceled)")
    end

    test "the alert region holds no visible notice in other states", %{conn: conn} do
      for params <- [%{}, %{"outcome" => "canceled"}, %{"outcome" => "bogus"}] do
        doc = build_conn() |> get(~p"/sign-in", params) |> document()
        assert has_selector?(doc, "#sign-in-alert[role='alert']")
        refute has_selector?(doc, "#sign-in-alert .notice:not([hidden])")
      end

      doc = conn |> with_restricted_flash() |> get(~p"/sign-in") |> document()
      refute has_selector?(doc, "#sign-in-alert .notice:not([hidden])")
      assert has_selector?(doc, "#notice-blocked[hidden]")
    end
  end

  for path <- ["/terms", "/privacy"] do
    describe "GET #{path}" do
      test "has title, provisional notice and back link", %{conn: conn} do
        doc = conn |> get(unquote(path)) |> document()

        assert LazyHTML.query(doc, "html[lang='pt-BR']") |> Enum.count() == 1
        assert LazyHTML.query(doc, "main h1") |> Enum.count() == 1
        assert has_selector?(doc, "#provisional-notice")
        assert has_selector?(doc, "main a[href='/']")
      end
    end
  end

  describe "GET /sign-in" do
    test "shows the sign-in screen with the popup-friendly opener policy", %{conn: conn} do
      conn = get(conn, ~p"/sign-in")
      doc = document(conn)

      assert has_selector?(doc, "main#main h1#sign-in-headline")
      assert has_selector?(doc, "#google-sign-in")
      assert get_resp_header(conn, "cross-origin-opener-policy") == ["same-origin-allow-popups"]
    end

    test "hands a safe return_to to the button", %{conn: conn} do
      doc = conn |> get(~p"/sign-in", %{"return_to" => "/practice"}) |> document()

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") ==
               ["/practice"]
    end

    test "redirects a signed-in user to /plan", %{conn: conn} do
      user = Fretmonk.AccountsFixtures.user_fixture()
      conn = conn |> log_in_user(user) |> get(~p"/sign-in")
      assert redirected_to(conn) == "/plan"
    end
  end

  test "each public page has a distinct <title>" do
    titles = titles()
    assert Enum.all?(titles, &(&1 != ""))
    assert titles == Enum.uniq(titles)
  end

  defp with_flash(conn, flash) do
    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session("phoenix_flash", flash)
  end

  defp with_restricted_flash(conn) do
    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session("phoenix_flash", %{"restricted" => "restricted"})
  end

  defp has_selector?(doc, selector), do: LazyHTML.query(doc, selector) |> Enum.count() > 0
end
