defmodule FretmonkWeb.GalleryVisitorLiveTest do
  @moduledoc "The gallery list opened with no session (spec 060, US1)."
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest
  import Fretmonk.AccountsFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Repo

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    :ok
  end

  defp texts(title), do: %{"pt" => %{"title" => title, "description" => "Sobre #{title}"}}

  defp card_titles(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#gallery_plans [data-role=title]")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  defp author_scope(name) do
    user_fixture() |> Ecto.Changeset.change(name: name) |> Repo.update!() |> scope_fixture()
  end

  test "a visitor opens the list with its heading, filters, count and cards", %{conn: conn} do
    load_plans!([plan_input(%{key: "um", texts: texts("Plano um")})])

    assert conn |> get(~p"/gallery") |> html_response(200) =~ "gallery-heading"

    {:ok, view, _html} = live(conn, ~p"/gallery")

    assert has_element?(view, "#gallery-heading")
    assert has_element?(view, "#gallery-filters")
    assert has_element?(view, "#gallery-count")
    assert has_element?(view, "#gallery_plans")
    assert card_titles(view) == ["Plano um"]
    assert has_element?(view, "#visitor-sign-in")
  end

  test "level, topic and source combine and reduce cards and count", %{conn: conn} do
    load_plans!([
      plan_input(%{
        key: "a",
        level: "beginner",
        topics: ["chords"],
        texts: texts("Acordes iniciais")
      }),
      plan_input(%{
        key: "b",
        level: "advanced",
        topics: ["chords"],
        texts: texts("Acordes avançados")
      }),
      plan_input(%{key: "c", level: "beginner", topics: ["scales"], texts: texts("Escalas")})
    ])

    publication_fixture(author_scope("Ana Souza"), nil, %{"title" => "Da comunidade"})

    {:ok, view, _} = live(conn, ~p"/gallery")
    assert length(card_titles(view)) == 4

    {:ok, view, _} = live(conn, ~p"/gallery?level=beginner")
    assert Enum.sort(card_titles(view)) == ["Acordes iniciais", "Da comunidade", "Escalas"]
    refute has_element?(view, "#gallery_plans", "avançados")

    {:ok, view, _} = live(conn, ~p"/gallery?level=beginner&topic=chords")
    assert card_titles(view) == ["Acordes iniciais"]
    assert has_element?(view, "#gallery-count")

    {:ok, view, _} = live(conn, ~p"/gallery?level=beginner&topic=chords&source=community")
    assert card_titles(view) == []
    assert has_element?(view, "#gallery-no-results")
    assert has_element?(view, "#gallery-clear-filters")
  end

  test "unknown filter values are ignored", %{conn: conn} do
    load_plans!([plan_input(%{key: "a", texts: texts("Plano a")})])

    {:ok, view, _} = live(conn, ~p"/gallery?level=expert&topic=nope&source=other")

    assert card_titles(view) == ["Plano a"]
  end

  test "cards show the origin line and offer no account control", %{conn: conn} do
    load_plans!([plan_input(%{key: "time", texts: texts("Do time")})])
    publication = publication_fixture(author_scope("Ana Souza"), nil, %{"title" => "Da Ana"})

    {:ok, view, _} = live(conn, ~p"/gallery")

    assert has_element?(view, "#gallery_plans-#{publication.id} [data-role=author]", "Ana Souza")
    assert has_element?(view, "#gallery_plans [data-role=author]")
    refute has_element?(view, "[data-own]")
    refute has_element?(view, "#gallery_plans button")
    refute has_element?(view, "#gallery-plan-own")
    refute has_element?(view, "[id^=gallery-copy]")
    refute has_element?(view, "[id*=report]")
  end

  test "a signed-in-only publication never shows", %{conn: conn} do
    author = author_scope("Beto Reservado")
    narrowed = publication_fixture(author, nil, %{"title" => "Fechada quimera"})
    open = publication_fixture(author, nil, %{"title" => "Aberta zebra"})

    Repo.update_all(
      from(p in Fretmonk.Publications.Publication, where: p.id == ^narrowed.id),
      set: [reach: :signed_in, made_public_at: nil]
    )

    {:ok, view, _} = live(conn, ~p"/gallery")
    assert card_titles(view) == ["Aberta zebra"]
    refute render(view) =~ "quimera"
    assert has_element?(view, "#gallery_plans-#{open.id}")

    {:ok, view, _} = live(conn, ~p"/gallery?q=quimera")
    assert card_titles(view) == []
  end

  test "show more adds the next 20 and disappears at the end", %{conn: conn} do
    load_plans!(for n <- 1..25, do: plan_input(%{key: "plan-#{n}"}))

    {:ok, view, _} = live(conn, ~p"/gallery")
    assert length(card_titles(view)) == 20
    assert has_element?(view, "#gallery-show-more")

    view |> element("#gallery-show-more") |> render_click()

    assert length(card_titles(view)) == 25
    refute has_element?(view, "#gallery-show-more")
  end

  test "a card href carries the filters and the sign-in link returns to them", %{conn: conn} do
    load_plans!([plan_input(%{key: "acordes", level: "beginner", topics: ["chords"]})])

    {:ok, view, _} = live(conn, ~p"/gallery?level=beginner&topic=chords")

    assert has_element?(
             view,
             "#gallery-plan-link-acordes[href='/gallery/plans/acordes?level=beginner&topic=chords']"
           )

    href = view |> element("#visitor-sign-in") |> render() |> LazyHTML.from_fragment()
    [sign_in] = LazyHTML.attribute(LazyHTML.query(href, "a"), "href")
    assert sign_in == "/sign-in?return_to=%2Fgallery%3Flevel%3Dbeginner%26topic%3Dchords"
  end

  describe "the visitor header (US4)" do
    defp hrefs(view, selector) do
      view
      |> element(selector)
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("a")
      |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))
    end

    test "Sign in and Start free both return to the filtered list", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery?level=beginner")

      expected = "/sign-in?return_to=%2Fgallery%3Flevel%3Dbeginner"
      assert hrefs(view, "#visitor-sign-in") == [expected]
      assert hrefs(view, "#visitor-start-free") == [expected]
      assert has_element?(view, "#visitor-start-free.primary-button")
      assert has_element?(view, "#visitor-sign-in.outline-button")
    end

    test "the href is rebuilt from normalized filters and follows a patch", %{conn: conn} do
      load_plans!([plan_input(%{key: "a", level: "beginner", topics: ["chords"]})])

      {:ok, view, _} = live(conn, ~p"/gallery?level=nonsense&junk=1&topic=chords")

      expected = "/sign-in?return_to=%2Fgallery%3Ftopic%3Dchords"
      assert hrefs(view, "#visitor-start-free") == [expected]
      assert hrefs(view, "#visitor-sign-in") == [expected]

      view |> form("#gallery-filters", %{"level" => "beginner"}) |> render_change()
      assert_patch(view, ~p"/gallery?level=beginner&topic=chords")

      expected = "/sign-in?return_to=%2Fgallery%3Flevel%3Dbeginner%26topic%3Dchords"
      assert hrefs(view, "#visitor-start-free") == [expected]
      assert hrefs(view, "#visitor-sign-in") == [expected]
    end

    test "the lockup links to the landing page and there is no frame navigation", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery")

      assert has_element?(view, "#top-bar a[href='/']")
      refute has_element?(view, "#account-menu")
      refute has_element?(view, "#top-bar nav")
    end
  end

  test "a filter change patches the address; level adds a history entry", %{conn: conn} do
    load_plans!([plan_input(%{key: "a", level: "beginner"})])
    {:ok, view, _} = live(conn, ~p"/gallery")

    view |> form("#gallery-filters", %{"level" => "beginner"}) |> render_change()
    assert_patch(view, ~p"/gallery?level=beginner")
    assert length(card_titles(view)) == 1

    view |> form("#gallery-filters", %{"q" => "zzz"}) |> render_change()
    assert_patch(view, ~p"/gallery?level=beginner&q=zzz")
    assert has_element?(view, "#gallery-no-results")

    view |> element("#gallery-clear-filters") |> render_click()
    assert_patch(view, ~p"/gallery")
  end

  test "title, author and search text are escaped as plain text", %{conn: conn} do
    load_plans!([plan_input(%{key: "xss", texts: texts("<script>alert(1)</script>")})])
    publication_fixture(author_scope("<b>Eve</b>"), nil, %{"title" => "<img src=x>"})

    {:ok, view, _} = live(conn, ~p"/gallery?q=%3Cscript%3E")
    html = render(view)

    refute html =~ "<script>alert(1)</script>"
    refute html =~ "<b>Eve</b>"

    {:ok, view, _} = live(conn, ~p"/gallery")
    html = render(view)
    refute html =~ "<script>alert"
    refute html =~ "<img src=x>"
    refute html =~ "<b>Eve</b>"
    assert html =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
  end

  describe "non-public never shows; honest empty states (US2)" do
    defp narrow!(publication) do
      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    defp signed_in_only_fixture(author, title) do
      publication = publication_fixture(author, nil, %{"title" => title})
      narrow!(publication)
      publication
    end

    test "a signed-in-only publication is absent under no filter, each filter and a description search",
         %{conn: conn} do
      author = author_scope("Beto Reservado")

      narrowed =
        publication_fixture(author, nil, %{
          "title" => "Fechada",
          "description" => "palavraexclusiva",
          "level" => "beginner",
          "topics" => ["scales"]
        })

      narrow!(narrowed)

      publication_fixture(author, nil, %{"title" => "Aberta", "level" => "beginner"})

      for query <- ["", "?level=beginner", "?topic=scales", "?source=community", "?q=Fechada"] do
        {:ok, view, _} = live(conn, "/gallery" <> query)
        refute has_element?(view, "#gallery_plans-#{narrowed.id}"), "leaked under #{query}"
        refute "Fechada" in card_titles(view)
      end

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert has_element?(view, "#gallery-count", "1")

      {:ok, view, _} = live(conn, ~p"/gallery?q=palavraexclusiva")
      assert card_titles(view) == []
      assert has_element?(view, "#gallery-no-results")
      refute has_element?(view, "#gallery-count", "1 ")
    end

    test "a signed-in reader sees the same publication at the same address" do
      author = author_scope("Beto Reservado")
      narrowed = signed_in_only_fixture(author, "Fechada")

      %{conn: conn} = register_and_sign_in(%{conn: build_conn()})

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert has_element?(view, "#gallery_plans-#{narrowed.id}")
      assert "Fechada" in card_titles(view)

      {:ok, view, _} = live(conn, ~p"/gallery?source=community")
      assert has_element?(view, "#gallery_plans-#{narrowed.id}")
    end

    test "a withdrawn publication is absent for everyone", %{conn: conn} do
      author = author_scope("Ana Souza")
      plan = publishable_plan_fixture(author)
      publication = publication_fixture(author, plan, %{"title" => "Retirada"})

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert has_element?(view, "#gallery_plans-#{publication.id}")

      {:ok, _} = Fretmonk.Publications.withdraw(author, Ecto.UUID.generate(), plan.id)

      {:ok, view, _} = live(conn, ~p"/gallery")
      refute has_element?(view, "#gallery_plans-#{publication.id}")
      assert card_titles(view) == []

      %{conn: signed_in} = register_and_sign_in(%{conn: build_conn()})
      {:ok, view, _} = live(signed_in, ~p"/gallery")
      refute has_element?(view, "#gallery_plans-#{publication.id}")
    end

    test "making a publication public shows it and withdrawing hides it on the next mount",
         %{conn: conn} do
      author = author_scope("Ana Souza")
      plan = publishable_plan_fixture(author)
      publication = publication_fixture(author, plan, %{"title" => "Alternada"})
      narrow!(publication)

      {:ok, view, _} = live(conn, ~p"/gallery")
      refute has_element?(view, "#gallery_plans-#{publication.id}")

      {:ok, _} = Fretmonk.Publications.make_public(author, Ecto.UUID.generate(), plan.id)
      {:ok, view, _} = live(conn, ~p"/gallery")
      assert has_element?(view, "#gallery_plans-#{publication.id}")

      {:ok, _} = Fretmonk.Publications.withdraw(author, Ecto.UUID.generate(), plan.id)
      {:ok, view, _} = live(conn, ~p"/gallery")
      refute has_element?(view, "#gallery_plans-#{publication.id}")
    end

    test "show more never appends a publication that became unreadable between loads",
         %{conn: conn} do
      # Publishing is rate-limited per author, so each publication gets its own.
      publications =
        for n <- 1..22,
            do: publication_fixture(author_scope("Autor #{n}"), nil, %{"title" => "Pub #{n}"})

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert length(card_titles(view)) == 20
      assert has_element?(view, "#gallery-show-more")

      # Every publication not yet on the page becomes signed-in only after the first load.
      shown =
        view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("#gallery_plans > li")

      shown_ids = shown |> LazyHTML.attribute("id") |> MapSet.new()

      for publication <- publications,
          not MapSet.member?(shown_ids, "gallery_plans-#{publication.id}"),
          do: narrow!(publication)

      view |> element("#gallery-show-more") |> render_click()

      assert length(card_titles(view)) == 20

      for publication <- publications,
          not MapSet.member?(shown_ids, "gallery_plans-#{publication.id}"),
          do: refute(has_element?(view, "#gallery_plans-#{publication.id}"))
    end

    test "a search matching nothing shows no-results and clearing restores the list",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "a", texts: texts("Plano a")})])

      {:ok, view, _} = live(conn, ~p"/gallery?q=nadaquecombine")
      assert has_element?(view, "#gallery-no-results")
      assert has_element?(view, "#gallery-clear-filters")
      assert has_element?(view, "#gallery-count")
      assert card_titles(view) == []

      view |> element("#gallery-clear-filters") |> render_click()
      assert_patch(view, ~p"/gallery")
      refute has_element?(view, "#gallery-no-results")
      assert card_titles(view) == ["Plano a"]
    end

    test "with only signed-in publications the visitor sees the empty state, no count, no clear action",
         %{conn: conn} do
      author = author_scope("Beto Reservado")
      signed_in_only_fixture(author, "Fechada")

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert has_element?(view, "#gallery-empty")
      refute has_element?(view, "#gallery-count")
      refute has_element?(view, "#gallery-clear-filters")
      refute has_element?(view, "#gallery-filters")
      refute has_element?(view, "#gallery_plans > li")

      {:ok, view, _} = live(conn, ~p"/gallery?level=beginner&q=Fechada")
      assert has_element?(view, "#gallery-empty")
      refute has_element?(view, "#gallery-clear-filters")

      %{conn: signed_in} = register_and_sign_in(%{conn: build_conn()})
      {:ok, view, _} = live(signed_in, ~p"/gallery")
      refute has_element?(view, "#gallery-empty")
      assert has_element?(view, "#gallery-count")
      assert card_titles(view) == ["Fechada"]
    end

    test "a failing query shows the error panel with a retry link to the filtered address and no cards",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "a", level: "beginner", texts: texts("Plano a")})])
      Repo.query!("ALTER TABLE gallery_plans RENAME TO gallery_plans_away")

      try do
        {:ok, view, _} = live(conn, ~p"/gallery?level=beginner&q=plano")

        assert has_element?(view, "#gallery-load-error")

        assert has_element?(
                 view,
                 "#gallery-retry[href='/gallery?level=beginner&q=plano']"
               )

        refute has_element?(view, "#gallery_plans > li")
        refute has_element?(view, "#gallery-count")
        refute has_element?(view, "#gallery-no-results")
        refute has_element?(view, "#gallery-empty")
      after
        Repo.query!("ALTER TABLE gallery_plans_away RENAME TO gallery_plans")
      end
    end
  end

  describe "the list reads in the visitor's language (US5)" do
    defp language(conn, code), do: Plug.Conn.put_req_header(conn, "accept-language", code)

    defp card_text(view, id, role) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#gallery_plans-#{id} [data-role=#{role}]")
      |> LazyHTML.text()
      |> String.trim()
    end

    defp bilingual(key, title) do
      plan_input(%{
        key: key,
        texts: %{
          "pt" => %{"title" => "#{title} PT", "description" => "Descrição #{title}"},
          "en" => %{"title" => "#{title} EN", "description" => "Description #{title}"}
        }
      })
    end

    test "interface and team titles follow the language, never mixed", %{conn: conn} do
      load_plans!([
        bilingual("both", "Escalas"),
        plan_input(%{
          key: "only-pt",
          texts: %{"pt" => %{"title" => "Só português", "description" => "Descrição única"}}
        })
      ])

      {:ok, pt, _} = live(language(conn, "pt-BR"), ~p"/gallery")
      assert has_element?(pt, "#gallery-heading", "Galeria")
      assert Enum.sort(card_titles(pt)) == ["Escalas PT", "Só português"]
      assert has_element?(pt, "#gallery_plans [data-role=description]", "Descrição Escalas")

      {:ok, en, _} = live(language(conn, "en-US"), ~p"/gallery")
      assert has_element?(en, "#gallery-heading", "Gallery")
      assert Enum.sort(card_titles(en)) == ["Escalas EN", "Só português"]
      assert has_element?(en, "#gallery_plans [data-role=description]", "Description Escalas")
      assert has_element?(en, "#gallery_plans [data-role=description]", "Descrição única")
      refute has_element?(en, "#gallery_plans [data-role=description]", "Descrição Escalas")
    end

    test "the HTTP render and the connected view agree on the language", %{conn: conn} do
      load_plans!([bilingual("both", "Escalas")])

      html = conn |> language("en-US") |> get(~p"/gallery") |> html_response(200)
      assert html =~ "Escalas EN"
      refute html =~ "Escalas PT"

      {:ok, _view, connected} = conn |> language("en-US") |> live(~p"/gallery")
      assert connected =~ "Escalas EN"
    end

    test "a community card is identical in both languages", %{conn: conn} do
      publication = publication_fixture(author_scope("Ana Souza"), nil, %{"title" => "Da Ana"})
      id = publication.id

      {:ok, pt, _} = live(language(conn, "pt-BR"), ~p"/gallery")
      {:ok, en, _} = live(language(conn, "en-US"), ~p"/gallery")

      assert card_text(pt, id, "title") == "Da Ana"
      assert card_text(en, id, "title") == "Da Ana"
      assert card_text(pt, id, "author") =~ "Ana Souza"
      assert card_text(en, id, "author") =~ "Ana Souza"
    end

    test "a search matches the text shown in that language", %{conn: conn} do
      load_plans!([
        plan_input(%{
          key: "scales",
          texts: %{
            "pt" => %{"title" => "Escalas pentatônicas", "description" => "Descrição"},
            "en" => %{"title" => "Pentatonic scales", "description" => "Description"}
          }
        })
      ])

      {:ok, en, _} = live(language(conn, "en-US"), ~p"/gallery?q=pentatonic")
      assert card_titles(en) == ["Pentatonic scales"]

      {:ok, en, _} = live(language(conn, "en-US"), ~p"/gallery?q=pentat%C3%B4nicas")
      assert card_titles(en) == []

      {:ok, pt, _} = live(language(conn, "pt-BR"), ~p"/gallery?q=pentat%C3%B4nicas")
      assert card_titles(pt) == ["Escalas pentatônicas"]

      {:ok, pt, _} = live(language(conn, "pt-BR"), ~p"/gallery?q=scales")
      assert card_titles(pt) == []
    end

    test "the same filtered address gives the same filters in both languages", %{conn: conn} do
      load_plans!([
        plan_input(%{key: "a", level: "beginner", topics: ["chords"]}),
        plan_input(%{key: "b", level: "advanced", topics: ["chords"]})
      ])

      address = ~p"/gallery?level=beginner&topic=chords"

      for code <- ["pt-BR", "en-US"] do
        {:ok, view, _} = live(language(conn, code), address)

        assert has_element?(view, "#gallery-level-beginner[checked]")
        assert has_element?(view, "#gallery-topic-chords[checked]")
        assert has_element?(view, "#gallery-plan-link-a")
        refute has_element?(view, "#gallery-plan-link-b")
      end
    end
  end

  describe "privacy and search engines (FR-022, FR-023)" do
    defp usage_rows do
      {Repo.aggregate(Fretmonk.Metrics.UsageEvent, :count),
       Repo.aggregate(Fretmonk.Metrics.FeatureUse, :count), Repo.aggregate(Oban.Job, :count)}
    end

    test "every variant of the list carries the one list head and no robots tag (spec 061)",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "um", texts: texts("Plano um")})])
      origin = FretmonkWeb.Endpoint.url()

      for address <- [~p"/gallery", ~p"/gallery?level=beginner&q=um"] do
        conn = get(conn, address)
        html = html_response(conn, 200)
        head = html |> LazyHTML.from_document() |> LazyHTML.query("head")

        assert conn.assigns.seo == FretmonkWeb.PlanPages.list_head()

        assert head |> LazyHTML.query(~s(link[rel=canonical])) |> LazyHTML.attribute("href") ==
                 [origin <> "/gallery"]

        assert LazyHTML.query(head, ~s(link[rel=alternate])) |> Enum.empty?()
        assert LazyHTML.query(head, ~s(meta[name=robots])) |> Enum.empty?()
        refute head |> LazyHTML.to_html() =~ "Plano um"
      end
    end

    test "robots.txt does not mention the gallery, the sitemap lists only readable plans (spec 061)",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "listed", texts: texts("Plano listado")})])
      sitemap = conn |> get("/sitemap.xml") |> response(200)
      robots = conn |> get("/robots.txt") |> response(200)

      assert sitemap =~ "/pt-BR/gallery/plans/listed"
      refute sitemap =~ "/exercises/"
      refute robots =~ "gallery"
      refute robots =~ "Disallow"
    end

    test "a visit, a filter and show more write no event, feature use or job", %{conn: conn} do
      load_plans!(for n <- 1..25, do: plan_input(%{key: "p#{n}", level: "beginner"}))
      before = usage_rows()

      {:ok, view, _html} = live(conn, ~p"/gallery")
      view |> element("#gallery-show-more") |> render_click()

      view
      |> form("#gallery-filters", %{"q" => "p1", "level" => "beginner", "topic" => ""})
      |> render_change()

      assert_patch(view)
      render(view)

      assert usage_rows() == before
    end
  end
end
