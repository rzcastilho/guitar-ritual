defmodule FretmonkWeb.LandingTest do
  use FretmonkWeb.ConnCase, async: true

  import Fretmonk.GalleryFixtures
  import Fretmonk.TemplatesFixtures, only: [template_fixture: 1]

  # contracts/ui-landing.md §§ 1-5; catalog-keys.md § 9

  @sections ~w(landing-hero landing-demo-section landing-facts features how plans faq landing-closing)

  # The landing never promises a chart or a graph (045, L23 lifts the tool and language terms).
  @forbidden ["gráfico", "chart"]

  defp landing(conn, locale \\ "pt_BR") do
    Gettext.put_locale(FretmonkWeb.Gettext, locale)
    conn |> get(~p"/") |> html_response(200) |> LazyHTML.from_document()
  end

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()
  defp has?(doc, selector), do: count(doc, selector) > 0

  defp attr(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  test "the sections come in contract order, with the plans call between steps and questions", %{
    conn: conn
  } do
    doc = landing(conn)

    ids =
      doc
      |> LazyHTML.query("main#main > section")
      |> Enum.map(&(&1 |> LazyHTML.attribute("id") |> List.first()))

    assert ids == @sections
    assert has?(doc, "section#plans a#landing-plans-cta.outline-button")
    assert attr(doc, "#landing-plans-cta", "href") == ["/gallery"]
    refute has?(doc, "#plans .landing-card")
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

  test "three cards, four facts, three steps and five closed questions", %{conn: conn} do
    doc = landing(conn)

    assert count(doc, "#landing-feature-cards > li") == 3

    for id <- ~w(landing-card-plan landing-card-tools landing-card-video),
        do: assert(has?(doc, "##{id}"))

    values =
      doc
      |> LazyHTML.query(".landing-fact .landing-fact-value")
      |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

    assert values == ["R$ 0", "3", "7", "0"]
    assert count(doc, ".landing-fact") == 4
    assert count(doc, "#faq p.landing-eyebrow") == 1

    assert count(doc, "ol#landing-steps > li") == 3
    assert count(doc, "details.landing-question") == 5
    assert count(doc, "details.landing-question[open]") == 0

    for id <-
          ~w(landing-q-free landing-q-install landing-q-google landing-q-upload landing-q-beginners) do
      assert has?(doc, "details##{id} summary")
    end
  end

  test "the first-visit intro is hidden until the script decides, and the hero is complete", %{
    conn: conn
  } do
    doc = landing(conn)

    assert has?(doc, "#landing-hero #landing-intro[hidden]")
    assert has?(doc, "#landing-hero button#landing-intro-skip[type=button][hidden]")
    assert has?(doc, "#landing-hero h1#landing-hero-title")
    assert has?(doc, "#landing-hero a#landing-hero-cta")
  end

  test "every call to action leads to the sign-in screen except the ones to the steps and the gallery",
       %{
         conn: conn
       } do
    doc = landing(conn)

    for id <-
          ~w(landing-sign-in landing-start-free landing-hero-cta landing-closing-cta) do
      assert attr(doc, "##{id}", "href") == ["/sign-in"], "##{id} does not lead to /sign-in"
    end

    assert attr(doc, "#landing-see-how", "href") == ["#how"]
    assert attr(doc, "#landing-plans-cta", "href") == ["/gallery"]

    hrefs =
      doc
      |> LazyHTML.query("main a[href], #landing-top-bar a[href]:not(#brand-lockup)")
      |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))

    assert hrefs != []

    for href <- hrefs do
      assert href in ["/sign-in", "/gallery"] or String.starts_with?(href, "#"),
             "stray link #{href}"
    end
  end

  test "the bar navigation is labeled and reaches four sections", %{conn: conn} do
    doc = landing(conn)

    assert [label] = attr(doc, "#landing-nav", "aria-label")
    assert label == "Nesta página"
    assert attr(doc, "#landing-nav a", "href") == ["#features", "#how", "#plans", "#faq"]
  end

  test "the closing call is large with a trailing arrow and the questions carry a chevron", %{
    conn: conn
  } do
    doc = landing(conn)

    assert has?(doc, "a#landing-closing-cta.landing-cta-large .hero-arrow-right")
    assert count(doc, "details.landing-question summary .hero-chevron-down") == 5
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

  test "the footer has the terms and privacy links and two plain language links, no picker",
       %{conn: conn} do
    doc = landing(conn)

    hrefs = attr(doc, "#landing-footer .landing-footer-links a", "href")
    assert hrefs == ["/terms", "/privacy", "/", "/pt-BR"]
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

  test "the badge names both languages and the hero names the real tools", %{conn: conn} do
    doc = landing(conn)

    badge = doc |> LazyHTML.query("#landing-status-tag") |> LazyHTML.text() |> String.downcase()
    assert badge =~ "português e inglês"

    hero = doc |> LazyHTML.query("#landing-hero-text") |> LazyHTML.text() |> String.downcase()
    for tool <- ~w(metrônomo afinador gravador tablatura braço), do: assert(hero =~ tool)
  end

  test "the metronome card shows the tempo once", %{conn: conn} do
    doc = landing(conn)

    assert count(doc, "#landing-card-tools .metronome-bpm") == 1
    refute has?(doc, "#landing-card-tools .landing-tempo-token")
  end

  test "there is no testimonial, rating or user-count markup", %{conn: conn} do
    doc = landing(conn)

    refute has?(doc, "blockquote, [itemprop=aggregateRating], [itemprop=review], .testimonial")
    refute has?(doc, "[class*=testimonial], [class*=rating], [id*=testimonial]")
  end

  describe "the plans section leads into the gallery" do
    # contracts/ui.md § Landing; FR-018..FR-020

    setup do
      template_fixture(%{key: "chromatic-1-2-3-4"})
      :ok
    end

    defp plan(key, pt, en) do
      plan_input(%{
        key: key,
        texts: %{
          "pt" => %{"title" => pt, "description" => ""},
          "en" => %{"title" => en, "description" => ""}
        }
      })
    end

    defp page(conn, path, accept_language) do
      conn
      |> put_req_header("accept-language", accept_language)
      |> get(path)
      |> html_response(200)
      |> LazyHTML.from_document()
    end

    defp card_text(doc, key),
      do: doc |> LazyHTML.query("#landing-plan-#{key} [data-role=title]") |> LazyHTML.text()

    test "shows the three newest team plans, each leading to its plan page", %{conn: conn} do
      load_plans!(for key <- ~w(um dois tres quatro), do: plan(key, "PT #{key}", "EN #{key}"))

      doc = page(conn, "/pt-BR", "pt-BR")

      ids =
        doc
        |> LazyHTML.query("#landing-plans-list > li")
        |> Enum.map(&(&1 |> LazyHTML.attribute("id") |> List.first()))

      assert length(ids) == 3
      assert Enum.all?(ids, &String.starts_with?(&1, "landing-plan-"))

      for id <- ids do
        key = String.replace_prefix(id, "landing-plan-", "")
        assert attr(doc, "##{id} a.outline-button", "href") == ["/gallery/plans/#{key}"]
      end

      assert attr(doc, "#landing-plans-cta", "href") == ["/gallery"]
    end

    test "the cards follow the language of the page", %{conn: conn} do
      load_plans!([plan("so-um", "Plano em português", "Plan in English")])

      assert card_text(page(conn, "/pt-BR", "en"), "so-um") =~ "Plano em português"
      assert card_text(page(conn, "/", "en"), "so-um") =~ "Plan in English"
    end

    test "falls back to Portuguese for a plan with no English text", %{conn: conn} do
      load_plans!([
        plan_input(%{
          key: "somente-pt",
          texts: %{"pt" => %{"title" => "Só português", "description" => ""}}
        })
      ])

      assert card_text(page(conn, "/", "en"), "somente-pt") =~ "Só português"
    end

    test "fewer than three plans show those; none omits the list but keeps text and CTA", %{
      conn: conn
    } do
      doc = page(conn, "/", "en")

      refute has?(doc, "#landing-plans-list")
      assert has?(doc, "#landing-plans-title")
      assert attr(doc, "#landing-plans-cta", "href") == ["/gallery"]

      load_plans!([plan("a", "A", "A"), plan("b", "B", "B")])

      assert count(page(conn, "/", "en"), "#landing-plans-list > li") == 2
    end

    test "a plan that is no longer listed is absent on the next request", %{conn: conn} do
      load_plans!([plan("sai", "Sai", "Leaves")])
      assert has?(page(conn, "/", "en"), "#landing-plan-sai")

      load_plans!([
        plan_input(%{
          key: "sai",
          texts: %{"en" => %{"title" => "Leaves", "description" => ""}}
        })
      ])

      refute has?(page(conn, "/", "en"), "#landing-plan-sai")
    end

    test "still renders the landing when reading the plans fails", %{conn: conn} do
      load_plans!([plan("x", "X", "X")])
      Fretmonk.Repo.query!("ALTER TABLE gallery_plans RENAME TO gallery_plans_gone")

      doc = page(conn, "/", "en")

      assert has?(doc, "#landing-hero")
      refute has?(doc, "#landing-plans-list")
      assert attr(doc, "#landing-plans-cta", "href") == ["/gallery"]
    end
  end
end
