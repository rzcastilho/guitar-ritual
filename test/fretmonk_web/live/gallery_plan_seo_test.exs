defmodule FretmonkWeb.GalleryPlanSeoTest do
  @moduledoc """
  The head of a readable plan page and its Portuguese-prefix address
  (specs/061-search-and-sharing/contracts/head-tags.md § 1).
  """
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query

  import Fretmonk.AccountsFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Repo

  @origin FretmonkWeb.Endpoint.url()

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})

    load_plans!([
      plan_input(%{
        key: "k",
        texts: %{
          "pt" => %{"title" => "Plano k", "description" => "Descrição do plano k"},
          "en" => %{"title" => "Plan k", "description" => "Description of plan k"}
        }
      }),
      plan_input(%{
        key: "p",
        texts: %{"pt" => %{"title" => "Plano p", "description" => "Só em português"}}
      })
    ])

    :ok
  end

  defp english(conn), do: put_req_header(conn, "accept-language", "en")
  defp portuguese(conn), do: put_req_header(conn, "accept-language", "pt-BR")

  defp document(conn), do: conn |> html_response(200) |> LazyHTML.from_document()

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp attr(doc, selector, name) do
    case doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name) do
      [value] -> value
      other -> flunk("expected one #{selector}, got #{inspect(other)}")
    end
  end

  defp title(doc),
    do: doc |> LazyHTML.query("title") |> LazyHTML.text() |> String.split() |> Enum.join(" ")

  defp alternates(doc) do
    doc
    |> LazyHTML.query("link[rel=alternate][hreflang]")
    |> Enum.map(fn node ->
      [hreflang] = LazyHTML.attribute(node, "hreflang")
      [href] = LazyHTML.attribute(node, "href")
      {hreflang, href}
    end)
  end

  defp og_locales(doc) do
    {count(doc, "meta[property='og:locale']"), count(doc, "meta[property='og:locale:alternate']")}
  end

  defp set_locale(user, locale) do
    user |> Ecto.Changeset.change(locale: locale) |> Repo.update!()
  end

  @bilingual_alternates [
    {"en", @origin <> "/gallery/plans/k"},
    {"pt-BR", @origin <> "/pt-BR/gallery/plans/k"},
    {"x-default", @origin <> "/gallery/plans/k"}
  ]

  describe "bilingual team plan" do
    test "English visitor on the existing address", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery/plans/k") |> document()

      assert attr(doc, "html", "lang") == "en-US"
      assert title(doc) == "Plan k · Fretmonk"
      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/gallery/plans/k"
      assert attr(doc, "meta[property='og:url']", "content") == @origin <> "/gallery/plans/k"
      assert alternates(doc) == @bilingual_alternates
      assert attr(doc, "meta[property='og:locale']", "content") == "en_US"
      assert attr(doc, "meta[property='og:locale:alternate']", "content") == "pt_BR"
      assert attr(doc, "meta[name=description]", "content") == "Description of plan k"
      assert attr(doc, "meta[property='og:title']", "content") == "Plan k · Fretmonk"
    end

    test "Portuguese visitor on the existing address canonicalizes to the Portuguese one",
         %{conn: conn} do
      doc = conn |> portuguese() |> get(~p"/gallery/plans/k") |> document()

      assert attr(doc, "html", "lang") == "pt-BR"
      assert title(doc) == "Plano k · Fretmonk"
      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/pt-BR/gallery/plans/k"
      assert alternates(doc) == @bilingual_alternates
      assert attr(doc, "meta[property='og:locale']", "content") == "pt_BR"
      assert attr(doc, "meta[property='og:locale:alternate']", "content") == "en_US"
    end

    test "Portuguese address, any accept-language", %{conn: conn} do
      for header <- [&english/1, &portuguese/1] do
        doc = conn |> header.() |> get("/pt-BR/gallery/plans/k") |> document()

        assert attr(doc, "html", "lang") == "pt-BR"
        assert title(doc) == "Plano k · Fretmonk"
        assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/pt-BR/gallery/plans/k"

        assert attr(doc, "meta[property='og:url']", "content") ==
                 @origin <> "/pt-BR/gallery/plans/k"

        assert alternates(doc) == @bilingual_alternates
        assert attr(doc, "meta[property='og:locale']", "content") == "pt_BR"
      end
    end

    test "signed in with a Portuguese account on the existing address" do
      user = user_fixture() |> set_locale("pt-BR")
      conn = build_conn() |> log_in_user(user)
      doc = conn |> get(~p"/gallery/plans/k") |> document()

      assert attr(doc, "html", "lang") == "pt-BR"
      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/pt-BR/gallery/plans/k"
      assert alternates(doc) == @bilingual_alternates
    end

    test "signed in with an English account on the Portuguese address: Portuguese, no redirect, account untouched" do
      user = user_fixture() |> set_locale("en-US")
      conn = build_conn() |> log_in_user(user) |> get("/pt-BR/gallery/plans/k")
      doc = document(conn)

      assert attr(doc, "html", "lang") == "pt-BR"
      assert title(doc) == "Plano k · Fretmonk"
      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/pt-BR/gallery/plans/k"
      assert Repo.reload!(user).locale == "en-US"
      refute get_session(conn, "locale") == "pt-BR"
    end

    test "a query, a fragment-like return_to or a foreign host never reach an address", %{
      conn: conn
    } do
      doc =
        conn
        |> english()
        |> Map.put(:host, "evil.example")
        |> get("/gallery/plans/k?level=beginner&q=x&return_to=/gallery")
        |> document()

      assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/gallery/plans/k"
      assert attr(doc, "meta[property='og:url']", "content") == @origin <> "/gallery/plans/k"

      for {_hreflang, href} <- alternates(doc) do
        assert String.starts_with?(href, @origin <> "/")
        refute href =~ "?"
      end

      refute inspect(doc) =~ "evil.example"
    end

    test "exactly one title, canonical and og tag", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery/plans/k") |> document()

      assert count(doc, "title") == 1
      assert count(doc, "link[rel=canonical]") == 1
      assert count(doc, "meta[name=description]") == 1
      assert count(doc, "meta[property='og:title']") == 1
      assert count(doc, "meta[property='og:url']") == 1
      assert count(doc, "link[rel=alternate][hreflang]") == 3
    end
  end

  describe "Portuguese-only team plan" do
    test "either address: Portuguese canonical, no alternates, one locale", %{conn: conn} do
      for path <- ["/gallery/plans/p", "/pt-BR/gallery/plans/p"] do
        doc = conn |> english() |> get(path) |> document()

        assert title(doc) == "Plano p · Fretmonk"
        assert attr(doc, "link[rel=canonical]", "href") == @origin <> "/pt-BR/gallery/plans/p"
        assert alternates(doc) == []
        assert og_locales(doc) == {1, 0}
        assert attr(doc, "meta[property='og:locale']", "content") == "pt_BR"
        assert attr(doc, "meta[name=description]", "content") == "Só em português"
      end
    end

    test "the English page keeps its English chrome and a Portuguese head", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery/plans/p") |> document()

      assert attr(doc, "html", "lang") == "en-US"
      assert attr(doc, "meta[property='og:locale']", "content") == "pt_BR"
    end
  end

  describe "community plan" do
    test "has one address, no alternates and no locale", %{conn: conn} do
      publication = publication_fixture(scope_fixture(user_fixture()))

      for header <- [&english/1, &portuguese/1] do
        doc = conn |> header.() |> get(~p"/gallery/publications/#{publication.id}") |> document()
        url = @origin <> "/gallery/publications/" <> publication.id

        assert attr(doc, "link[rel=canonical]", "href") == url
        assert attr(doc, "meta[property='og:url']", "content") == url
        assert alternates(doc) == []
        assert og_locales(doc) == {0, 0}
        assert count(doc, "meta[name=description]") == 1
      end
    end

    test "has no Portuguese-prefix twin", %{conn: conn} do
      publication = publication_fixture(scope_fixture(user_fixture()))
      conn = get(conn, "/pt-BR/gallery/publications/#{publication.id}")

      assert conn.status == 404
    end
  end

  describe "title and description edge cases" do
    test "a blank title leaves the product name alone" do
      plan = %{
        kind: :community,
        id: "00000000-0000-0000-0000-000000000000",
        title: " \n ",
        description: "",
        level: "beginner",
        study_days: 3,
        weekly_minutes: 90
      }

      assert FretmonkWeb.PlanPages.plan_title(plan) == ""
      assert FretmonkWeb.PlanPages.head(plan, "en-US").title == "Fretmonk"
    end

    test "line breaks in a title collapse to one space" do
      plan = %{
        kind: :community,
        id: "00000000-0000-0000-0000-000000000000",
        title: "Two\n  lines",
        description: "Text",
        level: "beginner",
        study_days: 3,
        weekly_minutes: 90
      }

      assert FretmonkWeb.PlanPages.head(plan, "en-US").title == "Two lines · Fretmonk"
    end

    test "no description falls back to the level and load sentence", %{conn: conn} do
      load_plans!([
        plan_input(%{
          key: "bare",
          level: "advanced",
          texts: %{
            "pt" => %{"title" => "Sem descrição", "description" => ""},
            "en" => %{"title" => "No description", "description" => ""}
          }
        })
      ])

      en = conn |> english() |> get(~p"/gallery/plans/bare") |> document()
      pt = conn |> get("/pt-BR/gallery/plans/bare") |> document()

      assert attr(en, "meta[name=description]", "content") =~ "guitar practice plan"
      assert attr(pt, "meta[name=description]", "content") =~ "Plano de estudo de guitarra"
    end

    test "a blank English description does not borrow the Portuguese one", %{conn: conn} do
      load_plans!([
        plan_input(%{
          key: "half",
          texts: %{
            "pt" => %{"title" => "Meio", "description" => "Descrição em português"},
            "en" => %{"title" => "Half", "description" => ""}
          }
        })
      ])

      doc = conn |> english() |> get(~p"/gallery/plans/half") |> document()

      description = attr(doc, "meta[name=description]", "content")
      refute description =~ "português"
      assert description =~ "guitar practice plan"
    end
  end

  describe "links stay under the prefix" do
    test "exercise links and the sign-in return of a /pt-BR page", %{conn: conn} do
      doc = conn |> get("/pt-BR/gallery/plans/k") |> document()

      hrefs = doc |> LazyHTML.query("a") |> LazyHTML.attribute("href")

      assert Enum.any?(hrefs, &String.starts_with?(&1, "/pt-BR/gallery/plans/k/exercises/"))
      refute Enum.any?(hrefs, &String.starts_with?(&1, "/gallery/plans/k/exercises/"))

      sign_in = Enum.find(hrefs, &String.starts_with?(&1, "/sign-in?"))
      assert sign_in
      assert URI.decode_query(URI.parse(sign_in).query)["return_to"] == "/pt-BR/gallery/plans/k"
    end

    test "ReturnTo accepts the prefixed plan paths" do
      for path <- [
            "/pt-BR/gallery/plans/k",
            "/pt-BR/gallery/plans/k?level=beginner",
            "/pt-BR/gallery/plans/k/exercises/chromatic-1-2-3-4"
          ] do
        assert FretmonkWeb.ReturnTo.sanitize(path) == path
      end
    end
  end

  describe "addresses that are not a readable plan carry nothing of the plan" do
    @secret_title "Zebra Secret Title"
    @secret_description "Quokka private description"
    @secret_author "Ocelot Author"

    setup do
      author = user_fixture(%{name: @secret_author}) |> scope_fixture()

      params = %{"title" => @secret_title, "description" => @secret_description}
      %{author: author, params: params}
    end

    defp ref_of(publication), do: hd(publication.content["exercises"])["ref"]

    defp narrow(publication) do
      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    defp assert_bare(conn, status, noindex?) do
      html = html_response(conn, status)
      doc = LazyHTML.from_document(html)

      assert count(doc, "meta[name=description]") == 0
      assert count(doc, "link[rel=canonical]") == 0
      assert count(doc, "link[rel=alternate]") == 0
      assert count(doc, "meta[property^='og:']") == 0
      assert count(doc, "meta[name^='twitter:']") == 0
      assert count(doc, "title") == 1
      refute title(doc) =~ @secret_title

      for secret <- [@secret_title, @secret_description, @secret_author] do
        refute html =~ secret
      end

      if noindex?,
        do: assert(get_resp_header(conn, "x-robots-tag") == ["noindex"]),
        else: assert(get_resp_header(conn, "x-robots-tag") == [])

      doc
    end

    test "unknown, malformed and unlisted keys", %{conn: conn} do
      load_plans!([plan_input(%{key: "gone", texts: %{"en" => %{"title" => @secret_title}}})])

      Repo.update_all(from(p in Fretmonk.Gallery.ReadyPlan, where: p.team_key == "gone"),
        set: [listed: false]
      )

      for path <- [
            "/gallery/plans/nope",
            "/gallery/plans/Not%20A%20Key",
            "/gallery/plans/gone",
            "/pt-BR/gallery/plans/nope",
            "/pt-BR/gallery/plans/gone"
          ] do
        conn |> get(path) |> assert_bare(404, true)
      end
    end

    test "unknown and malformed publication ids", %{conn: conn} do
      for path <- [
            "/gallery/publications/#{Ecto.UUID.generate()}",
            "/gallery/publications/not-a-uuid"
          ] do
        conn |> get(path) |> assert_bare(404, true)
      end
    end

    test "withdrawn by the author, withdrawn by the team and erased publications", %{
      conn: conn,
      author: author,
      params: params
    } do
      by_author = publication_fixture(author, nil, params)

      {:ok, _} =
        Fretmonk.Publications.withdraw(author, Ecto.UUID.generate(), by_author.source_plan_id)

      by_team = publication_fixture(author, nil, params)
      {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()
      {:ok, _} = Fretmonk.Moderation.withdraw(identity, by_team.id, %{})

      erased_author = user_fixture(%{name: @secret_author}) |> scope_fixture()
      erased = publication_fixture(erased_author, nil, params)
      Fretmonk.Publications.erase_for_user!(erased_author.user.id)

      for publication <- [by_author, by_team, erased] do
        conn |> get("/gallery/publications/#{publication.id}") |> assert_bare(404, true)
      end
    end

    test "a signed-in-only publication without a session", %{
      conn: conn,
      author: author,
      params: params
    } do
      publication = publication_fixture(author, nil, params)
      narrow(publication)

      conn |> get("/gallery/publications/#{publication.id}") |> assert_bare(200, true)
    end

    test "a signed-in-only publication is readable, with a head, for a signed-in reader", %{
      author: author,
      params: params
    } do
      publication = publication_fixture(author, nil, params)
      narrow(publication)

      conn = build_conn() |> log_in_user(user_fixture())
      doc = conn |> get("/gallery/publications/#{publication.id}") |> document()

      assert title(doc) == @secret_title <> " · Fretmonk"
    end

    test "the 429 answer", %{conn: conn} do
      load_plans!([plan_input(%{key: "busy", texts: %{"en" => %{"title" => @secret_title}}})])
      for _ <- 1..60, do: FretmonkWeb.PublicPlanLimiter.hit(conn.remote_ip)

      conn |> get("/gallery/plans/busy") |> assert_bare(429, true)
      conn |> get("/pt-BR/gallery/plans/busy") |> assert_bare(429, true)

      :ok = FretmonkWeb.PublicPlanLimiter.reset()
    end

    test "every exercise address, readable or not", %{conn: conn, author: author, params: params} do
      load_plans!([plan_input(%{key: "k2", texts: %{"en" => %{"title" => @secret_title}}})])

      publication = publication_fixture(author, nil, params)

      paths = [
        "/gallery/plans/k2/exercises/chromatic-1-2-3-4",
        "/pt-BR/gallery/plans/k2/exercises/chromatic-1-2-3-4",
        "/gallery/plans/nope/exercises/chromatic-1-2-3-4",
        "/gallery/publications/#{publication.id}/exercises/#{ref_of(publication)}",
        "/gallery/publications/#{publication.id}/exercises/unknown-ref"
      ]

      for path <- paths do
        conn = get(conn, path)
        html = html_response(conn, conn.status)
        doc = LazyHTML.from_document(html)

        assert count(doc, "meta[name=description]") == 0
        assert count(doc, "link[rel=canonical]") == 0
        assert count(doc, "link[rel=alternate]") == 0
        assert count(doc, "meta[property^='og:']") == 0
        assert count(doc, "meta[name^='twitter:']") == 0
        refute title(doc) =~ @secret_title
        refute html =~ @secret_description
        refute html =~ @secret_author
      end
    end

    test "the exercise address of an unavailable plan answers 404 with noindex", %{conn: conn} do
      conn
      |> get("/gallery/plans/nope/exercises/chromatic-1-2-3-4")
      |> assert_bare(404, true)
    end

    test "the Portuguese prefix has no publication route", %{conn: conn, author: author} do
      publication = publication_fixture(author)
      conn = get(conn, "/pt-BR/gallery/publications/#{publication.id}")

      assert conn.status == 404
      refute html_response(conn, 404) =~ "og:title"
    end
  end

  describe "chat preview" do
    defp preview(doc) do
      %{
        og: attr(doc, "meta[property='og:description']", "content"),
        twitter: attr(doc, "meta[name='twitter:description']", "content"),
        title: attr(doc, "meta[property='og:title']", "content"),
        image: attr(doc, "meta[property='og:image']", "content"),
        image_alt: attr(doc, "meta[property='og:image:alt']", "content")
      }
    end

    defp k_facts(language) do
      {:ok, plan} = Fretmonk.Gallery.get_plan(nil, "k", "en")
      FretmonkWeb.PlanPages.facts_line(plan.level, plan.study_days, plan.weekly_minutes, language)
    end

    defp head_html(conn) do
      html = html_response(conn, 200)
      [head] = Regex.run(~r/<head.*?<\/head>/s, html)
      Regex.replace(~r/<meta name="csrf-token"[^>]*>/, head, "")
    end

    test "the description is the facts line, in English on the existing address", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery/plans/k") |> document()
      line = k_facts("en-US")

      assert %{og: ^line, twitter: ^line} = preview(doc)
      assert line =~ "·"
      # the page description stays the plan's own text
      assert attr(doc, "meta[name=description]", "content") == "Description of plan k"
    end

    test "the description is the facts line in Portuguese on /pt-BR", %{conn: conn} do
      doc = conn |> english() |> get("/pt-BR/gallery/plans/k") |> document()
      %{og: og, twitter: twitter} = preview(doc)

      assert og == twitter
      refute og =~ "Description of plan k"
      refute og =~ "Descrição do plano k"
      assert og =~ " · "
      assert og == k_facts("pt-BR")
      assert k_facts("pt-BR") != k_facts("en-US")
    end

    test "the image is spec 055's, with its alt", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery/plans/k") |> document()
      %{image: image, image_alt: alt} = preview(doc)

      assert image == @origin <> "/images/og-image.png"
      assert alt != ""
      assert attr(doc, "meta[name='twitter:image']", "content") == image
    end

    test "a community plan previews its facts line too" do
      author = user_fixture(%{name: "Ocelot Author"}) |> scope_fixture()

      publication =
        publication_fixture(author, nil, %{"description" => "Quokka private description"})

      html =
        build_conn() |> get(~p"/gallery/publications/#{publication.id}") |> html_response(200)

      doc = LazyHTML.from_document(html)
      %{og: og} = preview(doc)

      assert og =~ " · "
      refute og =~ "Quokka"
      refute og =~ "Ocelot"
    end

    test "no author, topic, description or exercise text is in a preview tag", %{conn: conn} do
      doc = conn |> english() |> get(~p"/gallery/plans/k") |> document()

      tags =
        doc
        |> LazyHTML.query("meta[property^='og:'], meta[name^='twitter:']")
        |> LazyHTML.attribute("content")

      assert tags != []

      for tag <- tags do
        refute tag =~ "Description of plan k"
        refute tag =~ "Descrição do plano k"
      end
    end

    test "the head is the same for a visitor, a Free user and a Pro user" do
      free =
        user_fixture() |> Ecto.Changeset.change(tier: :free, locale: "en-US") |> Repo.update!()

      pro = user_fixture() |> Ecto.Changeset.change(tier: :pro, locale: "en-US") |> Repo.update!()

      visitor_head = build_conn() |> english() |> get(~p"/gallery/plans/k") |> head_html()

      free_head =
        build_conn() |> english() |> log_in_user(free) |> get(~p"/gallery/plans/k") |> head_html()

      pro_head =
        build_conn() |> english() |> log_in_user(pro) |> get(~p"/gallery/plans/k") |> head_html()

      assert visitor_head == free_head
      assert visitor_head == pro_head
    end

    test "markup in the title and description is escaped text", %{conn: conn} do
      title = ~s(<b>x</b> "q" & 'a' >)
      description = "<script>alert(1)</script>"

      load_plans!([
        plan_input(%{
          key: "hostile",
          texts: %{
            "pt" => %{"title" => title, "description" => description},
            "en" => %{"title" => title, "description" => description}
          }
        })
      ])

      html = conn |> english() |> get(~p"/gallery/plans/hostile") |> html_response(200)
      doc = LazyHTML.from_document(html)
      [head] = Regex.run(~r/<head.*?<\/head>/s, html)

      assert count(doc, "head b") == 0
      refute head =~ "<script>alert(1)</script>"
      assert attr(doc, "meta[name=description]", "content") == description
      assert attr(doc, "meta[property='og:title']", "content") == title <> " · Fretmonk"
    end

    test "every site map address is plain, escaped text inside its <loc>", %{conn: conn} do
      body = conn |> get("/sitemap.xml") |> response(200)
      locs = Regex.scan(~r{<loc>(.*?)</loc>}s, body, capture: :all_but_first) |> List.flatten()

      assert Enum.any?(locs, &String.ends_with?(&1, "/gallery/plans/k"))

      for loc <- locs do
        refute loc =~ ~r/[<>"\s]|&(?!amp;|lt;|gt;)/
      end

      assert length(Regex.scan(~r{<url>}, body)) == length(locs)
      assert length(Regex.scan(~r{</url>}, body)) == length(locs)
    end
  end

  describe "Share action" do
    @share_title ~s(Zebra "plan" & <i>friends</i>)

    setup do
      load_plans!([
        plan_input(%{
          key: "shared",
          texts: %{
            "pt" => %{"title" => "Plano compartilhado"},
            "en" => %{"title" => @share_title}
          }
        })
      ])

      :ok
    end

    defp share_absent?(html) do
      doc = LazyHTML.from_document(html)
      count(doc, "#plan-share") == 0 and count(doc, "#plan-share-button") == 0
    end

    test "a visitor gets the button with the preferred address and the title as written", %{
      conn: conn
    } do
      doc = conn |> english() |> get(~p"/gallery/plans/shared") |> document()

      assert attr(doc, "#plan-share", "data-url") == @origin <> "/gallery/plans/shared"
      assert attr(doc, "#plan-share", "data-title") == @share_title
      assert attr(doc, "#plan-share", "phx-hook") != nil
      assert count(doc, "#plan-share-button") == 1
      assert count(doc, "#plan-share-status[role=status]") == 1
      assert count(doc, "#plan-share-fallback[hidden] #plan-share-url[readonly]") == 1
      assert attr(doc, "#plan-share-url", "value") == @origin <> "/gallery/plans/shared"
    end

    test "the address is the one of the language shown, on /pt-BR too", %{conn: conn} do
      doc = conn |> get(~p"/pt-BR/gallery/plans/shared") |> document()

      assert attr(doc, "#plan-share", "data-url") == @origin <> "/pt-BR/gallery/plans/shared"
      assert attr(doc, "#plan-share", "data-title") == "Plano compartilhado"
    end

    test "a signed-in reader gets the same button", %{conn: conn} do
      conn = conn |> english() |> log_in_user(user_fixture(%{locale: "en-US"}))
      doc = conn |> get(~p"/gallery/plans/shared") |> document()

      assert attr(doc, "#plan-share", "data-url") == @origin <> "/gallery/plans/shared"
      assert attr(doc, "#plan-share", "data-title") == @share_title
    end

    test "the address carries no query, return_to or filter", %{conn: conn} do
      path = "/gallery/plans/shared?level=beginner&topic=scales&return_to=%2Fpractice&q=zebra"
      doc = conn |> english() |> get(path) |> document()

      url = attr(doc, "#plan-share", "data-url")
      assert url == @origin <> "/gallery/plans/shared"
      refute url =~ "?"
      refute url =~ "return_to"
    end

    test "a community plan is shared by its publication address", %{conn: conn} do
      author = user_fixture() |> scope_fixture()
      publication = publication_fixture(author, nil, %{"title" => "Quokka plan"})

      doc = conn |> get("/gallery/publications/#{publication.id}") |> document()

      assert attr(doc, "#plan-share", "data-url") ==
               @origin <> "/gallery/publications/#{publication.id}"

      assert attr(doc, "#plan-share", "data-title") == "Quokka plan"
    end

    test "no button on an unavailable plan, a sign-in page, a 429 or an exercise page", %{
      conn: conn
    } do
      assert conn |> get("/gallery/plans/nope") |> html_response(404) |> share_absent?()

      author = user_fixture() |> scope_fixture()
      publication = publication_fixture(author, nil, %{"title" => "Narrowed"})

      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )

      assert conn
             |> get("/gallery/publications/#{publication.id}")
             |> html_response(200)
             |> share_absent?()

      assert conn
             |> get("/gallery/plans/shared/exercises/chromatic-1-2-3-4")
             |> html_response(200)
             |> share_absent?()

      for _ <- 1..60, do: FretmonkWeb.PublicPlanLimiter.hit(conn.remote_ip)
      assert conn |> get("/gallery/plans/shared") |> html_response(429) |> share_absent?()
      :ok = FretmonkWeb.PublicPlanLimiter.reset()
    end
  end
end
