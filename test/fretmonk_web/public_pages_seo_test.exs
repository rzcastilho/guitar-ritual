defmodule FretmonkWeb.PublicPagesSeoTest do
  @moduledoc "The address table of the six public pages (FR-001, FR-008, FR-009)."
  use ExUnit.Case, async: true

  alias FretmonkWeb.PublicPages

  @origin FretmonkWeb.Endpoint.url()

  defp urls,
    do:
      Enum.map(PublicPages.pages(), fn {page, lang} -> PublicPages.canonical_url(page, lang) end)

  test "six distinct canonical URLs on the configured origin" do
    assert length(PublicPages.pages()) == 6
    assert length(Enum.uniq(urls())) == 6
    assert Enum.all?(urls(), &String.starts_with?(&1, @origin))
  end

  test "root keeps its slash and no other path ends in one" do
    assert PublicPages.canonical_url(:landing, "en-US") == @origin <> "/"

    for {page, lang} <- PublicPages.pages(), {page, lang} != {:landing, "en-US"} do
      refute String.ends_with?(PublicPages.path(page, lang), "/")
    end
  end

  test "no query or fragment in any URL" do
    for url <- urls() ++ PublicPages.sitemap_urls(), do: refute(url =~ ~r/[?#]/)
  end

  test "nil language gives the English path" do
    for page <- [:landing, :terms, :privacy] do
      assert PublicPages.path(page, nil) == PublicPages.path(page, "en-US")
    end
  end

  test "alternates are en, pt-BR, x-default in that order" do
    for page <- [:landing, :terms, :privacy] do
      english = PublicPages.canonical_url(page, "en-US")
      portuguese = PublicPages.canonical_url(page, "pt-BR")

      assert PublicPages.alternates(page) ==
               [{"en", english}, {"pt-BR", portuguese}, {"x-default", english}]
    end
  end

  test "sitemap order: English landing, terms, privacy, then Portuguese" do
    assert PublicPages.sitemap_urls() == [
             @origin <> "/",
             @origin <> "/terms",
             @origin <> "/privacy",
             @origin <> "/pt-BR",
             @origin <> "/pt-BR/terms",
             @origin <> "/pt-BR/privacy"
           ]
  end

  describe "head/3" do
    @pages for page <- [:landing, :terms, :privacy], do: page

    # `head/3` takes its text from the active Gettext locale (the process's, as in a request).
    defp head(page, language, locale) do
      Gettext.put_locale(FretmonkWeb.Gettext, locale)
      PublicPages.head(page, language, locale)
    end

    defp heads(locale, language \\ "en-US") do
      for page <- @pages, do: {page, head(page, language, locale)}
    end

    test "every description is 50-160 characters of plain text in both catalogs" do
      for locale <- ["en", "pt_BR"], {page, head} <- heads(locale) do
        length = String.length(head.description)
        assert length in 50..160, "#{page}/#{locale}: #{length} characters"
        refute head.description =~ ~r/[<>&]/
      end
    end

    test "the three descriptions differ in each language" do
      for locale <- ["en", "pt_BR"] do
        descriptions = for {_page, head} <- heads(locale), do: head.description
        assert length(Enum.uniq(descriptions)) == 3
      end
    end

    test "the description follows the rendered language, the address does not" do
      english = head(:landing, "en-US", "en")
      portuguese = head(:landing, "en-US", "pt_BR")

      refute english.description == portuguese.description
      assert english.canonical == portuguese.canonical
      assert english.alternates == portuguese.alternates
      assert {english.locale, english.locale_alternate} == {"en_US", "pt_BR"}
      assert {portuguese.locale, portuguese.locale_alternate} == {"pt_BR", "en_US"}
    end

    test "every URL starts with the origin and has no query or fragment" do
      for language <- ["en-US", "pt-BR"], {_page, head} <- heads("en", language) do
        urls = [head.canonical, head.image | Enum.map(head.alternates, &elem(&1, 1))]

        for url <- urls do
          assert String.starts_with?(url, @origin)
          refute url =~ ~r/[?#]/
        end
      end
    end

    test "the landing title stands alone, the others end with the product name" do
      assert head(:landing, "en-US", "en").title ==
               "Fretmonk — your guitar practice, one block at a time"

      assert head(:terms, "en-US", "en").title == "Terms of use · Fretmonk"
      assert head(:privacy, "pt-BR", "pt_BR").title =~ ~r/ · Fretmonk$/
    end
  end
end
