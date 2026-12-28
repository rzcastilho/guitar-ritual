defmodule Fretmonk.GalleryFindableTest do
  use Fretmonk.DataCase, async: true

  import Ecto.Query
  import Fretmonk.AccountsFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Gallery
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Repo

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    %{author: scope_fixture(user_fixture())}
  end

  defp texts(languages) do
    Map.new(languages, fn language ->
      {language, %{"title" => "Title #{language}", "description" => "Description #{language}"}}
    end)
  end

  defp narrow(publication) do
    Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
      set: [reach: :signed_in, made_public_at: nil]
    )
  end

  # Seeds one of each state and returns the publications by name.
  defp seed(author) do
    load_plans!([
      plan_input(%{key: "bilingual", texts: texts(["pt", "en"])}),
      plan_input(%{key: "pt-only", texts: texts(["pt"])}),
      plan_input(%{key: "unlisted", texts: texts(["en"])})
    ])

    open = publication_fixture(author)
    signed_in = publication_fixture(author) |> tap(&narrow/1)

    by_author = publication_fixture(author)

    {:ok, _} =
      Fretmonk.Publications.withdraw(author, Ecto.UUID.generate(), by_author.source_plan_id)

    by_team = publication_fixture(author)
    {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()
    {:ok, _} = Fretmonk.Moderation.withdraw(identity, by_team.id, %{})

    erased_author = scope_fixture(user_fixture())
    erased = publication_fixture(erased_author)
    Fretmonk.Publications.erase_for_user!(erased_author.user.id)

    %{
      open: open,
      signed_in: signed_in,
      by_author: by_author,
      by_team: by_team,
      erased: erased
    }
  end

  describe "findable_plans/0 (data-model.md Findable plan)" do
    test "is empty with nothing loaded" do
      assert Gallery.findable_plans() == %{team: [], community: []}
    end

    test "lists listed team plans by key with their text languages", %{author: author} do
      seed(author)

      assert %{team: team} = Gallery.findable_plans()

      assert team == [
               %{key: "bilingual", languages: ["en", "pt"]},
               %{key: "pt-only", languages: ["pt"]}
             ]
    end

    test "lists only published, public publications, by id", %{author: author} do
      %{open: open} = seed(author)
      second = publication_fixture(author)

      assert %{community: community} = Gallery.findable_plans()
      assert community == Enum.sort([open.id, second.id])
    end

    test "equals the targets a visitor may read", %{author: author} do
      publications = seed(author)

      %{team: team, community: community} = Gallery.findable_plans()

      readable_team =
        for key <- ["bilingual", "pt-only", "unlisted", "unknown"],
            Gallery.access(nil, {:team_plan, key}) == :readable,
            do: key

      readable_community =
        for {_name, publication} <- publications,
            Gallery.access(nil, {:publication, publication.id}) == :readable,
            do: publication.id

      assert Enum.map(team, & &1.key) == Enum.sort(readable_team)
      assert community == Enum.sort(readable_community)
      assert community == [publications.open.id]
    end

    test "unlisting a plan removes it on the next call" do
      load_plans!([plan_input(%{key: "going", texts: texts(["pt", "en"])})])
      assert [%{key: "going"}] = Gallery.findable_plans().team

      load_plans!([plan_input(%{key: "going", texts: texts(["en"])})])
      assert Gallery.findable_plans().team == []
    end
  end

  describe "get_plan/3 languages" do
    test "carries the sorted content languages with text" do
      load_plans!([
        plan_input(%{key: "bilingual", texts: texts(["pt", "en"])}),
        plan_input(%{key: "pt-only", texts: texts(["pt"])})
      ])

      assert {:ok, %{languages: ["en", "pt"]}} = Gallery.get_plan(nil, "bilingual", "pt")
      assert {:ok, %{languages: ["pt"]}} = Gallery.get_plan(nil, "pt-only", "en")
    end
  end
end
