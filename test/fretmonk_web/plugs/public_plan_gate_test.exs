defmodule FretmonkWeb.Plugs.PublicPlanGateTest do
  @moduledoc """
  What the four plan addresses answer to a visitor and to a signed-in reader (spec 059, US4):
  status, caching and robots headers, and that a not-public plan puts nothing of itself in the
  response.
  """
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  alias Fretmonk.{Moderation, ModerationFixtures, Publications, Repo}
  alias Fretmonk.Gallery.ReadyPlan
  alias Fretmonk.Publications.Publication

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    load_plans!([plan_input(%{key: "week"})])
    author = Fretmonk.AccountsFixtures.user_fixture()
    %{author_scope: scope_fixture(author), author: author}
  end

  defp narrow(publication) do
    Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
      set: [reach: :signed_in, made_public_at: nil]
    )
  end

  defp ref_of(publication), do: hd(publication.content["exercises"])["ref"]

  defp indexable?(conn), do: get_resp_header(conn, "x-robots-tag") == []

  describe "a signed-in-only publication" do
    setup %{author_scope: scope} do
      publication = publication_fixture(scope, nil, %{"title" => "Secret Riffs Week"})
      narrow(publication)
      %{publication: publication}
    end

    test "asks a visitor to sign in and holds nothing of the plan", %{
      conn: conn,
      publication: publication,
      author: author
    } do
      for path <- [
            ~p"/gallery/publications/#{publication.id}",
            ~p"/gallery/publications/#{publication.id}/exercises/#{ref_of(publication)}"
          ] do
        conn = get(conn, path)
        html = html_response(conn, 200)

        assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
        assert get_resp_header(conn, "cache-control") == ["no-store, private"]

        document = LazyHTML.from_fragment(html)
        assert document |> LazyHTML.query("#plan-sign-in-required") |> Enum.count() == 1

        assert document
               |> LazyHTML.query("#plan-sign-in-required-action[href^='/sign-in?return_to=']")
               |> Enum.count() == 1

        refute html =~ "Secret Riffs Week"
        refute html =~ author.email
        refute html =~ to_string(author.name)
        refute document |> LazyHTML.query("#gallery-plan, #gallery-exercise") |> Enum.any?()
      end
    end

    test "reads as today for a signed-in user", %{conn: conn, publication: publication} do
      %{conn: conn} = register_and_sign_in(%{conn: conn})
      conn = get(conn, ~p"/gallery/publications/#{publication.id}")

      assert html_response(conn, 200) =~ "Secret Riffs Week"
      assert indexable?(conn)
    end
  end

  describe "a plan that cannot be read" do
    setup %{author_scope: scope} do
      by_author = publication_fixture(scope)
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), by_author.source_plan_id)

      by_team = publication_fixture(scope)
      {identity, _token} = ModerationFixtures.team_identity_fixture()
      {:ok, _} = Moderation.withdraw(identity, by_team.id, %{})

      load_plans!([plan_input(%{key: "gone"})])
      Repo.update_all(from(p in ReadyPlan, where: p.team_key == "gone"), set: [listed: false])

      erased_author = Fretmonk.AccountsFixtures.user_fixture()
      erased = publication_fixture(scope_fixture(erased_author))
      Publications.erase_for_user!(erased_author.id)

      paths =
        [
          ~p"/gallery/publications/#{by_author.id}",
          ~p"/gallery/publications/#{by_author.id}/exercises/#{ref_of(by_author)}",
          ~p"/gallery/publications/#{by_team.id}",
          ~p"/gallery/publications/#{erased.id}",
          ~p"/gallery/publications/#{Ecto.UUID.generate()}",
          ~p"/gallery/publications/not-an-id",
          ~p"/gallery/plans/gone",
          ~p"/gallery/plans/gone/exercises/chromatic-1-2-3-4",
          ~p"/gallery/plans/unknown-key",
          ~p"/gallery/plans/week/exercises/not-in-the-plan"
        ]

      %{paths: paths}
    end

    test "is the same 404 page for every cause and every reader", %{conn: conn, paths: paths} do
      %{conn: signed_in} = register_and_sign_in(%{conn: conn})

      for reader <- [conn, signed_in], path <- paths do
        response = get(reader, path)
        document = response |> html_response(404) |> LazyHTML.from_fragment()

        assert get_resp_header(response, "x-robots-tag") == ["noindex"], path
        assert get_resp_header(response, "cache-control") == ["no-store, private"], path
        assert document |> LazyHTML.query("#gallery-unavailable") |> Enum.count() == 1, path
        assert document |> LazyHTML.query("#gallery-plan, #gallery-exercise") |> Enum.empty?()
      end
    end

    test "a team withdrawal that is restored keeps the reach", %{author_scope: scope} do
      publication = publication_fixture(scope)
      {identity, _token} = ModerationFixtures.team_identity_fixture()
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      {:ok, _} = Moderation.restore(identity, publication.id, %{})

      assert Repo.get!(Publication, publication.id).reach == :public
      narrow(publication)
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      {:ok, _} = Moderation.restore(identity, publication.id, %{})

      assert Repo.get!(Publication, publication.id).reach == :signed_in
    end
  end

  describe "a readable plan" do
    test "carries no indexing header and is in the sitemap (spec 061)", %{
      conn: conn,
      author_scope: scope
    } do
      publication = publication_fixture(scope)

      for path <- [~p"/gallery/plans/week", ~p"/gallery/publications/#{publication.id}"] do
        conn = get(conn, path)
        assert html_response(conn, 200)
        assert indexable?(conn)
        refute html_response(conn, 200) =~ ~s(name="robots")
      end

      sitemap = conn |> get(~p"/sitemap.xml") |> response(200)
      assert sitemap =~ "/gallery/plans/week"
      assert sitemap =~ "/gallery/publications/#{publication.id}"
    end
  end

  describe "the rate limit (US6)" do
    alias FretmonkWeb.PublicPlanLimiter

    defp fill(conn, times), do: for(_ <- 1..times, do: PublicPlanLimiter.hit(conn.remote_ip))

    defp language(conn, code), do: put_req_header(conn, "accept-language", code)

    test "serves 60 openings, then answers 429 with the retry hint and no plan content", %{
      conn: conn
    } do
      for _ <- 1..60 do
        assert conn |> get(~p"/gallery/plans/week") |> html_response(200) =~ "gallery-plan"
      end

      limited = get(conn, ~p"/gallery/plans/week")
      html = html_response(limited, 429)

      assert [retry_after] = get_resp_header(limited, "retry-after")
      assert String.to_integer(retry_after) in 1..60
      assert get_resp_header(limited, "cache-control") == ["no-store, private"]
      assert get_resp_header(limited, "x-robots-tag") == ["noindex"]

      document = LazyHTML.from_fragment(html)
      assert document |> LazyHTML.query("#plan-rate-limited") |> Enum.count() == 1
      assert document |> LazyHTML.query("#gallery-plan, #gallery-week") |> Enum.count() == 0
    end

    test "the page speaks the request language", %{conn: conn} do
      fill(conn, 60)

      assert conn |> language("en-US") |> get(~p"/gallery/plans/week") |> html_response(429) =~
               "Too many requests"

      assert conn |> language("pt-BR") |> get(~p"/gallery/plans/week") |> html_response(429) =~
               "Muitas requisições"
    end

    test "all four plan addresses count against the same address", %{conn: conn} do
      publication = publication_fixture(scope_fixture(Fretmonk.AccountsFixtures.user_fixture()))
      fill(conn, 60)

      for path <- [
            ~p"/gallery/plans/week",
            ~p"/gallery/plans/week/exercises/chromatic-1-2-3-4",
            ~p"/gallery/publications/#{publication.id}",
            ~p"/gallery/publications/#{publication.id}/exercises/#{ref_of(publication)}"
          ] do
        assert conn |> get(path) |> html_response(429) =~ "plan-rate-limited"
      end
    end

    test "another address reads at the same time", %{conn: conn} do
      fill(conn, 60)
      assert html_response(get(conn, ~p"/gallery/plans/week"), 429)

      other = %{conn | remote_ip: FretmonkWeb.ConnCase.unique_remote_ip()}
      assert html_response(get(other, ~p"/gallery/plans/week"), 200)
    end

    test "a signed-in reader is limited by address too", %{conn: conn} do
      %{conn: signed_in} = register_and_sign_in(%{conn: conn})
      fill(signed_in, 60)

      assert html_response(get(signed_in, ~p"/gallery/plans/week"), 429) =~ "plan-rate-limited"
    end

    test "the address reads again once the window has room", %{conn: conn} do
      fill(conn, 60)
      assert html_response(get(conn, ~p"/gallery/plans/week"), 429)

      :ok = PublicPlanLimiter.reset()
      assert html_response(get(conn, ~p"/gallery/plans/week"), 200)
    end

    test "the sign-in page and the gallery list never count", %{conn: conn} do
      fill(conn, 59)

      for _ <- 1..5 do
        get(conn, ~p"/sign-in")
        get(conn, ~p"/gallery")
        get(conn, ~p"/")
      end

      assert html_response(get(conn, ~p"/gallery/plans/week"), 200)
    end
  end
end
