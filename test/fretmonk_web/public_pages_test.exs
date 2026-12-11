defmodule FretmonkWeb.PublicPagesTest do
  use FretmonkWeb.ConnCase, async: true

  # R-10: no public page keeps a class of the old stylesheet.
  @legacy_classes ~w(container provisional-notice legal-links sign-in-notice sign-in-notice-title)

  defp pages(conn) do
    outcome = get(conn, ~p"/auth/google/callback", %{"error" => "access_denied"})

    boom =
      ExUnit.CaptureLog.with_log(fn ->
        {500, _headers, body} = assert_error_sent(500, fn -> get(conn, "/__test__/boom") end)
        body
      end)
      |> elem(0)

    [
      {"/sign-in", html_response(get(conn, ~p"/sign-in"), 200)},
      {"/terms", html_response(get(conn, ~p"/terms"), 200)},
      {"/privacy", html_response(get(conn, ~p"/privacy"), 200)},
      {"/offline", html_response(get(conn, ~p"/offline"), 200)},
      {"404", html_response(get(conn, "/no-such-page"), 404)},
      {"500", boom},
      {"outcome", html_response(outcome, 200)}
    ]
  end

  # R-18: the legal pages share the .prose-page column, with no page-specific wrapper.
  test "the terms and privacy pages are a single article.prose-page", %{conn: conn} do
    for {name, html} <- pages(conn), name in ["/terms", "/privacy"] do
      document = LazyHTML.from_document(html)

      assert document |> LazyHTML.query("main article.prose-page") |> Enum.count() == 1,
             "#{name} is not one .prose-page"

      assert document |> LazyHTML.query("article.prose-page > p") |> Enum.count() >= 2,
             "#{name} has paragraphs outside the .prose-page column"
    end
  end

  # FR-024: the legal copy names what is stored; the lockup stays plain text outside sign-in.
  test "the legal pages name what is stored and keep the text lockup", %{conn: conn} do
    for {name, html} <- pages(conn), name in ["/terms", "/privacy", "/offline"] do
      document = LazyHTML.from_document(html)
      assert document |> LazyHTML.query("span#brand-lockup") |> Enum.count() == 1
      refute document |> LazyHTML.query("#top-bar a") |> Enum.any?()

      if name != "/offline" do
        text = document |> LazyHTML.query("article.prose-page") |> LazyHTML.text()
        refute text =~ "nenhum dado pessoal"
        assert text =~ "nome"
        assert text =~ "e-mail"
        assert text =~ "foto"
      end
    end
  end

  test "no legacy class remains on any public page", %{conn: conn} do
    for {name, html} <- pages(conn), class <- @legacy_classes do
      document = LazyHTML.from_document(html)

      assert document |> LazyHTML.query(".#{class}") |> Enum.count() == 0,
             "#{name} still uses .#{class}"
    end
  end

  # FR-013: the landing look is confined to the landing page.
  test "no landing class appears outside the landing page", %{conn: conn} do
    for {name, html} <- pages(conn) do
      document = LazyHTML.from_document(html)

      assert document |> LazyHTML.query("body.landing, [class*='landing']") |> Enum.count() == 0,
             "#{name} carries a landing class"
    end
  end

  test "the popup outcome page has a brand-only top bar and no user data", %{conn: conn} do
    document =
      conn
      |> get(~p"/auth/google/callback", %{"error" => "access_denied"})
      |> html_response(200)
      |> LazyHTML.from_document()

    assert document |> LazyHTML.query("#top-bar") |> Enum.count() == 1
    assert document |> LazyHTML.query("#top-bar #brand-lockup") |> Enum.count() == 1

    assert document |> LazyHTML.query("#top-bar a, #top-bar button, #main-nav") |> Enum.count() ==
             0

    assert document |> LazyHTML.query("#account-menu") |> Enum.count() == 0
  end

  # FR-011: the privacy page states what usage measurement records, in both languages.
  test "the privacy page renders the usage-measurement paragraph", %{conn: conn} do
    document = conn |> get(~p"/privacy") |> html_response(200) |> LazyHTML.from_document()

    assert document
           |> LazyHTML.query("article.prose-page p#privacy-usage-measurement")
           |> Enum.count() == 1

    for locale <- ~w(en pt_BR) do
      text =
        Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
          Gettext.gettext(FretmonkWeb.Gettext, "privacy.usage_measurement")
        end)

      assert text != "" and text != "privacy.usage_measurement"
    end
  end
end
