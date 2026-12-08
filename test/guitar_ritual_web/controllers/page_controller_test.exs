defmodule GuitarRitualWeb.PageControllerTest do
  use GuitarRitualWeb.ConnCase, async: true

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp titles do
    for path <- ["/", "/terms", "/privacy"] do
      doc = build_conn() |> get(path) |> document()
      doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.trim()
    end
  end

  describe "GET /" do
    test "shows the introduction, the statements, the sign-in button and legal links", %{
      conn: conn
    } do
      conn = get(conn, ~p"/")
      doc = document(conn)

      assert LazyHTML.query(doc, "html[lang='pt-BR']") |> Enum.count() == 1
      assert LazyHTML.query(doc, "main#main h1") |> Enum.count() == 1

      for selector <- [
            "#introduction",
            "#social-only",
            "#data-used",
            "#terms-link",
            "#privacy-link"
          ] do
        assert has_selector?(doc, selector), "missing #{selector}"
      end

      hrefs = doc |> LazyHTML.query("main li a") |> LazyHTML.attribute("href")
      assert hrefs == ["/terms", "/privacy"]

      for selector <- ["form", "input", "a[href='/plan']", "a[href^='/plan']"] do
        refute has_selector?(doc, selector), "unexpected #{selector}"
      end
    end

    test "the Google button is the only button in main", %{conn: conn} do
      doc = conn |> get(~p"/") |> document()

      assert [button] = doc |> LazyHTML.query("main button") |> Enum.to_list()
      assert LazyHTML.attribute(button, "id") == ["google-sign-in"]
      assert LazyHTML.attribute(button, "type") == ["button"]
      assert has_selector?(doc, "#google-sign-in img[src^='/images/google-g.svg'][alt='']")
      assert has_selector?(doc, "#google-sign-in #google-sign-in-label")
      assert LazyHTML.attribute(button, "data-label-initial") != [""]
      assert LazyHTML.attribute(button, "data-label-retry") != [""]
    end

    test "has an empty polite live region for notices", %{conn: conn} do
      doc = conn |> get(~p"/") |> document()

      assert has_selector?(
               doc,
               "#sign-in-notice[role='status'][aria-live='polite'][aria-atomic='true']"
             )

      # The notice templates are present but hidden: nothing is announced until one shows.
      for notice <- ~w(canceled failed blocked) do
        assert has_selector?(doc, "#sign-in-notice > #notice-#{notice}[hidden]")
      end

      refute has_selector?(doc, "#sign-in-notice > :not([hidden])")
    end

    test "shows the notice named by ?outcome= and nothing else", %{conn: conn} do
      doc = conn |> get(~p"/", %{"outcome" => "failed"}) |> document()

      refute has_selector?(doc, "#notice-failed[hidden]")
      assert has_selector?(doc, "#notice-canceled[hidden]")
      assert has_selector?(doc, "#google-sign-in[data-outcome='failed']")
    end

    test "ignores an unknown ?outcome=", %{conn: conn} do
      doc = conn |> get(~p"/", %{"outcome" => "<x>"}) |> document()
      refute has_selector?(doc, "#sign-in-notice > :not([hidden])")
    end

    test "lets the popup keep its opener", %{conn: conn} do
      conn = get(conn, ~p"/")
      assert get_resp_header(conn, "cross-origin-opener-policy") == ["same-origin-allow-popups"]
    end

    test "hands a safe return_to to the button, and drops an unsafe one", %{conn: conn} do
      doc = conn |> get(~p"/", %{"return_to" => "/practice"}) |> document()

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") == [
               "/practice"
             ]

      doc = build_conn() |> get(~p"/", %{"return_to" => "https://evil.example"}) |> document()

      assert doc |> LazyHTML.query("#google-sign-in") |> LazyHTML.attribute("data-return-to") ==
               []
    end

    test "sends a signed-in visitor to the Plan" do
      conn = build_conn() |> log_in_user(user_fixture()) |> get(~p"/")
      assert redirected_to(conn) == "/plan"
    end
  end

  for path <- ["/terms", "/privacy"] do
    describe "GET #{path}" do
      test "has title, provisional notice and back link", %{conn: conn} do
        doc = conn |> get(unquote(path)) |> document()

        assert LazyHTML.query(doc, "html[lang='pt-BR']") |> Enum.count() == 1
        assert LazyHTML.query(doc, "main h1") |> Enum.count() == 1
        assert has_selector?(doc, ".provisional-notice")
        assert has_selector?(doc, "main a[href='/']")
      end
    end
  end

  test "each public page has a distinct <title>" do
    titles = titles()
    assert Enum.all?(titles, &(&1 != ""))
    assert titles == Enum.uniq(titles)
  end

  defp has_selector?(doc, selector), do: LazyHTML.query(doc, selector) |> Enum.count() > 0
end
