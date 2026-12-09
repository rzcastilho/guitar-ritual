defmodule GuitarRitualWeb.LandingTest do
  use GuitarRitualWeb.ConnCase, async: true

  # contracts/ui-landing.md §§ 1-5; catalog-keys.md § 9

  @sections ~w(landing-hero landing-demo-section landing-facts features how faq landing-closing)

  @forbidden [
    "inglês",
    "english",
    "afinador",
    "tuner",
    "tablatura",
    "tablature",
    "braço",
    "fretboard",
    "gravador",
    "gravaç",
    "recorder",
    "recording",
    "galeria",
    "gallery",
    "gráfico",
    "chart",
    "plano pronto",
    "planos prontos",
    "ready-made"
  ]

  defp landing(conn, locale \\ "pt_BR") do
    Gettext.put_locale(GuitarRitualWeb.Gettext, locale)
    conn |> get(~p"/") |> html_response(200) |> LazyHTML.from_document()
  end

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()
  defp has?(doc, selector), do: count(doc, selector) > 0

  defp attr(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  test "the sections come in contract order and there is no plans section", %{conn: conn} do
    doc = landing(conn)

    ids =
      doc
      |> LazyHTML.query("main#main > section")
      |> Enum.map(&(&1 |> LazyHTML.attribute("id") |> List.first()))

    assert ids == @sections
    refute has?(doc, "#plans")
    assert has?(doc, "body.landing")
    assert has?(doc, "header#landing-top-bar #brand-lockup")
    assert has?(doc, "footer#landing-footer")
  end

  test "one h1 holds one gradient word", %{conn: conn} do
    doc = landing(conn)

    assert count(doc, "h1") == 1
    assert count(doc, "h1#landing-hero-title .landing-gradient-word") == 1
    assert count(doc, ".landing-gradient-word") == 1

    assert doc |> LazyHTML.query(".landing-gradient-word") |> LazyHTML.text() |> String.trim() ==
             "ritual"

    # No whitespace text node between the gradient word and the comma that follows it (R-15).
    title = doc |> LazyHTML.query("h1#landing-hero-title") |> LazyHTML.text()
    refute title =~ ~r/ritual\s+,/
  end

  test "three cards, three facts, three steps and four closed questions", %{conn: conn} do
    doc = landing(conn)

    assert count(doc, "#landing-feature-cards > li") == 3

    for id <- ~w(landing-card-plan landing-card-tools landing-card-video),
        do: assert(has?(doc, "##{id}"))

    values =
      doc
      |> LazyHTML.query(".landing-fact .landing-fact-value")
      |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

    assert values == ["R$ 0", "3", "7"]
    assert count(doc, ".landing-fact") == 3
    assert count(doc, "#faq p.landing-eyebrow") == 1

    assert count(doc, "ol#landing-steps > li") == 3
    assert count(doc, "details.landing-question") == 4
    assert count(doc, "details.landing-question[open]") == 0

    for id <- ~w(landing-q-free landing-q-install landing-q-google landing-q-upload) do
      assert has?(doc, "details##{id} summary")
    end
  end

  test "every call to action leads to the sign-in screen except the one to the steps", %{
    conn: conn
  } do
    doc = landing(conn)

    for id <- ~w(landing-sign-in landing-start-free landing-hero-cta landing-closing-cta) do
      assert attr(doc, "##{id}", "href") == ["/sign-in"], "##{id} does not lead to /sign-in"
    end

    assert attr(doc, "#landing-see-how", "href") == ["#how"]

    hrefs =
      doc
      |> LazyHTML.query("main a[href], #landing-top-bar a[href]:not(#brand-lockup)")
      |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

    assert hrefs != []

    for href <- hrefs do
      assert href == "/sign-in" or String.starts_with?(href, "#"), "stray link #{href}"
    end
  end

  test "the bar navigation is labeled and reaches three sections", %{conn: conn} do
    doc = landing(conn)

    assert [label] = attr(doc, "#landing-nav", "aria-label")
    assert label == "Nesta página"
    assert attr(doc, "#landing-nav a", "href") == ["#features", "#how", "#faq"]
  end

  test "the demo is one labeled image with an inert, hidden frame", %{conn: conn} do
    doc = landing(conn)

    assert attr(doc, "#landing-demo", "role") == ["img"]
    assert [alt] = attr(doc, "#landing-demo", "aria-label")
    assert alt != ""

    assert has?(doc, "#landing-demo .landing-demo-frame[inert][aria-hidden='true']")

    focusable =
      "#landing-demo .landing-demo-frame :is(a, button, input, select, textarea, audio, video, iframe, [tabindex], [contenteditable])"

    assert count(doc, focusable) == 0
    assert count(doc, "#landing-demo [aria-live], #landing-demo [role=status]") == 0
  end

  test "the toggle and Start free are hidden until script reveals them", %{conn: conn} do
    doc = landing(conn)

    assert has?(doc, "#landing-start-free[hidden]")
    assert has?(doc, "#landing-demo-toggle[hidden]")
    assert attr(doc, "#landing-demo-toggle", "data-label-pause") != []
    assert attr(doc, "#landing-demo-toggle", "data-label-resume") != []
    assert attr(doc, "#landing-demo-toggle", "aria-pressed") == ["false"]

    assert doc |> LazyHTML.query("#landing-demo-timer") |> LazyHTML.text() |> String.trim() ==
             "07:42"

    assert has?(doc, "#landing-demo-beat-1[data-current]")
  end

  test "the footer has only the terms and privacy links and no language switch", %{conn: conn} do
    doc = landing(conn)

    hrefs = attr(doc, "#landing-footer .landing-footer-links a", "href")
    assert hrefs == ["/terms", "/privacy"]
    refute has?(doc, "#landing-footer select, #landing-footer [role=listbox]")
  end

  for locale <- ["pt_BR", "en"] do
    test "no forbidden term is rendered in #{locale}", %{conn: conn} do
      doc = landing(conn, unquote(locale))
      text = doc |> LazyHTML.query("body") |> LazyHTML.text() |> String.downcase()

      attrs =
        doc
        |> LazyHTML.query("[aria-label], [alt], [title]")
        |> Enum.flat_map(fn el ->
          LazyHTML.attribute(el, "aria-label") ++
            LazyHTML.attribute(el, "alt") ++ LazyHTML.attribute(el, "title")
        end)
        |> Enum.join(" ")
        |> String.downcase()

      for term <- @forbidden do
        refute text =~ term, "#{unquote(locale)} page contains #{inspect(term)}"
        refute attrs =~ term, "#{unquote(locale)} attributes contain #{inspect(term)}"
      end
    end
  end

  test "there is no testimonial, rating or user-count markup", %{conn: conn} do
    doc = landing(conn)

    refute has?(doc, "blockquote, [itemprop=aggregateRating], [itemprop=review], .testimonial")
    refute has?(doc, "[class*=testimonial], [class*=rating], [id*=testimonial]")
  end
end
