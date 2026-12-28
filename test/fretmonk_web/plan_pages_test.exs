defmodule FretmonkWeb.PlanPagesTest do
  use ExUnit.Case, async: true

  alias FretmonkWeb.PlanPages

  @origin FretmonkWeb.Endpoint.url()

  describe "short_description/2 (data-model.md Short description)" do
    test "a short text is kept" do
      assert PlanPages.short_description("Warm up daily.", "fallback") == "Warm up daily."
    end

    test "whitespace and line breaks collapse to one space and the ends are trimmed" do
      assert PlanPages.short_description("  One\n\ntwo \t three\r\n ", "fallback") ==
               "One two three"
    end

    test "a blank or nil text gives the fallback" do
      assert PlanPages.short_description("", "fallback") == "fallback"
      assert PlanPages.short_description(" \n\t ", "fallback") == "fallback"
      assert PlanPages.short_description(nil, "fallback") == "fallback"
    end

    test "exactly 160 graphemes is kept whole" do
      text = String.duplicate("a", 160)
      assert PlanPages.short_description(text, "fallback") == text
    end

    test "160 graphemes counts accented letters as one" do
      text = String.duplicate("é", 160)
      assert PlanPages.short_description(text, "fallback") == text
    end

    test "a longer text is cut at the last word of the first 159 graphemes, plus an ellipsis" do
      text = String.duplicate("word ", 40)
      result = PlanPages.short_description(text, "fallback")

      assert String.ends_with?(result, "word…")
      assert String.length(result) <= 160
      refute String.contains?(result, "  ")
    end

    test "161 characters with no space in the first 159 is cut hard at 159" do
      text = String.duplicate("a", 159) <> " bb"
      result = PlanPages.short_description(text, "fallback")

      assert result == String.duplicate("a", 159) <> "…"
      assert String.length(result) == 160
    end

    test "a long unbroken text is cut hard at 159 graphemes" do
      result = PlanPages.short_description(String.duplicate("a", 500), "fallback")

      assert result == String.duplicate("a", 159) <> "…"
    end

    test "markup stays as text" do
      text = ~s|<b>Bold</b> & "quoted" <script>alert(1)</script>|
      assert PlanPages.short_description(text, "fallback") == text
    end
  end

  describe "fallback/4 and facts_line/4" do
    test "the fallback sentence is in the requested language" do
      assert PlanPages.fallback("intermediate", 5, 150, "en-US") =~ "guitar practice plan"
      assert PlanPages.fallback("intermediate", 5, 150, "pt-BR") =~ "Plano de estudo de guitarra"
    end

    test "the facts line is level, a middle dot and the load" do
      assert PlanPages.facts_line("intermediate", 5, 150, "en-US") ==
               "Intermediate · 5 days · 2h 30 a week"

      assert PlanPages.facts_line("beginner", 3, 90, "pt-BR") =~ " · "
    end

    test "the language does not leak into the caller's locale" do
      before = Gettext.get_locale(FretmonkWeb.Gettext)
      PlanPages.facts_line("beginner", 3, 90, "pt-BR")
      assert Gettext.get_locale(FretmonkWeb.Gettext) == before
    end
  end

  describe "paths/1" do
    test "a team key has an English and a Portuguese path" do
      assert PlanPages.paths({:team, "k"}) == %{
               en_path: "/gallery/plans/k",
               pt_path: "/pt-BR/gallery/plans/k"
             }
    end

    test "a publication id has one path" do
      assert PlanPages.paths({:community, "abc"}) == %{pub_path: "/gallery/publications/abc"}
    end
  end

  describe "preferred_url/2 (data-model.md Preferred address)" do
    test "bilingual plan shown in English: the English address" do
      assert PlanPages.preferred_url({:team, "k", ["en", "pt"]}, "en-US") ==
               @origin <> "/gallery/plans/k"
    end

    test "bilingual plan shown in Portuguese: the Portuguese address" do
      assert PlanPages.preferred_url({:team, "k", ["en", "pt"]}, "pt-BR") ==
               @origin <> "/pt-BR/gallery/plans/k"
    end

    test "Portuguese-only plan: the Portuguese address whatever the page language" do
      for locale <- ["en-US", "pt-BR", nil] do
        assert PlanPages.preferred_url({:team, "p", ["pt"]}, locale) ==
                 @origin <> "/pt-BR/gallery/plans/p"
      end
    end

    test "a pseudo-locale counts as English" do
      assert PlanPages.preferred_url({:team, "k", ["en", "pt"]}, "qps-ploc") ==
               @origin <> "/gallery/plans/k"
    end

    test "community plan: its one address" do
      for locale <- ["en-US", "pt-BR"] do
        assert PlanPages.preferred_url({:community, "u"}, locale) ==
                 @origin <> "/gallery/publications/u"
      end
    end

    test "head_language/2 follows the same table" do
      assert PlanPages.head_language(["en", "pt"], "en-US") == "en-US"
      assert PlanPages.head_language(["en", "pt"], "pt-BR") == "pt-BR"
      assert PlanPages.head_language(["pt"], "en-US") == "pt-BR"
    end
  end

  describe "sitemap_urls/1 (data-model.md Site map entry)" do
    test "with nothing findable: the six pages then the gallery" do
      urls = PlanPages.sitemap_urls(%{team: [], community: []})

      assert length(urls) == 7
      assert List.last(urls) == @origin <> "/gallery"
      assert Enum.take(urls, 6) == FretmonkWeb.PublicPages.sitemap_urls()
    end

    test "team plans in order, English address only with English text, then publications" do
      urls =
        PlanPages.sitemap_urls(%{
          team: [%{key: "a", languages: ["en", "pt"]}, %{key: "b", languages: ["pt"]}],
          community: ["u1", "u2"]
        })

      assert Enum.drop(urls, 7) == [
               @origin <> "/gallery/plans/a",
               @origin <> "/pt-BR/gallery/plans/a",
               @origin <> "/pt-BR/gallery/plans/b",
               @origin <> "/gallery/publications/u1",
               @origin <> "/gallery/publications/u2"
             ]

      assert urls == Enum.uniq(urls)
    end

    test "no address has a query string or fragment" do
      urls =
        PlanPages.sitemap_urls(%{team: [%{key: "a", languages: ["en", "pt"]}], community: ["u"]})

      refute Enum.any?(urls, &(&1 =~ ~r/[?#]/))
    end
  end
end
