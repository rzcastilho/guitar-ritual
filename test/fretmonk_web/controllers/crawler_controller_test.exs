defmodule FretmonkWeb.CrawlerControllerTest do
  use FretmonkWeb.ConnCase, async: true

  import Ecto.Query
  import Fretmonk.AccountsFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Gallery.ReadyPlan
  alias Fretmonk.Repo

  @origin FretmonkWeb.Endpoint.url()
  @fixed ["/", "/terms", "/privacy", "/pt-BR", "/pt-BR/terms", "/pt-BR/privacy", "/gallery"]

  defp locs(body), do: Regex.scan(~r{<loc>([^<]*)</loc>}, body) |> Enum.map(&List.last/1)

  describe "GET /robots.txt" do
    test "answers plain text that allows everything and points at the sitemap", %{conn: conn} do
      conn = get(conn, "/robots.txt")

      assert response(conn, 200) ==
               "User-agent: *\n\nSitemap: #{@origin}/sitemap.xml\n"

      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "text/plain"
      assert content_type =~ "charset=utf-8"
    end

    test "has one Sitemap line and no Disallow", %{conn: conn} do
      body = conn |> get("/robots.txt") |> response(200)

      assert length(Regex.scan(~r/^Sitemap:/m, body)) == 1
      refute body =~ "Disallow"
      refute body =~ "/sign-in"
      refute body =~ "/auth"
    end
  end

  describe "GET /sitemap.xml" do
    test "answers XML with the seven fixed addresses in order", %{conn: conn} do
      conn = get(conn, "/sitemap.xml")
      body = response(conn, 200)

      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/xml"
      assert content_type =~ "charset=utf-8"

      assert locs(body) ==
               Enum.map(@fixed, &(@origin <> &1))

      assert body =~ ~s(xmlns="http://www.sitemaps.org/schemas/sitemap/0.9")
      refute body =~ "lastmod"
      refute body =~ "changefreq"
      refute body =~ "priority"
    end
  end

  describe "GET /sitemap.xml with plans" do
    setup do
      template_fixture(%{key: "chromatic-1-2-3-4"})
      :ok
    end

    defp texts(languages) do
      Map.new(languages, fn language ->
        {language, %{"title" => "T #{language}", "description" => "D #{language}"}}
      end)
    end

    defp fixed_urls, do: Enum.map(@fixed, &(@origin <> &1))

    test "lists a bilingual team plan English first, then Portuguese", %{conn: conn} do
      load_plans!([plan_input(%{key: "bi", texts: texts(["pt", "en"])})])

      assert conn |> get("/sitemap.xml") |> response(200) |> locs() ==
               fixed_urls() ++
                 [@origin <> "/gallery/plans/bi", @origin <> "/pt-BR/gallery/plans/bi"]
    end

    test "lists a Portuguese-only plan only under /pt-BR", %{conn: conn} do
      load_plans!([plan_input(%{key: "solo", texts: texts(["pt"])})])

      assert conn |> get("/sitemap.xml") |> response(200) |> locs() ==
               fixed_urls() ++ [@origin <> "/pt-BR/gallery/plans/solo"]
    end

    test "orders team plans by key, then public publications by id", %{conn: conn} do
      load_plans!([
        plan_input(%{key: "b-plan", texts: texts(["pt"])}),
        plan_input(%{key: "a-plan", texts: texts(["pt", "en"])})
      ])

      author = scope_fixture(user_fixture())
      first = publication_fixture(author)
      second = publication_fixture(author)

      urls = conn |> get("/sitemap.xml") |> response(200) |> locs()

      assert urls ==
               fixed_urls() ++
                 [
                   @origin <> "/gallery/plans/a-plan",
                   @origin <> "/pt-BR/gallery/plans/a-plan",
                   @origin <> "/pt-BR/gallery/plans/b-plan"
                 ] ++
                 Enum.map(
                   Enum.sort([first.id, second.id]),
                   &(@origin <> "/gallery/publications/" <> &1)
                 )

      assert urls == Enum.uniq(urls)
    end

    test "has no lastmod, changefreq, priority, xhtml:link, query, exercise or filtered address",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "bi", texts: texts(["pt", "en"])})])
      publication_fixture(scope_fixture(user_fixture()))

      body = conn |> get("/sitemap.xml") |> response(200)

      for word <- ["lastmod", "changefreq", "priority", "xhtml:link"], do: refute(body =~ word)

      for url <- locs(body) do
        refute url =~ "?"
        refute url =~ "/exercises/"
      end

      assert String.starts_with?(body, ~s(<?xml version="1.0" encoding="UTF-8"?>))
      assert String.ends_with?(body, "</urlset>\n")
      assert length(Regex.scan(~r{<url><loc>[^<>&]+</loc></url>}, body)) == length(locs(body))
      assert length(Regex.scan(~r{<url>}, body)) == length(locs(body))
    end

    test "a load, an unlist and a restore show on the next request", %{conn: conn} do
      assert conn |> get("/sitemap.xml") |> response(200) |> locs() == fixed_urls()

      load_plans!([plan_input(%{key: "bi", texts: texts(["pt", "en"])})])
      assert length(conn |> get("/sitemap.xml") |> response(200) |> locs()) == 9

      Repo.update_all(from(p in ReadyPlan, where: p.team_key == "bi"), set: [listed: false])
      assert conn |> get("/sitemap.xml") |> response(200) |> locs() == fixed_urls()

      Repo.update_all(from(p in ReadyPlan, where: p.team_key == "bi"), set: [listed: true])
      assert length(conn |> get("/sitemap.xml") |> response(200) |> locs()) == 9
    end
  end

  describe "GET /sitemap.xml: a plan leaves when nobody may read it" do
    setup do
      template_fixture(%{key: "chromatic-1-2-3-4"})
      %{author: scope_fixture(user_fixture())}
    end

    defp publication_url(publication), do: @origin <> "/gallery/publications/" <> publication.id

    defp sitemap_locs(conn), do: conn |> get("/sitemap.xml") |> response(200) |> locs()

    defp narrow(publication) do
      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    test "a withdrawal by the author removes the entry on the next request", %{
      conn: conn,
      author: author
    } do
      publication = publication_fixture(author)
      assert publication_url(publication) in sitemap_locs(conn)

      assert {:ok, _} =
               Fretmonk.Publications.withdraw(
                 author,
                 Ecto.UUID.generate(),
                 publication.source_plan_id
               )

      refute publication_url(publication) in sitemap_locs(conn)
      assert sitemap_locs(conn) == fixed_urls()
    end

    test "a withdrawal by the team removes the entry on the next request", %{
      conn: conn,
      author: author
    } do
      publication = publication_fixture(author)
      assert publication_url(publication) in sitemap_locs(conn)

      {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()
      assert {:ok, _} = Fretmonk.Moderation.withdraw(identity, publication.id, %{})

      assert sitemap_locs(conn) == fixed_urls()
    end

    test "a signed-in-only publication is never listed, and is once its author makes it public",
         %{conn: conn, author: author} do
      publication = publication_fixture(author)
      narrow(publication)

      refute publication_url(publication) in sitemap_locs(conn)

      assert {:ok, _} =
               Fretmonk.Publications.make_public(
                 author,
                 Ecto.UUID.generate(),
                 publication.source_plan_id
               )

      assert publication_url(publication) in sitemap_locs(conn)
    end

    test "an erased author's publication is not listed", %{conn: conn} do
      erased_author = scope_fixture(user_fixture())
      publication = publication_fixture(erased_author)
      assert publication_url(publication) in sitemap_locs(conn)

      Fretmonk.Publications.erase_for_user!(erased_author.user.id)

      refute publication_url(publication) in sitemap_locs(conn)
    end

    test "unlisting a team plan removes both addresses and restoring adds them back", %{
      conn: conn
    } do
      load_plans!([plan_input(%{key: "bi", texts: texts(["pt", "en"])})])
      urls = [@origin <> "/gallery/plans/bi", @origin <> "/pt-BR/gallery/plans/bi"]

      assert urls -- sitemap_locs(conn) == []

      Repo.update_all(from(p in ReadyPlan, where: p.team_key == "bi"), set: [listed: false])
      assert Enum.all?(urls, &(&1 not in sitemap_locs(conn)))

      Repo.update_all(from(p in ReadyPlan, where: p.team_key == "bi"), set: [listed: true])
      assert urls -- sitemap_locs(conn) == []
    end

    test "the plan addresses are exactly the ones a visitor may read", %{
      conn: conn,
      author: author
    } do
      load_plans!([
        plan_input(%{key: "listed", texts: texts(["pt", "en"])}),
        plan_input(%{key: "hidden", texts: texts(["en"])})
      ])

      Repo.update_all(from(p in ReadyPlan, where: p.team_key == "hidden"), set: [listed: false])

      open = publication_fixture(author)
      signed_in = publication_fixture(author) |> tap(&narrow/1)

      by_author = publication_fixture(author)

      {:ok, _} =
        Fretmonk.Publications.withdraw(author, Ecto.UUID.generate(), by_author.source_plan_id)

      by_team = publication_fixture(author)
      {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()
      {:ok, _} = Fretmonk.Moderation.withdraw(identity, by_team.id, %{})

      listed = sitemap_locs(conn) -- fixed_urls()

      readable_publications =
        for publication <- [open, signed_in, by_author, by_team],
            Fretmonk.Gallery.access(nil, {:publication, publication.id}) == :readable,
            do: publication_url(publication)

      readable_team =
        for key <- ["listed", "hidden"],
            Fretmonk.Gallery.access(nil, {:team_plan, key}) == :readable,
            do: key

      assert readable_team == ["listed"]
      assert readable_publications == [publication_url(open)]

      assert Enum.sort(listed) ==
               Enum.sort(
                 [
                   @origin <> "/gallery/plans/listed",
                   @origin <> "/pt-BR/gallery/plans/listed"
                 ] ++ readable_publications
               )
    end
  end

  describe "signed in and any Accept header" do
    setup :register_and_sign_in

    test "both files answer the same as for a signed-out visitor", %{conn: conn} do
      anonymous = Phoenix.ConnTest.build_conn()

      for path <- ["/robots.txt", "/sitemap.xml"] do
        expected = anonymous |> get(path) |> response(200)

        assert conn
               |> Plug.Conn.put_req_header("accept", "text/html")
               |> get(path)
               |> response(200) ==
                 expected
      end
    end
  end
end
