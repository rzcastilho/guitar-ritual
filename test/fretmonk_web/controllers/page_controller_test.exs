defmodule FretmonkWeb.PageControllerTest do
  use FretmonkWeb.ConnCase, async: true

  alias FretmonkWeb.AccountDeletion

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

  describe "privacy page feature-use paragraph" do
    @feature_names %{
      "/privacy" => [
        "speed trainer",
        "Note Reader",
        "recorder",
        "backing audio",
        "playback speed",
        "tablature variations",
        "fretboard editing",
        "more than one active plan",
        "older progress history"
      ],
      "/pt-BR/privacy" => [
        "treinador de velocidade",
        "Leitor de notas",
        "gravador",
        "áudio de acompanhamento",
        "velocidade de reprodução",
        "variações de tablatura",
        "edição do braço",
        "mais de um plano ativo",
        "histórico de progresso mais antigo"
      ]
    }
    @audio_statement %{
      "/privacy" => "never leaves your device",
      "/pt-BR/privacy" => "nunca sai do seu dispositivo"
    }

    for path <- ["/privacy", "/pt-BR/privacy"] do
      test "#{path} names the nine features and says audio stays on the device", %{conn: conn} do
        doc =
          conn
          |> put_req_header("accept-language", "en")
          |> get(unquote(path))
          |> document()

        text = doc |> LazyHTML.query("#privacy-feature-use") |> LazyHTML.text()

        assert has_selector?(doc, "article.prose-page > p#privacy-feature-use")
        assert has_selector?(doc, "article.prose-page > p#privacy-usage-measurement")

        for name <- Map.fetch!(@feature_names, unquote(path)) do
          assert text =~ name, "missing #{name}"
        end

        assert text =~ Map.fetch!(@audio_statement, unquote(path))
      end
    end
  end

  describe "privacy page public-plans paragraph" do
    @public_plans_statement %{
      "/privacy" => ["anyone on the internet", "display name", "Withdrawing"],
      "/pt-BR/privacy" => ["qualquer pessoa na internet", "nome de exibição", "retirá-lo"]
    }

    for path <- ["/privacy", "/pt-BR/privacy"] do
      test "#{path} says a public plan is readable by anyone without signing in", %{conn: conn} do
        doc =
          conn
          |> put_req_header("accept-language", "en")
          |> get(unquote(path))
          |> document()

        assert has_selector?(doc, "article.prose-page > p#privacy-public-plans")
        text = doc |> LazyHTML.query("#privacy-public-plans") |> LazyHTML.text()

        for fragment <- Map.fetch!(@public_plans_statement, unquote(path)) do
          assert text =~ fragment, "missing #{fragment}"
        end
      end
    end
  end

  describe "GET /" do
    test "shows the landing page to a signed-out visitor", %{conn: conn} do
      doc = conn |> get(~p"/") |> document()
      assert has_selector?(doc, "#landing-hero")
      refute has_selector?(doc, "#google-sign-in")
    end

    test "with sales closed the landing page is the 056 page: no tiers, prices or trial" do
      doc = build_conn() |> get(~p"/") |> document()

      refute has_selector?(doc, "#landing-tiers")
      refute has_selector?(doc, "#landing-trial-line")
      refute has_selector?(doc, "#landing-price-usd-monthly")
      refute has_selector?(doc, "#landing-faq-price")
      assert has_selector?(doc, "#landing-q-free")

      text = doc |> LazyHTML.text()
      refute text =~ ~r/US\$|R\$ ?\d|14 days|trial/i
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
    test "link=expired shows the notice inside the live region and focuses the email field", %{
      conn: conn
    } do
      doc = conn |> get(~p"/sign-in?link=expired") |> document()

      assert LazyHTML.query(doc, "#sign-in-notice #notice-link-expired") |> Enum.count() == 1
      assert LazyHTML.query(doc, "#email-sign-in-address[autofocus]") |> Enum.count() == 1
    end

    test "without link=expired there is no such notice and no autofocus", %{conn: conn} do
      doc = conn |> get(~p"/sign-in") |> document()

      assert LazyHTML.query(doc, "#notice-link-expired") |> Enum.count() == 0
      assert LazyHTML.query(doc, "#email-sign-in-address[autofocus]") |> Enum.count() == 0
    end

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
                       google-sign-in sign-in-data-use email-sign-in-divider email-sign-in-form
                       sign-in-divider sign-in-agreement)

      assert doc |> LazyHTML.query("#terms-link") |> LazyHTML.attribute("href") == ["/terms"]
      assert doc |> LazyHTML.query("#privacy-link") |> LazyHTML.attribute("href") == ["/privacy"]
      refute has_selector?(doc, "#sign-in-header, #introduction, .legal-links")

      # The only form is the email option (spec 066); it has one visible field besides `return_to`.
      assert LazyHTML.query(doc, "form") |> Enum.count() == 1
      assert has_selector?(doc, "form#email-sign-in-form[action='/sign-in/email'][method='post']")
      assert LazyHTML.query(doc, "input:not([type='hidden'])") |> Enum.count() == 1

      for selector <- ["a[href='/plan']", "a[href^='/plan']"] do
        refute has_selector?(doc, selector), "unexpected #{selector}"
      end
    end

    test "shows no visible notice on a plain visit", %{conn: conn} do
      doc = conn |> get(~p"/sign-in") |> document()
      refute has_selector?(doc, ".notice:not([hidden])")
    end

    test "the Google button is the only button in main besides the email submit", %{conn: conn} do
      doc = conn |> get(~p"/sign-in") |> document()

      assert [button] =
               doc |> LazyHTML.query("main button:not(#email-sign-in-submit)") |> Enum.to_list()

      assert has_selector?(doc, "main #email-sign-in-submit[type='submit']")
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

    test "shows the account-deleted notice in the deletion language", %{conn: conn} do
      for {code, title} <- [
            {"en-US", "Your account was deleted."},
            {"pt-BR", "Sua conta foi excluída."}
          ] do
        marker = AccountDeletion.sign_notice(code)
        doc = conn |> get(~p"/sign-in", %{"deleted" => marker}) |> document()

        assert has_selector?(
                 doc,
                 "#sign-in-notice #notice-account-deleted.notice-info[lang='#{code}']"
               )

        assert doc |> LazyHTML.query("#notice-account-deleted") |> LazyHTML.text() =~ title
      end
    end

    test "the account-deleted notice replaces the restricted one", %{conn: conn} do
      doc =
        conn
        |> with_restricted_flash()
        |> get(~p"/sign-in", %{"deleted" => AccountDeletion.sign_notice("en-US")})
        |> document()

      assert has_selector?(doc, "#notice-account-deleted")
      refute has_selector?(doc, "#notice-restricted")
    end

    test "an unsupported, unsigned or expired marker shows no account-deleted notice", %{
      conn: conn
    } do
      expired =
        Phoenix.Token.sign(FretmonkWeb.Endpoint, "account deleted notice", "en-US",
          signed_at: System.system_time(:second) - 301
        )

      for value <- [AccountDeletion.sign_notice("xx"), expired, "en-US", "", ["en-US"]] do
        doc = conn |> get(~p"/sign-in", %{"deleted" => value}) |> document()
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

  describe "search-engine directives" do
    test "/sign-in answers X-Robots-Tag noindex with and without a query", %{conn: conn} do
      for params <- [
            %{},
            %{"return_to" => "/plan"},
            %{"outcome" => "canceled"},
            %{"outcome" => "failed"},
            %{"deleted" => "en-US"}
          ] do
        conn = get(conn, ~p"/sign-in", params)

        assert html_response(conn, 200)
        assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
      end
    end

    test "the six public pages carry no robots header and no robots meta", %{conn: conn} do
      for path <- ["/", "/terms", "/privacy", "/pt-BR", "/pt-BR/terms", "/pt-BR/privacy"] do
        conn = get(conn, path)
        doc = document(conn)

        assert get_resp_header(conn, "x-robots-tag") == [], path
        refute has_selector?(doc, "meta[name='robots']"), path
      end
    end
  end

  test "each public page has a distinct <title>" do
    titles = titles()
    assert Enum.all?(titles, &(&1 != ""))
    assert titles == Enum.uniq(titles)
  end

  defp with_restricted_flash(conn) do
    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session("phoenix_flash", %{"restricted" => "restricted"})
  end

  describe "the Portuguese addresses" do
    @pt_titles %{
      "/pt-BR" => "Fretmonk — seu estudo de guitarra, um bloco por vez",
      "/pt-BR/terms" => "Termos de uso",
      "/pt-BR/privacy" => "Política de privacidade"
    }

    defp title(doc) do
      doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.split() |> Enum.join(" ")
    end

    defp html_lang(doc),
      do: doc |> LazyHTML.query("html") |> LazyHTML.attribute("lang") |> List.first()

    for path <- ["/pt-BR", "/pt-BR/terms", "/pt-BR/privacy"] do
      test "#{path} answers in Portuguese with no language preference", %{conn: conn} do
        doc = conn |> get(unquote(path)) |> document()

        assert html_lang(doc) == "pt-BR"
        assert title(doc) =~ @pt_titles[unquote(path)]
      end

      test "#{path} answers in Portuguese for an English browser", %{conn: conn} do
        doc =
          conn
          |> put_req_header("accept-language", "en")
          |> get(unquote(path))
          |> document()

        assert html_lang(doc) == "pt-BR"
        assert title(doc) =~ @pt_titles[unquote(path)]
      end
    end

    test "/ with no preference stays English", %{conn: conn} do
      doc = conn |> put_req_header("accept-language", "en") |> get(~p"/") |> document()

      assert html_lang(doc) == "en-US"
      assert title(doc) =~ "your guitar practice"
    end

    test "a signed-in visitor on /pt-BR goes to the Plan" do
      conn = build_conn() |> log_in_user(user_fixture()) |> get("/pt-BR")
      assert redirected_to(conn) == "/plan"
    end

    test "signed-in /pt-BR/terms renders Portuguese and leaves the account language alone" do
      user = user_fixture(%{locale: "en-US"})
      conn = build_conn() |> log_in_user(user) |> get("/pt-BR/terms")
      doc = document(conn)

      assert html_lang(doc) == "pt-BR"
      assert title(doc) =~ @pt_titles["/pt-BR/terms"]
      assert Plug.Conn.get_session(conn, "locale") == "en-US"
      assert Fretmonk.Repo.reload!(user).locale == "en-US"

      # the English page of the same visitor is still English
      assert html_lang(build_conn() |> log_in_user(user) |> get("/terms") |> document()) ==
               "en-US"
    end

    test "/pt-BR forwards return_to like /", %{conn: conn} do
      assert conn |> get("/pt-BR", %{"return_to" => "/plan"}) |> redirected_to() ==
               "/sign-in?return_to=%2Fplan"

      assert conn |> get("/pt-BR", %{"return_to" => "https://evil.example"}) |> redirected_to() ==
               "/sign-in"
    end

    test "other spellings have no route", %{conn: conn} do
      for path <- ["/pt-br", "/pt", "/en", "/pt-br/terms"] do
        assert conn |> get(path) |> response(404)
      end
    end
  end

  describe "landing footer language links and Portuguese-preserving links" do
    defp attr_of(doc, selector, name),
      do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

    test "the English landing offers both versions with English current", %{conn: conn} do
      doc = conn |> put_req_header("accept-language", "en") |> get("/") |> document()

      assert attr_of(doc, ".landing-footer-links a#landing-language-en", "href") == ["/"]
      assert attr_of(doc, "a#landing-language-en", "lang") == ["en-US"]
      assert attr_of(doc, "a#landing-language-en", "hreflang") == ["en"]
      assert attr_of(doc, "a#landing-language-en", "aria-current") == ["page"]
      assert doc |> LazyHTML.query("a#landing-language-en") |> LazyHTML.text() =~ "English"

      assert attr_of(doc, "a#landing-language-pt-br", "href") == ["/pt-BR"]
      assert attr_of(doc, "a#landing-language-pt-br", "lang") == ["pt-BR"]
      assert attr_of(doc, "a#landing-language-pt-br", "hreflang") == ["pt-BR"]
      assert attr_of(doc, "a#landing-language-pt-br", "aria-current") == []

      assert doc |> LazyHTML.query("a#landing-language-pt-br") |> LazyHTML.text() =~
               "Português (Brasil)"
    end

    test "the Portuguese landing marks Portuguese current and keeps links Portuguese", %{
      conn: conn
    } do
      doc = conn |> put_req_header("accept-language", "en") |> get("/pt-BR") |> document()

      assert attr_of(doc, "a#landing-language-pt-br", "aria-current") == ["page"]
      assert attr_of(doc, "a#landing-language-en", "aria-current") == []
      assert attr_of(doc, "a#landing-language-en", "href") == ["/"]
      assert attr_of(doc, "a#landing-language-pt-br", "href") == ["/pt-BR"]

      assert attr_of(doc, "#landing-top-bar a.brand-lockup", "href") == ["/pt-BR"]
      assert attr_of(doc, "a#landing-footer-lockup", "href") == ["/pt-BR"]

      footer_hrefs = attr_of(doc, ".landing-footer-links a", "href")
      assert "/pt-BR/terms" in footer_hrefs
      assert "/pt-BR/privacy" in footer_hrefs
      refute "/terms" in footer_hrefs
      refute "/privacy" in footer_hrefs

      assert attr_of(doc, "a#landing-sign-in", "href") == ["/sign-in"]
      assert attr_of(doc, "a#landing-hero-cta", "href") == ["/sign-in"]
    end

    test "the English landing keeps its English links", %{conn: conn} do
      doc = conn |> put_req_header("accept-language", "en") |> get("/") |> document()

      assert attr_of(doc, "#landing-top-bar a.brand-lockup", "href") == ["/"]
      assert attr_of(doc, "a#landing-footer-lockup", "href") == ["/"]
      footer_hrefs = attr_of(doc, ".landing-footer-links a", "href")
      assert "/terms" in footer_hrefs
      assert "/privacy" in footer_hrefs
    end

    test "the English landing read in Portuguese marks Portuguese current", %{conn: conn} do
      doc = conn |> put_req_header("accept-language", "pt-BR") |> get("/") |> document()

      assert attr_of(doc, "a#landing-language-pt-br", "aria-current") == ["page"]
      assert attr_of(doc, "a#landing-language-en", "aria-current") == []
    end

    test "terms and privacy back links follow the address language", %{conn: conn} do
      for {path, back} <- [
            {"/terms", "/"},
            {"/privacy", "/"},
            {"/pt-BR/terms", "/pt-BR"},
            {"/pt-BR/privacy", "/pt-BR"}
          ] do
        doc = conn |> get(path) |> document()
        assert attr_of(doc, "a#back-link", "href") == [back], path
      end
    end
  end

  defp has_selector?(doc, selector), do: LazyHTML.query(doc, selector) |> Enum.count() > 0
end
