defmodule FretmonkWeb.PageControllerSalesOpenTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Entitlements
  alias Fretmonk.Billing.Sales
  alias FretmonkWeb.Format

  @prices [
    {:usd, :monthly, "#landing-price-usd-monthly"},
    {:usd, :yearly, "#landing-price-usd-yearly"},
    {:brl, :monthly, "#landing-price-brl-monthly"},
    {:brl, :yearly, "#landing-price-brl-yearly"}
  ]

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp has_selector?(doc, selector), do: LazyHTML.query(doc, selector) |> Enum.count() > 0

  defp text_of(doc, selector),
    do: doc |> LazyHTML.query(selector) |> LazyHTML.text() |> normalize()

  defp normalize(text), do: text |> String.replace(~r/\s+/, " ") |> String.trim()

  defp price_text(currency, plan, locale) do
    {:ok, cents} = Entitlements.price(currency, plan)
    Gettext.with_locale(FretmonkWeb.Gettext, locale, fn -> Format.money(cents, currency) end)
  end

  describe "with sales open" do
    setup do
      Sales.put(true, "test")
      :ok
    end

    for {path, locale} <- [{"/", "en"}, {"/pt-BR", "pt_BR"}] do
      test "#{path} shows Free and Pro, four prices, the trial line and the legal links" do
        doc = build_conn() |> get(unquote(path)) |> document()

        assert has_selector?(doc, "#landing-tiers")
        assert has_selector?(doc, "#landing-trial-line")
        assert has_selector?(doc, "#landing-terms-link")
        assert has_selector?(doc, "#landing-privacy-link")
        assert has_selector?(doc, "#landing-hero-cta")
        assert has_selector?(doc, "#landing-start-free")

        for {currency, plan, id} <- @prices do
          assert text_of(doc, id) == price_text(currency, plan, unquote(locale))
        end

        trial_line = text_of(doc, "#landing-trial-line")
        assert trial_line =~ Integer.to_string(Entitlements.trial_days())
      end

      test "#{path} links the terms and the privacy policy in the page's language" do
        doc = build_conn() |> get(unquote(path)) |> document()

        [terms] = doc |> LazyHTML.query("#landing-terms-link") |> LazyHTML.attribute("href")
        [privacy] = doc |> LazyHTML.query("#landing-privacy-link") |> LazyHTML.attribute("href")

        prefix = if unquote(locale) == "pt_BR", do: "/pt-BR", else: ""
        assert terms == prefix <> "/terms"
        assert privacy == prefix <> "/privacy"
      end

      test "#{path} price answer names the prices and the trial and claims nothing is free of charge" do
        doc = build_conn() |> get(unquote(path)) |> document()

        assert has_selector?(doc, "#landing-faq-price")
        refute has_selector?(doc, "#landing-q-free")

        answer = text_of(doc, "#landing-faq-price")
        assert answer =~ price_text(:usd, :monthly, unquote(locale))
        assert answer =~ price_text(:brl, :yearly, unquote(locale))
        refute answer =~ ~r/nothing is paid|nada é pago|may come later|podem vir depois/i
      end
    end

    test "Free and Pro come from the comparison, not from the template" do
      doc = build_conn() |> get(~p"/") |> document()
      comparison = Entitlements.comparison()

      assert has_selector?(doc, "#landing-tier-free")
      assert has_selector?(doc, "#landing-tier-pro")

      for tool <- comparison.pro_tools do
        assert has_selector?(doc, "#landing-tier-tool-#{tool}")
      end
    end

    test "changing a configured price changes every surface of the page" do
      original = Application.fetch_env!(:fretmonk, Entitlements)
      prices = Keyword.fetch!(original, :prices)

      on_exit(fn -> Application.put_env(:fretmonk, Entitlements, original) end)

      Application.put_env(
        :fretmonk,
        Entitlements,
        Keyword.put(original, :prices, %{prices | {:usd, :monthly} => 1_234})
      )

      doc = build_conn() |> get(~p"/") |> document()

      assert text_of(doc, "#landing-price-usd-monthly") == "US$12.34"
      assert text_of(doc, "#landing-faq-price") =~ "US$12.34"
    end

    test "sales open but not openable (a price unset) shows the closed page" do
      original = Application.fetch_env!(:fretmonk, Entitlements)
      prices = Keyword.fetch!(original, :prices)

      on_exit(fn -> Application.put_env(:fretmonk, Entitlements, original) end)

      Application.put_env(
        :fretmonk,
        Entitlements,
        Keyword.put(original, :prices, %{prices | {:brl, :yearly} => nil})
      )

      doc = build_conn() |> get(~p"/") |> document()
      refute has_selector?(doc, "#landing-tiers")
      assert has_selector?(doc, "#landing-q-free")
    end
  end

  test "with sales closed nothing of the open page renders" do
    Sales.put(false, "test")
    doc = build_conn() |> get(~p"/") |> document()
    refute has_selector?(doc, "#landing-tiers")
    refute has_selector?(doc, "#landing-faq-price")
  end
end
