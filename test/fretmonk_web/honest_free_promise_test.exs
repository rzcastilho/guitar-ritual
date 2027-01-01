defmodule FretmonkWeb.HonestFreePromiseTest do
  use FretmonkWeb.ConnCase, async: false

  # specs/056-honest-free-promise/contracts/public-copy.md §§ 1-2

  @pages [
    {"/", "en", "en-US,en;q=0.9"},
    {"/pt-BR", "pt_BR", nil}
  ]

  defp page(conn, path, accept_language) do
    conn =
      if accept_language,
        do: Plug.Conn.put_req_header(conn, "accept-language", accept_language),
        else: conn

    conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
  end

  defp text(doc, selector),
    do: doc |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim()

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  describe "the free fact on the landing page" do
    @facts %{
      "en" =>
        {"$0", "Free to start", "Free · in the browser · in Portuguese and English", "Start free"},
      "pt_BR" =>
        {"R$ 0", "Gratuito para começar", "Gratuito · no navegador · em português e inglês",
         "Começar grátis"}
    }

    for {path, locale, accept_language} <- @pages do
      test "#{path} shows the value and the new label, with badge and Start free unchanged", %{
        conn: conn
      } do
        {value, label, badge, start_free} = Map.fetch!(@facts, unquote(locale))
        doc = page(conn, unquote(path), unquote(accept_language))

        assert [fact | _] =
                 doc |> LazyHTML.query("#landing-facts .landing-fact") |> Enum.to_list()

        assert text(fact, ".landing-fact-value") == value
        assert text(fact, ".landing-fact-label") == label

        assert text(doc, "#landing-status-tag") == badge
        assert text(doc, "#landing-start-free") == start_free

        refute text(doc, "#landing-facts") =~ ~r/no paid tier|sem plano pago/i
        assert count(doc, "#landing-facts .landing-fact") == 4
      end
    end
  end

  describe "the price question on the landing page" do
    @faq %{
      "en" =>
        {"Is it really free?",
         "Yes. Planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free. Optional paid features may come later."},
      "pt_BR" =>
        {"É gratuito mesmo?",
         "Sim. Planejar, praticar com cronômetro, metrônomo e afinador, registrar andamentos e copiar planos é gratuito. Recursos pagos opcionais podem vir depois."}
    }

    for {path, locale, accept_language} <- @pages do
      test "#{path} answers honestly, with no price, billing period or date", %{conn: conn} do
        {question, answer} = Map.fetch!(@faq, unquote(locale))
        doc = page(conn, unquote(path), unquote(accept_language))

        assert count(doc, "details#landing-q-free") == 1
        assert text(doc, "#landing-q-free summary") == question
        assert text(doc, "#landing-q-free p") == answer

        refute answer =~ ~r/(\$|R\$|US\$|€)\s*\d/
        refute answer =~ ~r/per month|per year|\/month|por mês|mensal|anual/i

        refute answer =~
                 ~r/\d{4}|\d{1,2}\/\d{1,2}|janeiro|fevereiro|março|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro|january|february|march|april|june|july|august|september|october|november|december/i

        refute answer =~ ~r/no paid tier|sem plano pago/i
      end
    end
  end

  describe "the paid-features passage on the terms page" do
    @terms %{
      "en" =>
        {"/terms", "en-US,en;q=0.9",
         "Fretmonk may offer optional paid features. Nobody is charged without choosing to buy, and we tell you before a feature you already use becomes paid.",
         "These terms of use will describe the rules for using Fretmonk. While the product is under construction, this text is provisional. When you sign in with Google, we store only your name, email and profile photo; your email is not shown to other people. Practice audio never leaves your device."},
      "pt_BR" =>
        {"/pt-BR/terms", nil,
         "O Fretmonk pode oferecer recursos pagos opcionais. Ninguém é cobrado sem escolher comprar, e avisamos antes que um recurso que você já usa passe a ser pago.",
         "Os termos de uso descreverão as regras de utilização do Fretmonk. Enquanto o produto estiver em construção, este texto é provisório. Ao entrar com o Google, guardamos apenas seu nome, e-mail e foto de perfil; seu e-mail não é mostrado a outras pessoas. O áudio da prática nunca sai do seu dispositivo."}
    }

    # contract §3: the passage is the next sibling of the terms.body paragraph, which stays as is
    defp assert_terms(doc, passage, body) do
      assert count(doc, "p#terms-paid-features") == 1
      assert count(doc, "#provisional-notice") == 1

      assert [body_p, added_p] =
               doc |> LazyHTML.query("article.prose-page > p") |> Enum.to_list()

      assert LazyHTML.attribute(added_p, "id") == ["terms-paid-features"]
      assert LazyHTML.text(added_p) |> String.trim() == passage
      assert LazyHTML.text(body_p) |> String.trim() == body
    end

    for {locale, {path, _accept_language, _passage, _body}} <- @terms do
      test "#{path} shows the passage after the unchanged body, for a visitor", %{conn: conn} do
        {path, accept_language, passage, body} = Map.fetch!(@terms, unquote(locale))
        assert_terms(page(conn, path, accept_language), passage, body)
      end

      test "#{path} shows the same passage for a signed-in user", %{conn: conn} do
        {path, accept_language, passage, body} = Map.fetch!(@terms, unquote(locale))
        # the account language wins over the header on /terms
        account_locale = if unquote(locale) == "en", do: "en-US", else: "pt-BR"
        user = Fretmonk.AccountsFixtures.user_fixture(%{locale: account_locale})
        conn = log_in_user(conn, user)
        assert_terms(page(conn, path, accept_language), passage, body)
      end
    end
  end

  describe "no hint of prices or a way to buy" do
    # spec 070: while sales are closed the landing is as it was before payments existed
    setup do
      Fretmonk.Billing.Sales.put(false, "test")
      :ok
    end

    # contract §4: checked on the six public addresses, as a visitor
    @guarded [
      {"/", "en-US,en;q=0.9"},
      {"/pt-BR", nil},
      {"/terms", "en-US,en;q=0.9"},
      {"/pt-BR/terms", nil},
      {"/privacy", "en-US,en;q=0.9"},
      {"/pt-BR/privacy", nil}
    ]

    @retired_claims [
      "no paid tier",
      "free forever",
      "forever free",
      "always free",
      "sem plano pago",
      "não tem plano pago",
      "gratuito para sempre",
      "grátis para sempre",
      "sempre gratuito",
      "sempre grátis"
    ]

    @billing_periods ["per month", "/month", "per year", "por mês", "mensal", "anual"]
    @purchase_labels ~w(pricing upgrade buy subscribe preços assinar comprar)
    @purchase_hrefs ~w(pricing upgrade checkout)

    # scripts and styles are not visible text; drop them before extracting
    defp visible_html(html), do: Regex.replace(~r/<(script|style)\b[^>]*>.*?<\/\1>/si, html, "")

    defp guarded_page(conn, path, accept_language) do
      conn =
        if accept_language,
          do: Plug.Conn.put_req_header(conn, "accept-language", accept_language),
          else: conn

      conn |> get(path) |> html_response(200) |> visible_html() |> LazyHTML.from_document()
    end

    defp descriptions(doc) do
      ~w(meta[name=description] meta[property="og:description"] meta[name="twitter:description"])
      |> Enum.flat_map(&(doc |> LazyHTML.query(&1) |> LazyHTML.attribute("content")))
    end

    defp accessible_label(el) do
      [
        LazyHTML.text(el)
        | LazyHTML.attribute(el, "aria-label") ++ LazyHTML.attribute(el, "title")
      ]
      |> Enum.join(" ")
      |> String.downcase()
    end

    for {path, accept_language} <- @guarded do
      test "#{path} carries no retired claim, price, billing period, purchase control or tier name",
           %{conn: conn} do
        doc = guarded_page(conn, unquote(path), unquote(accept_language))

        body = doc |> LazyHTML.query("body") |> LazyHTML.text()
        shown = Enum.join([body | descriptions(doc)], " ")
        lowered = String.downcase(shown)

        for phrase <- @retired_claims do
          refute lowered =~ phrase,
                 "#{unquote(path)} contains the retired claim #{inspect(phrase)}"
        end

        for period <- @billing_periods do
          refute lowered =~ period,
                 "#{unquote(path)} contains the billing period #{inspect(period)}"
        end

        amounts = Regex.scan(~r/(?:US\$|R\$|\$|€)\s*\d[\d.,]*/u, shown) |> List.flatten()

        assert Enum.all?(amounts, &(&1 in ["$0", "R$ 0"])),
               "#{unquote(path)} shows a price: #{inspect(amounts)}"

        refute shown =~ ~r/\bPro\b/, "#{unquote(path)} names a Pro tier"

        for el <- doc |> LazyHTML.query("a, button") |> Enum.to_list() do
          label = accessible_label(el)

          for word <- @purchase_labels do
            refute label =~ word,
                   "#{unquote(path)} has a control labelled #{inspect(word)}: #{inspect(label)}"
          end

          for href <- LazyHTML.attribute(el, "href"), word <- @purchase_hrefs do
            refute String.downcase(href) =~ word,
                   "#{unquote(path)} links to #{inspect(href)}"
          end
        end
      end
    end
  end
end
