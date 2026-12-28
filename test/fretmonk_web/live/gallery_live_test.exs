defmodule FretmonkWeb.GalleryLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    :ok
  end

  defp title(title), do: %{"pt" => %{"title" => title, "description" => "Sobre #{title}"}}

  defp card_titles(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#gallery_plans [data-role=title]")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  describe "signed in chrome and marks (spec 060)" do
    setup :register_and_sign_in

    test "the list keeps both reaches, the Yours tag and the frame, with no visitor chrome",
         %{conn: conn, user: user} do
      load_plans!([plan_input(%{key: "equipe", texts: title("Do time")})])
      publication = publication_fixture(Fretmonk.ExercisesFixtures.scope_fixture(user))

      {:ok, view, _} = live(conn, ~p"/gallery")

      assert has_element?(view, "#gallery_plans-#{publication.id} [data-own]")
      assert has_element?(view, "#gallery-plan-link-equipe[href^='/gallery/plans/equipe']")
      assert has_element?(view, "#gallery-heading")
      refute has_element?(view, "#visitor-sign-in")
      refute has_element?(view, "#visitor-start-free")
    end
  end

  describe "signed in" do
    setup :register_and_sign_in

    test "lists cards with their fields, newest first", %{conn: conn} do
      load_plans!([
        plan_input(%{
          key: "older",
          level: "intermediate",
          topics: ["scales", "rhythm"],
          texts: title("Mais antigo")
        })
      ])

      load_plans!([plan_input(%{key: "newer", texts: title("Mais novo")})])

      {:ok, view, _} = live(conn, ~p"/gallery")

      assert has_element?(view, "#gallery-heading", "Galeria")
      assert has_element?(view, "#gallery-header p#gallery-intro")
      assert has_element?(view, "#gallery-team")
      assert has_element?(view, "#gallery-count")
      assert card_titles(view) == ["Mais novo", "Mais antigo"]
      refute has_element?(view, "#gallery-show-more")
      refute has_element?(view, "#gallery-empty")

      [id | _] =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#gallery_plans > li")
        |> Enum.flat_map(&LazyHTML.attribute(&1, "id"))

      for role <- ~w(title author level topics totals) do
        assert has_element?(view, "##{id} [data-role=#{role}]")
      end

      assert has_element?(view, "#gallery-plan-link-older[href^='/gallery/plans/older']")
    end

    test "shows the first 20 and appends the rest on show more", %{conn: conn} do
      load_plans!(for n <- 1..25, do: plan_input(%{key: "plan-#{n}"}))

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert length(card_titles(view)) == 20
      assert has_element?(view, "#gallery-show-more")

      view |> element("#gallery-show-more") |> render_click()

      assert length(card_titles(view)) == 25
      refute has_element?(view, "#gallery-show-more")
    end

    test "shows the no-plans-yet state when nothing is published", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/gallery")

      assert has_element?(view, "section#gallery-empty.empty-state h2")
      assert has_element?(view, "#gallery-empty .hero-squares-2x2")

      assert has_element?(
               view,
               "#gallery-empty a#gallery-empty-back.outline-button[href='/plan']"
             )

      refute has_element?(view, "#gallery_plans > li")
      refute has_element?(view, "#gallery-no-results")
    end

    test "a filter with no match is not the empty state, and can be cleared", %{conn: conn} do
      load_plans!([plan_input(%{level: "beginner", texts: title("Iniciante")})])

      {:ok, view, _} = live(conn, ~p"/gallery?level=advanced")
      assert has_element?(view, "#gallery-no-results")
      refute has_element?(view, "#gallery-empty")

      view |> element("#gallery-clear-filters") |> render_click()
      assert_patch(view, ~p"/gallery")
      assert card_titles(view) == ["Iniciante"]
    end

    test "filtering patches the address and restores from it", %{conn: conn} do
      load_plans!([
        plan_input(%{key: "a", level: "beginner", texts: title("Alfa")}),
        plan_input(%{key: "b", level: "advanced", texts: title("Beta")})
      ])

      {:ok, view, _} = live(conn, ~p"/gallery")

      view |> form("#gallery-filters", %{"level" => "advanced"}) |> render_change()
      assert_patch(view, ~p"/gallery?level=advanced")
      assert card_titles(view) == ["Beta"]

      {:ok, reloaded, _} = live(conn, ~p"/gallery?level=advanced")
      assert card_titles(reloaded) == ["Beta"]
    end

    test "the filter controls are present and the search text is restored from the address",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "a", texts: title("Pentatônica")})])

      {:ok, view, _} = live(conn, ~p"/gallery?q=penta&level=beginner&topic=technique")

      assert has_element?(view, "#gallery-filters")
      assert has_element?(view, "#gallery-q[value=penta]")
      assert has_element?(view, "#gallery-level-beginner[checked]")
      assert has_element?(view, "#gallery-topic-technique[checked]")
      assert card_titles(view) == ["Pentatônica"]
    end

    test "typing patches the address, narrows the list and updates the count", %{conn: conn} do
      load_plans!([
        plan_input(%{key: "a", texts: title("Pentatônica")}),
        plan_input(%{key: "b", texts: title("Ritmo")})
      ])

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert card_titles(view) |> length() == 2

      view |> form("#gallery-filters", %{"q" => "penta"}) |> render_change()
      assert_patch(view, ~p"/gallery?q=penta")
      assert card_titles(view) == ["Pentatônica"]
      assert has_element?(view, "#gallery-count", "1")

      view |> form("#gallery-filters", %{"q" => "tonica"}) |> render_change()
      assert has_element?(view, "#gallery-no-results")
      refute has_element?(view, "#gallery-empty")
      assert card_titles(view) == []
    end

    test "search, level and topic combine", %{conn: conn} do
      load_plans!([
        plan_input(%{key: "a", level: "beginner", topics: ["scales"], texts: title("Escala um")}),
        plan_input(%{
          key: "b",
          level: "advanced",
          topics: ["scales"],
          texts: title("Escala dois")
        }),
        plan_input(%{
          key: "c",
          level: "advanced",
          topics: ["rhythm"],
          texts: title("Escala tres")
        })
      ])

      {:ok, view, _} = live(conn, ~p"/gallery")

      view
      |> form("#gallery-filters", %{"q" => "escala", "level" => "advanced", "topic" => "scales"})
      |> render_change()

      assert_patch(view, ~p"/gallery?level=advanced&q=escala&topic=scales")
      assert card_titles(view) == ["Escala dois"]
    end

    test "invalid level and topic in the address fall back to All", %{conn: conn} do
      load_plans!([plan_input(%{key: "a", texts: title("Alfa")})])

      {:ok, view, _} = live(conn, ~p"/gallery?level=expert&topic=nope")
      assert card_titles(view) == ["Alfa"]
      assert has_element?(view, "#gallery-level-all[checked]")
      assert has_element?(view, "#gallery-topic-all[checked]")
    end

    test "clear filters resets search, level and topic", %{conn: conn} do
      load_plans!([plan_input(%{key: "a", texts: title("Alfa")})])

      {:ok, view, _} = live(conn, ~p"/gallery?q=zzz&level=advanced")
      assert has_element?(view, "#gallery-no-results")

      view |> element("#gallery-clear-filters") |> render_click()
      assert_patch(view, ~p"/gallery")
      assert card_titles(view) == ["Alfa"]
      refute has_element?(view, "#gallery-no-results")
    end

    test "unknown events are ignored", %{conn: conn} do
      load_plans!([plan_input(%{texts: title("Alfa")})])
      {:ok, view, _} = live(conn, ~p"/gallery")

      render_hook(view, "delete_plan", %{"id" => "x"})
      assert card_titles(view) == ["Alfa"]
    end

    test "a failing query shows the error state with a retry link", %{conn: conn} do
      # A malformed address cannot fail the query, so the failure is forced at the schema level.
      Fretmonk.Repo.query!("ALTER TABLE gallery_plans RENAME TO gallery_plans_away")

      try do
        {:ok, view, _} = live(conn, ~p"/gallery?level=beginner")
        assert has_element?(view, "#gallery-load-error")
        assert has_element?(view, "#gallery-retry[href='/gallery?level=beginner']")
      after
        Fretmonk.Repo.query!("ALTER TABLE gallery_plans_away RENAME TO gallery_plans")
      end
    end

    test "plan text is escaped", %{conn: conn} do
      load_plans!([plan_input(%{texts: title("<script>alert(1)</script>")})])
      {:ok, view, _} = live(conn, ~p"/gallery")

      refute render(view) =~ "<script>alert(1)"
      assert card_titles(view) == ["<script>alert(1)</script>"]
    end

    test "a plan loaded after mount appears on the next view; an update shows new content",
         %{conn: conn} do
      load_plans!([plan_input(%{key: "first", texts: title("Primeiro")})])
      {:ok, view, _} = live(conn, ~p"/gallery")
      assert card_titles(view) == ["Primeiro"]

      identity = Fretmonk.TemplatesFixtures.team_identity_fixture()
      load_plans!([plan_input(%{key: "second", texts: title("Segundo")})], identity: identity)

      {:ok, next, _} = live(conn, ~p"/gallery")
      assert Enum.sort(card_titles(next)) == ["Primeiro", "Segundo"]

      load_plans!([plan_input(%{key: "second", texts: title("Segundo novo")})],
        identity: identity
      )

      {:ok, updated, _} = live(conn, ~p"/gallery")
      assert Enum.sort(card_titles(updated)) == ["Primeiro", "Segundo novo"]
    end

    test "a plan that loses its pt text disappears from list, count, search and address",
         %{conn: conn} do
      identity = Fretmonk.TemplatesFixtures.team_identity_fixture()
      load_plans!([plan_input(%{key: "gone", texts: title("Sumindo")})], identity: identity)
      load_plans!([plan_input(%{key: "stays", texts: title("Fica")})], identity: identity)

      english_only = %{"en" => %{"title" => "Vanishing", "description" => "x"}}
      load_plans!([plan_input(%{key: "gone", texts: english_only})], identity: identity)

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert card_titles(view) == ["Fica"]
      assert has_element?(view, "#gallery-count", "1")

      {:ok, searched, _} = live(conn, ~p"/gallery?q=sumindo")
      assert has_element?(searched, "#gallery-no-results")

      # An address that is not available answers 404 (spec 059), so there is no live view to open.
      conn = get(conn, ~p"/gallery/plans/gone")
      doc = conn |> html_response(404) |> LazyHTML.from_document()
      assert doc |> LazyHTML.query("#gallery-unavailable") |> Enum.count() == 1
    end

    test "loading and updating gallery plans leaves user plans untouched",
         %{conn: conn, user: user} do
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)
      own = Fretmonk.PlansFixtures.plan_fixture(scope, name: "Meu plano")

      identity = Fretmonk.TemplatesFixtures.team_identity_fixture()
      load_plans!([plan_input(%{key: "shared", texts: title("Time")})], identity: identity)
      load_plans!([plan_input(%{key: "shared", texts: title("Time 2")})], identity: identity)

      reloaded = Fretmonk.Repo.get!(Fretmonk.Plans.Plan, own.id)
      assert reloaded.name == "Meu plano"
      assert Fretmonk.Plans.list_plans(scope) |> length() == 1

      {:ok, view, _} = live(conn, ~p"/gallery")
      assert card_titles(view) == ["Time 2"]
    end
  end

  describe "community publications" do
    setup :register_and_sign_in

    setup do
      author =
        Fretmonk.AccountsFixtures.user_fixture()
        |> Ecto.Changeset.change(name: "Ana Souza")
        |> Fretmonk.Repo.update!()

      %{author_scope: Fretmonk.ExercisesFixtures.scope_fixture(author)}
    end

    test "a publication card shows author, load and a link to its detail, no email",
         %{conn: conn, author_scope: author_scope} do
      publication = publication_fixture(author_scope, nil, %{"title" => "Plano da Ana"})
      {:ok, view, _} = live(conn, ~p"/gallery")

      assert card_titles(view) == ["Plano da Ana"]
      card = "#gallery_plans-#{publication.id}"
      assert has_element?(view, "#{card} [data-role=author]", "Ana Souza")
      assert has_element?(view, "#{card} [data-role=totals]", "2")
      refute has_element?(view, "#{card} [data-own]")

      assert has_element?(
               view,
               "#gallery-plan-link-#{publication.id}[href^='/gallery/publications/#{publication.id}']"
             )

      refute render(view) =~ author_scope.user.email
    end

    test "the author sees the Yours mark on their own card", %{conn: conn, user: user} do
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)
      publication = publication_fixture(scope)
      {:ok, view, _} = live(conn, ~p"/gallery")

      assert has_element?(view, "#gallery_plans-#{publication.id} [data-own]")
    end

    test "the source control filters the list and the address", %{
      conn: conn,
      author_scope: author_scope
    } do
      load_plans!([plan_input(%{key: "team", texts: title("Do time")})])
      publication_fixture(author_scope, nil, %{"title" => "Da comunidade"})

      {:ok, view, _} = live(conn, ~p"/gallery")

      assert has_element?(view, "#gallery-source")
      assert has_element?(view, "#gallery-source-all[checked]")
      assert has_element?(view, "#gallery-source-team")
      assert has_element?(view, "#gallery-source-community")
      assert Enum.sort(card_titles(view)) == ["Da comunidade", "Do time"]

      view |> form("#gallery-filters", %{"source" => "community"}) |> render_change()
      assert_patch(view, ~p"/gallery?source=community")
      assert card_titles(view) == ["Da comunidade"]

      view |> form("#gallery-filters", %{"source" => "team"}) |> render_change()
      assert_patch(view, ~p"/gallery?source=team")
      assert card_titles(view) == ["Do time"]

      {:ok, reloaded, _} = live(conn, ~p"/gallery?source=community")
      assert has_element?(reloaded, "#gallery-source-community[checked]")
      assert card_titles(reloaded) == ["Da comunidade"]
    end

    test "search finds a publication by title", %{conn: conn, author_scope: author_scope} do
      publication_fixture(author_scope, nil, %{"title" => "Pentatônica rápida"})
      {:ok, view, _} = live(conn, ~p"/gallery?q=pentatonica")

      assert card_titles(view) == ["Pentatônica rápida"]
      assert has_element?(view, "#gallery-count", "1")
    end

    test "a gallery with only a publication is not the empty state",
         %{conn: conn, author_scope: author_scope} do
      publication_fixture(author_scope)
      {:ok, view, _} = live(conn, ~p"/gallery")

      refute has_element?(view, "#gallery-empty")
    end
  end
end
