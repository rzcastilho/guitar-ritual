defmodule Fretmonk.GalleryTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.AccountsFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.GalleryFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures

  import Ecto.Query

  alias Fretmonk.Gallery
  alias Fretmonk.Repo

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    %{scope: scope_fixture(user_fixture())}
  end

  defp load(plans), do: load_plans!(List.wrap(plans))

  defp collect_sources(ref, acc) do
    receive do
      {^ref, source} -> collect_sources(ref, [source | acc])
    after
      0 -> acc
    end
  end

  defp keys(plans), do: Enum.map(plans, & &1.key)

  defp no_filters, do: Gallery.parse_filters(%{})

  describe "parse_filters/1" do
    test "reads q, level and topic; unknown values mean All" do
      assert %{q: "tapping", level: "beginner", topic: "scales"} =
               Gallery.parse_filters(%{
                 "q" => "  tapping ",
                 "level" => "beginner",
                 "topic" => "scales"
               })

      assert %{q: "", level: nil, topic: nil} =
               Gallery.parse_filters(%{"q" => "   ", "level" => "expert", "topic" => "nope"})

      assert %{q: "", level: nil, topic: nil} = Gallery.parse_filters(%{})
    end
  end

  describe "list_plans/3 order" do
    test "newest published first, then title, and an update does not reorder", %{scope: scope} do
      load(plan_input(%{key: "first"}))
      load(plan_input(%{key: "second"}))
      load(plan_input(%{key: "third"}))

      assert keys(Gallery.list_plans(scope, no_filters(), 0)) == ["third", "second", "first"]

      load(
        plan_input(%{key: "first", texts: %{"pt" => %{"title" => "Mudou", "description" => ""}}})
      )

      assert keys(Gallery.list_plans(scope, no_filters(), 0)) == ["third", "second", "first"]
    end

    test "equal publication times fall back to title then id", %{scope: scope} do
      load([
        plan_input(%{
          key: "b-plan",
          texts: %{"pt" => %{"title" => "Bravo", "description" => ""}}
        }),
        plan_input(%{key: "a-plan", texts: %{"pt" => %{"title" => "Alfa", "description" => ""}}})
      ])

      same = ~U[2026-01-01 00:00:00.000000Z]
      Repo.update_all(Fretmonk.Gallery.ReadyPlan, set: [published_at: same])

      assert keys(Gallery.list_plans(scope, no_filters(), 0)) == ["a-plan", "b-plan"]
    end

    test "pages of 20 with an offset, and a count of every match", %{scope: scope} do
      load(for n <- 1..25, do: plan_input(%{key: "plan-#{n}"}))

      assert length(Gallery.list_plans(scope, no_filters(), 0)) == 20
      assert length(Gallery.list_plans(scope, no_filters(), 20)) == 5
      assert Gallery.list_plans(scope, no_filters(), 40) == []
      assert Gallery.count_plans(scope, no_filters()) == 25
    end
  end

  describe "filters" do
    test "level and topic narrow the list and the count", %{scope: scope} do
      load([
        plan_input(%{key: "a", level: "beginner", topics: ["technique"]}),
        plan_input(%{key: "b", level: "advanced", topics: ["technique", "scales"]}),
        plan_input(%{key: "c", level: "advanced", topics: ["rhythm"]})
      ])

      advanced = Gallery.parse_filters(%{"level" => "advanced"})
      assert Enum.sort(keys(Gallery.list_plans(scope, advanced, 0))) == ["b", "c"]
      assert Gallery.count_plans(scope, advanced) == 2

      both = Gallery.parse_filters(%{"level" => "advanced", "topic" => "scales"})
      assert keys(Gallery.list_plans(scope, both, 0)) == ["b"]
      assert Gallery.count_plans(scope, both) == 1
    end
  end

  describe "search" do
    setup %{scope: scope} do
      load([
        plan_input(%{
          key: "penta",
          level: "beginner",
          topics: ["scales"],
          texts: %{
            "pt" => %{"title" => "Pentatônica para iniciantes", "description" => "Caixa 1"}
          }
        }),
        plan_input(%{
          key: "rhythm",
          level: "advanced",
          topics: ["rhythm"],
          texts: %{
            "pt" => %{"title" => "Ritmo e precisão", "description" => "Metrônomo lento"}
          }
        })
      ])

      %{scope: scope}
    end

    defp search(scope, q, extra \\ %{}),
      do: keys(Gallery.list_plans(scope, Gallery.parse_filters(Map.put(extra, "q", q)), 0))

    test "matches word prefixes, ignoring case and accents", %{scope: scope} do
      assert search(scope, "penta") == ["penta"]
      assert search(scope, "PENTATONICA") == ["penta"]
      assert search(scope, "pentatônica") == ["penta"]
      assert search(scope, "metronomo") == ["rhythm"]
    end

    test "a fragment inside a word does not match", %{scope: scope} do
      assert search(scope, "tonica") == []
    end

    test "every word must match, in any order", %{scope: scope} do
      assert search(scope, "iniciantes pentatonica") == ["penta"]
      assert search(scope, "penta ritmo") == []
    end

    test "blank or whitespace search means no search", %{scope: scope} do
      assert length(search(scope, "")) == 2
      assert length(search(scope, "   ")) == 2
    end

    test "tsquery metacharacters are inert", %{scope: scope} do
      for q <- ["penta | ritmo", "!penta", "penta & (", "'; DROP TABLE x; --", "a:*", "<->"] do
        assert is_list(search(scope, q))
      end

      assert search(scope, "penta:*") == ["penta"]
      assert search(scope, "(penta)") == ["penta"]
    end

    test "search combines with level and topic and the count agrees", %{scope: scope} do
      assert search(scope, "penta", %{"level" => "beginner", "topic" => "scales"}) == ["penta"]
      assert search(scope, "penta", %{"level" => "advanced"}) == []

      filters = Gallery.parse_filters(%{"q" => "precisao", "topic" => "rhythm"})
      assert Gallery.count_plans(scope, filters) == 1
    end

    test "search_terms/1 builds one prefix term per word" do
      assert Gallery.search_terms("  Pentatônica   escala ") == "pentatonica:* & escala:*"
      assert Gallery.search_terms("") == ""
      assert Gallery.search_terms("!!! ---") == ""
      assert Gallery.search_terms(nil) == ""

      assert Gallery.search_terms(Enum.map_join(1..15, " ", &"w#{&1}"))
             |> String.split(" & ")
             |> length() ==
               10
    end

    test "invalid level and topic mean All", %{scope: scope} do
      assert %{level: nil, topic: nil} =
               filters = Gallery.parse_filters(%{"level" => "x", "topic" => "y"})

      assert Gallery.count_plans(scope, filters) == 2
    end
  end

  describe "unlisted plans" do
    test "a plan without Portuguese text is absent from list, count and any_plans?", %{
      scope: scope
    } do
      load(
        plan_input(%{key: "only-en", texts: %{"en" => %{"title" => "Only", "description" => ""}}})
      )

      assert Gallery.list_plans(scope, no_filters(), 0) == []
      assert Gallery.count_plans(scope, no_filters()) == 0
      refute Gallery.any_plans?(scope)
    end
  end

  describe "any_plans?/1" do
    test "is false with nothing loaded and true once a listed plan exists", %{scope: scope} do
      refute Gallery.any_plans?(scope)
      load(plan_input())
      assert Gallery.any_plans?(scope)
    end
  end

  describe "card read model" do
    test "carries the card fields with totals computed from the blocks", %{scope: scope} do
      block = fn day, position, minutes ->
        %{
          "template" => "chromatic-1-2-3-4",
          "day" => day,
          "position" => position,
          "duration_minutes" => minutes,
          "start_bpm" => 60,
          "target_bpm" => 80
        }
      end

      load(
        plan_input(%{
          key: "four-days",
          level: "intermediate",
          topics: ["scales", "rhythm"],
          texts: %{"pt" => %{"title" => "Quatro dias", "description" => "Descrição"}},
          blocks: [
            block.(1, 1, 20),
            block.(1, 2, 10),
            block.(3, 1, 20),
            block.(5, 1, 15),
            block.(6, 1, 15)
          ]
        })
      )

      assert [card] = Gallery.list_plans(scope, no_filters(), 0)

      assert %{
               key: "four-days",
               title: "Quatro dias",
               description: "Descrição",
               level: "intermediate",
               study_days: 4,
               weekly_minutes: 80
             } = card

      assert Enum.sort(card.topics) == ["rhythm", "scales"]
      assert is_binary(card.id)
      assert %DateTime{} = card.published_at
      refute Map.has_key?(card, :search_text)
    end
  end

  describe "get_plan/2" do
    defp block(template, day, position, minutes, extra \\ %{}) do
      Map.merge(
        %{
          "template" => template,
          "day" => day,
          "position" => position,
          "duration_minutes" => minutes,
          "start_bpm" => 60,
          "target_bpm" => 80
        },
        extra
      )
    end

    test "returns the week ordered by day and position with totals", %{scope: scope} do
      template_fixture(%{key: "spider", category: "warm_up"})

      load(
        plan_input(%{
          key: "week",
          texts: %{"pt" => %{"title" => "Semana", "description" => "Descrição\nlonga"}},
          blocks: [
            block("spider", 3, 1, 20),
            block("chromatic-1-2-3-4", 1, 2, 10, %{"tools" => ["metronome"]}),
            block("spider", 1, 1, 15)
          ]
        })
      )

      assert {:ok, plan} = Gallery.get_plan(scope, "week")
      assert %{key: "week", title: "Semana", description: "Descrição\nlonga"} = plan

      assert [{1, 1}, {1, 2}, {3, 1}] = Enum.map(plan.blocks, &{&1.day, &1.position})

      assert [%{template: %{key: "spider", category: :warm_up, name: name}} | _] = plan.blocks
      assert is_binary(name)
      assert Enum.at(plan.blocks, 1).tools == ["metronome"]

      assert plan.totals.week_minutes == 45
      assert plan.totals.study_days == 2
      assert plan.totals.days[1] == 25
      assert plan.totals.days[2] == 0
      assert plan.totals.days[3] == 20
    end

    test "a renamed template shows its new name in the plan", %{scope: scope} do
      load(plan_input(%{key: "renamed"}))
      identity = Fretmonk.TemplatesFixtures.team_identity_fixture()

      {:ok, _} =
        Fretmonk.Templates.apply_batch(identity, %{
          "templates" => [
            template_attrs(%{
              "key" => "chromatic-1-2-3-4",
              "texts" => %{"pt" => %{"name" => "Novo nome", "instructions" => "x"}}
            })
          ]
        })

      assert {:ok, %{blocks: [%{template: %{name: "Novo nome"}}]}} =
               Gallery.get_plan(scope, "renamed")
    end

    test "unknown, malformed, non-string and unlisted keys are not found", %{scope: scope} do
      load(
        plan_input(%{
          key: "only-en",
          texts: %{"en" => %{"title" => "Only English", "description" => ""}}
        })
      )

      assert {:error, :not_found} = Gallery.get_plan(scope, "missing")
      assert {:error, :not_found} = Gallery.get_plan(scope, "Bad Key!")
      assert {:error, :not_found} = Gallery.get_plan(scope, "")
      assert {:error, :not_found} = Gallery.get_plan(scope, nil)
      assert {:error, :not_found} = Gallery.get_plan(scope, "only-en")
    end
  end

  describe "get_plan_exercise/3" do
    test "returns the template of a block with the plan's key and title", %{scope: scope} do
      load(
        plan_input(%{key: "with-ex", texts: %{"pt" => %{"title" => "Com", "description" => ""}}})
      )

      assert {:ok, view} = Gallery.get_plan_exercise(scope, "with-ex", "chromatic-1-2-3-4")
      assert %{plan: %{key: "with-ex", title: "Com"}, template: template} = view

      assert %{
               key: "chromatic-1-2-3-4",
               category: _,
               default_duration_minutes: _,
               default_start_bpm: _,
               default_target_bpm: _,
               instructions: _
             } = template
    end

    test "returns tuning, tablature, diagram, clips and audio of the template" do
      item =
        Fretmonk.TemplateMaterialFixtures.template_with_material_attrs(%{
          "key" => "chromatic-1-2-3-4"
        })

      {:ok, _} = Fretmonk.Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
      load(plan_input(%{key: "mat-plan"}))
      scope = scope_fixture(user_fixture())

      {:ok, %{template: template}} =
        Gallery.get_plan_exercise(scope, "mat-plan", "chromatic-1-2-3-4")

      assert template.tuning == :drop_d
      assert [%{measures: 1, label: nil, tempo_hint: nil, notes: notes}] = template.tablatures
      assert length(notes) == 4
      assert is_map(template.fretboard)
      assert [%{position: 0}, %{position: 1}] = template.clips
      assert [%{kind: :backing}, %{kind: :reference}] = template.audio_items
      refute Map.has_key?(template, :id)
    end

    test "returns every tablature of the template with label, order, hint and notes" do
      item =
        Fretmonk.TemplateMaterialFixtures.template_with_material_attrs(%{
          "key" => "chromatic-1-2-3-4",
          "tablature" => nil,
          "tablatures" =>
            Fretmonk.TemplateMaterialFixtures.tablatures_attrs([
              %{"label" => "Position 5", "tempo_hint" => 90},
              %{"label" => "Legato", "notes" => []},
              %{"label" => "Alternate", "tempo_hint" => 120}
            ])
        })

      {:ok, _} = Fretmonk.Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
      load(plan_input(%{key: "variations-plan"}))
      scope = scope_fixture(user_fixture())

      {:ok, %{template: template}} =
        Gallery.get_plan_exercise(scope, "variations-plan", "chromatic-1-2-3-4")

      assert [
               %{label: "Position 5", tempo_hint: 90, notes: [_ | _]},
               %{label: "Legato", tempo_hint: nil, notes: []},
               %{label: "Alternate", tempo_hint: 120, notes: [_ | _]}
             ] = template.tablatures

      assert template.material.tablature?
    end

    test "reads the material with exactly two extra queries (no N+1)" do
      item =
        Fretmonk.TemplateMaterialFixtures.template_with_material_attrs(%{
          "key" => "chromatic-1-2-3-4"
        })

      {:ok, _} = Fretmonk.Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
      load(plan_input(%{key: "n1-plan"}))
      scope = scope_fixture(user_fixture())

      ref = make_ref()
      parent = self()

      :telemetry.attach(
        "gallery-n1-#{inspect(ref)}",
        [:fretmonk, :repo, :query],
        fn _, _, meta, _ -> if self() == parent, do: send(parent, {ref, meta.source}) end,
        nil
      )

      on_exit(fn -> :telemetry.detach("gallery-n1-#{inspect(ref)}") end)

      {:ok, _} = Gallery.get_plan_exercise(scope, "n1-plan", "chromatic-1-2-3-4")

      sources = collect_sources(ref, [])
      assert Enum.count(sources, &(&1 == "video_clips")) == 1
      assert Enum.count(sources, &(&1 == "audio_items")) == 1
    end

    test "not found for unknown keys and templates the plan does not use", %{scope: scope} do
      template_fixture(%{key: "other-template"})
      load(plan_input(%{key: "uses-one"}))

      assert {:error, :not_found} = Gallery.get_plan_exercise(scope, "nope", "chromatic-1-2-3-4")
      assert {:error, :not_found} = Gallery.get_plan_exercise(scope, "uses-one", "other-template")
      assert {:error, :not_found} = Gallery.get_plan_exercise(scope, "uses-one", "Bad Key")
      assert {:error, :not_found} = Gallery.get_plan_exercise(scope, "Bad Key", "other-template")
      assert {:error, :not_found} = Gallery.get_plan_exercise(scope, "uses-one", 7)
    end

    test "not found when the plan is unlisted", %{scope: scope} do
      load(
        plan_input(%{
          key: "hidden",
          texts: %{"en" => %{"title" => "Hidden", "description" => ""}}
        })
      )

      assert {:error, :not_found} =
               Gallery.get_plan_exercise(scope, "hidden", "chromatic-1-2-3-4")
    end
  end

  describe "access/2 and the getters for a nil reader (visitor)" do
    setup %{scope: scope} do
      author = user_fixture() |> Ecto.Changeset.change(name: "Ana Souza") |> Repo.update!()
      %{author_scope: scope_fixture(author), signed_in: scope}
    end

    defp narrow(publication) do
      Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    defp ref_of(publication),
      do: publication.content |> Map.fetch!("exercises") |> hd() |> Map.fetch!("ref")

    # `access/2` and the matching getter must agree for `reader` (the plug and the LiveView).
    defp assert_agree(reader, target, expected) do
      assert Gallery.access(reader, target) == expected
      assert getter_outcome(reader, target) == expected
    end

    defp getter_outcome(reader, {:team_plan, key}),
      do: outcome(Gallery.get_plan(reader, key, "pt"))

    defp getter_outcome(reader, {:team_exercise, key, template_key}),
      do: outcome(Gallery.get_plan_exercise(reader, key, template_key, "pt"))

    defp getter_outcome(reader, {:publication, id}),
      do: outcome(Gallery.get_publication(reader, id))

    defp getter_outcome(reader, {:publication_exercise, id, ref}),
      do: outcome(Gallery.get_publication_exercise(reader, id, ref))

    defp outcome({:ok, _view}), do: :readable
    defp outcome({:error, :sign_in_required}), do: :sign_in_required
    defp outcome({:error, :not_found}), do: :unavailable

    test "a listed team plan and its exercise are readable by a visitor and a signed-in reader",
         %{signed_in: signed_in} do
      load(plan_input(%{key: "open-plan"}))

      for reader <- [nil, signed_in] do
        assert_agree(reader, {:team_plan, "open-plan"}, :readable)
        assert_agree(reader, {:team_exercise, "open-plan", "chromatic-1-2-3-4"}, :readable)
      end

      assert {:ok, %{key: "open-plan", blocks: [_]}} = Gallery.get_plan(nil, "open-plan", "pt")
    end

    test "the language is the caller's for a visitor" do
      load(
        plan_input(%{
          key: "bilingual",
          texts: %{
            "pt" => %{"title" => "Semana", "description" => ""},
            "en" => %{"title" => "Week", "description" => ""}
          }
        })
      )

      assert {:ok, %{title: "Week"}} = Gallery.get_plan(nil, "bilingual", "en")
      assert {:ok, %{title: "Semana"}} = Gallery.get_plan(nil, "bilingual", "pt")
      assert {:ok, %{title: "Semana"}} = Gallery.get_plan(nil, "bilingual", "fr")
    end

    test "an unlisted, unknown, malformed or foreign exercise team target is unavailable" do
      load(
        plan_input(%{key: "only-en", texts: %{"en" => %{"title" => "Only", "description" => ""}}})
      )

      load(plan_input(%{key: "listed"}))
      template_fixture(%{key: "other-template"})

      for target <- [
            {:team_plan, "only-en"},
            {:team_plan, "unknown"},
            {:team_plan, "Bad Key!"},
            {:team_plan, nil},
            {:team_plan, 42},
            {:team_exercise, "only-en", "chromatic-1-2-3-4"},
            {:team_exercise, "listed", "other-template"},
            {:team_exercise, "listed", "Bad Key!"},
            {:team_exercise, "unknown", "chromatic-1-2-3-4"}
          ] do
        assert_agree(nil, target, :unavailable)
      end
    end

    test "a public publication is readable with the author's display name and no private data",
         %{author_scope: author_scope} do
      publication = publication_fixture(author_scope, nil, %{"title" => "Aberta"})
      ref = ref_of(publication)

      assert_agree(nil, {:publication, publication.id}, :readable)
      assert_agree(nil, {:publication_exercise, publication.id, ref}, :readable)

      assert {:ok, view} = Gallery.get_publication(nil, publication.id)
      assert %{kind: :community, own?: false, author_name: "Ana Souza"} = view

      # FR-004: nothing of the author's account or the author's own practice data.
      flat = inspect(view, limit: :infinity)
      refute flat =~ author_scope.user.email
      refute flat =~ author_scope.user.id
      refute Map.has_key?(view, :user_id)
      refute Map.has_key?(view, :email)
      refute Map.has_key?(view, :tempo_log)
      refute Map.has_key?(view, :recordings)

      assert {:ok, exercise_view} = Gallery.get_publication_exercise(nil, publication.id, ref)
      refute inspect(exercise_view, limit: :infinity) =~ author_scope.user.email
    end

    test "a signed-in-only publication gives a visitor the atom and no data",
         %{author_scope: author_scope, signed_in: signed_in} do
      publication = publication_fixture(author_scope)
      narrow(publication)
      ref = ref_of(publication)

      assert_agree(nil, {:publication, publication.id}, :sign_in_required)
      assert_agree(nil, {:publication_exercise, publication.id, ref}, :sign_in_required)
      # decided before the ref is looked at: a visitor learns nothing about the plan
      assert_agree(nil, {:publication_exercise, publication.id, "nope"}, :sign_in_required)

      assert Gallery.get_publication(nil, publication.id) == {:error, :sign_in_required}

      assert_agree(signed_in, {:publication, publication.id}, :readable)
      assert_agree(signed_in, {:publication_exercise, publication.id, ref}, :readable)
    end

    test "a publication withdrawn by its author or by the team is unavailable for everyone",
         %{author_scope: author_scope, signed_in: signed_in} do
      by_author = publication_fixture(author_scope)

      {:ok, _} =
        Fretmonk.Publications.withdraw(
          author_scope,
          Ecto.UUID.generate(),
          by_author.source_plan_id
        )

      by_team = publication_fixture(author_scope)
      {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()
      {:ok, _} = Fretmonk.Moderation.withdraw(identity, by_team.id, %{})

      for publication <- [by_author, by_team], reader <- [nil, signed_in] do
        ref = ref_of(publication)
        assert_agree(reader, {:publication, publication.id}, :unavailable)
        assert_agree(reader, {:publication_exercise, publication.id, ref}, :unavailable)
      end

      # a withdrawn signed-in row never answers sign_in_required either
      narrow(by_author)
      assert_agree(nil, {:publication, by_author.id}, :unavailable)
    end

    test "a publication of an erased author is unavailable", %{author_scope: author_scope} do
      publication = publication_fixture(author_scope)
      Fretmonk.Publications.erase_for_user!(author_scope.user.id)

      assert_agree(nil, {:publication, publication.id}, :unavailable)
    end

    test "unknown and malformed publication ids and refs are unavailable",
         %{author_scope: author_scope} do
      publication = publication_fixture(author_scope)

      for target <- [
            {:publication, Ecto.UUID.generate()},
            {:publication, "nope"},
            {:publication, nil},
            {:publication, 42},
            {:publication_exercise, "nope", "1"},
            {:publication_exercise, Ecto.UUID.generate(), "1"},
            {:publication_exercise, publication.id, "not-a-ref"},
            {:publication_exercise, publication.id, nil}
          ] do
        assert_agree(nil, target, :unavailable)
      end

      assert Gallery.access(nil, :garbage) == :unavailable
    end
  end

  describe "fetch_for_copy/2 fretboard" do
    test "templates carry their stored fretboard value, Blank as nil" do
      load(plan_input(%{key: "diagram-plan"}))
      assert {:ok, %{templates: [blank]}} = Gallery.fetch_for_copy("diagram-plan", "pt")
      assert blank.fretboard == nil

      config = Fretmonk.ExercisesFixtures.fretboard_config(%{"mode" => "both"})

      Repo.one!(from(e in Fretmonk.Exercises.Exercise, where: is_nil(e.user_id)))
      |> Ecto.Changeset.change(fretboard: config)
      |> Repo.update!()

      assert {:ok, %{templates: [drawn]}} = Gallery.fetch_for_copy("diagram-plan", "pt")
      assert drawn.fretboard == config
    end
  end

  describe "localize/2 and the shown language (034)" do
    defp en_scope, do: scope_fixture(user_fixture(locale: "en-US"))

    test "localize/2 replaces title and description together", %{scope: scope} do
      load(plan_input(%{key: "loc-1"}))
      [card] = Gallery.list_plans(scope, %{q: "", level: nil, topic: nil}, 0)
      assert card.title =~ "Plano"

      [localized] = Gallery.localize([card], "en")
      assert localized.title =~ "Plan "
      assert localized.description =~ "Description"
      assert [^card] = Gallery.localize([card], "pt")
    end

    test "a plan with no en text keeps title and description in Portuguese" do
      load(
        plan_input(%{
          key: "loc-2",
          texts: %{"pt" => %{"title" => "Só pt", "description" => "Descrição pt"}}
        })
      )

      [card] = Gallery.list_plans(en_scope(), %{q: "", level: nil, topic: nil}, 0)
      assert {card.title, card.description} == {"Só pt", "Descrição pt"}
    end

    test "list and detail show the user's language" do
      load(plan_input(%{key: "loc-3"}))
      scope = en_scope()

      assert [%{title: "Plan " <> _}] =
               Gallery.list_plans(scope, %{q: "", level: nil, topic: nil}, 0)

      assert {:ok, %{title: "Plan " <> _, description: "Description" <> _}} =
               Gallery.get_plan(scope, "loc-3")

      assert {:ok, %{plan: %{title: "Plan " <> _}, template: %{name: "Template" <> _}}} =
               Gallery.get_plan_exercise(scope, "loc-3", "chromatic-1-2-3-4")
    end

    test "search matches the shown text, not the other language" do
      load(
        plan_input(%{
          key: "loc-4",
          texts: %{
            "pt" => %{"title" => "Escalas de cinco notas", "description" => ""},
            "en" => %{"title" => "Pentatonic scales", "description" => ""}
          }
        })
      )

      en = en_scope()
      pt = scope_fixture(user_fixture(locale: "pt-BR"))
      by = fn scope, q -> Gallery.list_plans(scope, %{q: q, level: nil, topic: nil}, 0) end

      assert [%{key: "loc-4"}] = by.(en, "pentatonic")
      assert [] = by.(en, "cinco")
      assert [%{key: "loc-4"}] = by.(pt, "cinco")
      assert [] = by.(pt, "pentatonic")
      assert Gallery.count_plans(en, %{q: "pentatonic", level: nil, topic: nil}) == 1
    end

    test "a plan with no en text is searched by its Portuguese text" do
      load(
        plan_input(%{
          key: "loc-5",
          texts: %{"pt" => %{"title" => "Arpejos", "description" => ""}}
        })
      )

      assert [%{key: "loc-5"}] =
               Gallery.list_plans(en_scope(), %{q: "arpejos", level: nil, topic: nil}, 0)
    end

    test "fetch_for_copy/2 returns the localized plan and templates" do
      load(plan_input(%{key: "loc-6"}))

      assert {:ok, en} = Gallery.fetch_for_copy("loc-6", "en")
      assert en.title =~ "Plan "
      assert [%{name: "Template" <> _, instructions: "Instructions" <> _}] = en.templates

      assert {:ok, pt} = Gallery.fetch_for_copy("loc-6", "pt")
      assert pt.title =~ "Plano"
      assert [%{name: "Modelo" <> _}] = pt.templates
    end
  end

  describe "community publications" do
    setup %{scope: scope} do
      author = user_fixture() |> Ecto.Changeset.change(name: "Ana Souza") |> Repo.update!()
      %{author_scope: scope_fixture(author), reader: scope}
    end

    defp publish!(author_scope, overrides) do
      publication_fixture(author_scope, nil, overrides)
    end

    test "source filter is parsed and written back to the address" do
      assert %{source: "team"} = Gallery.parse_filters(%{"source" => "team"})
      assert %{source: "community"} = Gallery.parse_filters(%{"source" => "community"})
      assert %{source: nil} = Gallery.parse_filters(%{"source" => "other"})
      assert %{source: nil} = Gallery.parse_filters(%{})

      filters = Gallery.parse_filters(%{"source" => "community", "q" => "x"})
      assert Gallery.filters_to_params(filters) == %{"source" => "community", "q" => "x"}
      assert Gallery.filters_to_params(no_filters()) == %{}
    end

    test "a publication is listed with its author name and totals, never an email",
         %{author_scope: author_scope, reader: reader} do
      publication = publish!(author_scope, %{"title" => "Escalas da Ana"})

      assert [card] = Gallery.list_plans(reader, no_filters(), 0)

      assert %{
               kind: :community,
               id: id,
               key: nil,
               title: "Escalas da Ana",
               author_name: "Ana Souza",
               own?: false,
               study_days: 2
             } = card

      assert id == publication.id
      assert card.weekly_minutes == publication.weekly_minutes
      refute inspect(card) =~ "@"
      refute Map.has_key?(card, :email)
      refute Map.has_key?(card, :user_id)
    end

    test "own? is true for the author only", %{author_scope: author_scope, reader: reader} do
      publish!(author_scope, %{})

      assert [%{own?: true}] = Gallery.list_plans(author_scope, no_filters(), 0)
      assert [%{own?: false}] = Gallery.list_plans(reader, no_filters(), 0)
    end

    test "the author name follows the current display name", %{
      author_scope: author_scope,
      reader: reader
    } do
      publish!(author_scope, %{})
      author_scope.user |> Ecto.Changeset.change(name: "Ana S.") |> Repo.update!()

      assert [%{author_name: "Ana S."}] = Gallery.list_plans(reader, no_filters(), 0)
    end

    test "lists team plans and publications together, newest first, source filter keeps one side",
         %{author_scope: author_scope, reader: reader} do
      load(plan_input(%{key: "team-plan"}))
      publish!(author_scope, %{"title" => "Comunidade"})

      assert [%{kind: :community}, %{kind: :team, key: "team-plan"}] =
               Gallery.list_plans(reader, no_filters(), 0)

      assert Gallery.count_plans(reader, no_filters()) == 2

      team = Gallery.parse_filters(%{"source" => "team"})
      assert [%{kind: :team}] = Gallery.list_plans(reader, team, 0)
      assert Gallery.count_plans(reader, team) == 1

      community = Gallery.parse_filters(%{"source" => "community"})
      assert [%{kind: :community}] = Gallery.list_plans(reader, community, 0)
      assert Gallery.count_plans(reader, community) == 1
    end

    test "ties on published_at break by title key, then kind, then id",
         %{author_scope: author_scope, reader: reader} do
      for title <- ["Beta", "Alfa"], do: publish!(author_scope, %{"title" => title})

      Repo.update_all("publications", set: [published_at: ~U[2026-01-01 10:00:00.000000Z]])

      assert ["Alfa", "Beta"] =
               reader |> Gallery.list_plans(no_filters(), 0) |> Enum.map(& &1.title)
    end

    test "level, topic and search apply to publications", %{
      author_scope: author_scope,
      reader: reader
    } do
      publish!(author_scope, %{
        "title" => "Técnica rápida",
        "description" => "Velocidade com palhetada",
        "level" => "advanced",
        "topics" => ["rhythm"]
      })

      publish!(author_scope, %{"title" => "Escalas calmas", "topics" => ["scales"]})

      titles = fn params ->
        reader |> Gallery.list_plans(Gallery.parse_filters(params), 0) |> Enum.map(& &1.title)
      end

      assert titles.(%{"level" => "advanced"}) == ["Técnica rápida"]
      assert titles.(%{"topic" => "scales"}) == ["Escalas calmas"]
      assert titles.(%{"q" => "tecnica"}) == ["Técnica rápida"]
      assert titles.(%{"q" => "palhet"}) == ["Técnica rápida"]
      assert titles.(%{"q" => "inexistente"}) == []

      assert Gallery.count_plans(reader, Gallery.parse_filters(%{"q" => "tecnica"})) == 1
    end

    test "a team-withdrawn publication is gone from list, search, filters, detail and copy (SC-001, SC-007)",
         %{author_scope: author_scope, reader: reader} do
      {identity, _token} = Fretmonk.ModerationFixtures.team_identity_fixture()

      publication =
        publish!(author_scope, %{
          "title" => "Retirável",
          "description" => "Palhetada alternada",
          "level" => "advanced",
          "topics" => ["rhythm"]
        })

      {:ok, %{plan: copy}} =
        Fretmonk.Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id)

      listed = fn params ->
        reader |> Gallery.list_plans(Gallery.parse_filters(params), 0) |> Enum.map(& &1.title)
      end

      assert listed.(%{}) == ["Retirável"]
      assert {:ok, _} = Gallery.get_publication(reader, publication.id)

      assert {:ok, %{outcome: :changed}} =
               Fretmonk.Moderation.withdraw(identity, publication.id, %{})

      assert listed.(%{}) == []
      assert listed.(%{"q" => "palhetada"}) == []
      assert listed.(%{"level" => "advanced"}) == []
      assert listed.(%{"topic" => "rhythm"}) == []
      assert Gallery.count_plans(reader, no_filters()) == 0
      refute Gallery.any_plans?(reader)
      assert Gallery.get_publication(reader, publication.id) == {:error, :not_found}

      assert {:error, :not_found} =
               Fretmonk.Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id)

      assert [only] = Fretmonk.Plans.list_plans(reader)
      assert only.id == copy.id
      assert Repo.get!(Fretmonk.Plans.Plan, copy.id).updated_at == copy.updated_at
    end

    test "any_plans?/1 counts publications", %{author_scope: author_scope, reader: reader} do
      refute Gallery.any_plans?(reader)
      publish!(author_scope, %{})
      assert Gallery.any_plans?(reader)
    end

    test "get_publication/2 returns the detail without any private data",
         %{author_scope: author_scope, reader: reader} do
      publication = publish!(author_scope, %{"title" => "Detalhe"})

      assert {:ok, detail} = Gallery.get_publication(reader, publication.id)

      assert %{
               kind: :community,
               id: id,
               key: id,
               title: "Detalhe",
               author_name: "Ana Souza",
               own?: false,
               study_days: 2
             } = detail

      assert id == publication.id
      assert length(detail.blocks) == 2
      assert length(detail.exercises) == 2
      assert detail.totals.study_days == 2
      refute inspect(detail) =~ author_scope.user.email

      assert {:ok, %{own?: true}} = Gallery.get_publication(author_scope, publication.id)
    end

    test "get_publication/2 is not found for malformed and unknown ids", %{reader: reader} do
      assert Gallery.get_publication(reader, "nope") == {:error, :not_found}
      assert Gallery.get_publication(reader, Ecto.UUID.generate()) == {:error, :not_found}
      assert Gallery.get_publication(reader, nil) == {:error, :not_found}
    end

    test "get_publication_exercise/3 returns the frozen exercise", %{
      author_scope: author_scope,
      reader: reader
    } do
      publication = publish!(author_scope, %{})
      {:ok, detail} = Gallery.get_publication(reader, publication.id)
      ref = hd(detail.exercises).key

      assert {:ok, %{plan: %{id: id, title: title}, template: template}} =
               Gallery.get_publication_exercise(reader, publication.id, ref)

      assert id == publication.id
      assert title == publication.title
      assert template.name == hd(detail.exercises).name
      assert is_list(template.clips) and is_list(template.audio_items)
      assert is_map(template.material)

      assert Gallery.get_publication_exercise(reader, publication.id, "99") ==
               {:error, :not_found}

      assert Gallery.get_publication_exercise(reader, "nope", ref) == {:error, :not_found}
    end

    test "a published exercise with three tablatures reads them in order; one gives a list of one",
         %{author_scope: author_scope, reader: reader} do
      {:ok, multi, _} =
        Fretmonk.Exercises.create_exercise(
          author_scope,
          Fretmonk.ExercisesFixtures.exercise_attrs_with_tablature(
            [
              tablatures: [
                %{"label" => "Position 5", "tempo_hint" => 90, "notes" => [[1, 5, 7, nil]]},
                %{"label" => "Legato"},
                %{"label" => "Alternate", "notes" => [[2, 1, 3, "h"]]}
              ]
            ],
            %{name: "Three ways"}
          )
        )

      plan = Fretmonk.PlansFixtures.plan_fixture(author_scope, name: "Variations")
      Fretmonk.PlansFixtures.block_fixture(author_scope, plan, multi, %{day: 1})

      Fretmonk.PlansFixtures.block_fixture(
        author_scope,
        plan,
        Fretmonk.ExercisesFixtures.exercise_fixture(author_scope, %{name: "Single"}),
        %{day: 2}
      )

      publication = publication_fixture(author_scope, plan)
      {:ok, detail} = Gallery.get_publication(reader, publication.id)

      refs = Map.new(detail.exercises, &{&1.name, &1.key})

      assert {:ok, %{template: three}} =
               Gallery.get_publication_exercise(reader, publication.id, refs["Three ways"])

      assert [
               %{label: "Position 5", tempo_hint: 90, notes: [_]},
               %{label: "Legato", notes: []},
               %{label: "Alternate", notes: [_]}
             ] = three.tablatures

      assert three.material.tablature?

      assert {:ok, %{template: single}} =
               Gallery.get_publication_exercise(reader, publication.id, refs["Single"])

      assert [%{label: nil, tempo_hint: nil, notes: []}] = single.tablatures
      refute single.material.tablature?
    end

    test "fetch_publication_for_copy/1 reads inside a transaction", %{author_scope: author_scope} do
      publication = publish!(author_scope, %{})

      assert {:ok, source} =
               Repo.transaction(fn ->
                 {:ok, source} = Gallery.fetch_publication_for_copy(publication.id)
                 source
               end)

      assert %{key: key, title: _, author_name: "Ana Souza", blocks: blocks, templates: templates} =
               source

      assert key == publication.id
      assert length(blocks) == 2
      assert length(templates) == 2
      assert Enum.all?(blocks, &(&1.template_id in Enum.map(templates, fn t -> t.id end)))

      assert {:error, :not_found} = Gallery.fetch_publication_for_copy("nope")
      assert {:error, :not_found} = Gallery.fetch_publication_for_copy(Ecto.UUID.generate())
    end

    defp withdraw_all! do
      Repo.update_all("publications",
        set: [status: "withdrawn_by_author", withdrawn_at: DateTime.utc_now()]
      )
    end

    test "withdrawn publications are absent from list, filters, search and count",
         %{author_scope: author_scope, reader: reader} do
      publication =
        publish!(author_scope, %{
          "title" => "Retirada",
          "level" => "advanced",
          "topics" => ["rhythm"]
        })

      assert Gallery.any_plans?(reader)
      withdraw_all!()

      refute Gallery.any_plans?(reader)
      assert Gallery.list_plans(reader, no_filters(), 0) == []
      assert Gallery.count_plans(reader, no_filters()) == 0

      for params <- [
            %{"level" => "advanced"},
            %{"topic" => "rhythm"},
            %{"q" => "retirada"},
            %{"source" => "community"}
          ] do
        filters = Gallery.parse_filters(params)
        assert Gallery.list_plans(reader, filters, 0) == []
        assert Gallery.count_plans(reader, filters) == 0
      end

      assert Gallery.get_publication(reader, publication.id) == {:error, :not_found}
      assert Gallery.get_publication(author_scope, publication.id) == {:error, :not_found}
    end

    test "withdrawn publications have no detail exercise and cannot be read for copy",
         %{author_scope: author_scope, reader: reader} do
      publication = publish!(author_scope, %{})
      {:ok, detail} = Gallery.get_publication(reader, publication.id)
      [%{key: ref} | _] = detail.exercises
      withdraw_all!()

      assert Gallery.get_publication_exercise(reader, publication.id, ref) ==
               {:error, :not_found}

      assert {:ok, {:error, :not_found}} =
               Repo.transaction(fn -> Gallery.fetch_publication_for_copy(publication.id) end)
    end
  end

  describe "a nil reader (visitor) lists the public set only (spec 060)" do
    setup %{scope: scope} do
      author = user_fixture() |> Ecto.Changeset.change(name: "Ana Souza") |> Repo.update!()

      %{author_scope: scope_fixture(author), signed_in: scope}
    end

    defp publish_both!(author_scope) do
      public = publication_fixture(author_scope, nil, %{"title" => "Aberta zebra"})
      narrowed = publication_fixture(author_scope, nil, %{"title" => "Fechada quimera"})
      narrow(narrowed)
      %{public: public, narrowed: narrowed}
    end

    defp ids(cards), do: Enum.map(cards, & &1.id)

    test "a :signed_in publication is absent from cards and count; a :public one is present",
         %{author_scope: author_scope} do
      %{public: public, narrowed: narrowed} = publish_both!(author_scope)

      cards = Gallery.list_plans(nil, no_filters(), 0, "pt")

      assert ids(cards) == [public.id]
      refute narrowed.id in ids(cards)
      assert Gallery.count_plans(nil, no_filters(), "pt") == 1
    end

    test "search covers the same set: a word only in a :signed_in publication finds nothing",
         %{author_scope: author_scope} do
      %{public: public} = publish_both!(author_scope)

      only_narrowed = Gallery.parse_filters(%{"q" => "quimera"})
      assert Gallery.list_plans(nil, only_narrowed, 0, "pt") == []
      assert Gallery.count_plans(nil, only_narrowed, "pt") == 0

      only_public = Gallery.parse_filters(%{"q" => "zebra"})
      assert ids(Gallery.list_plans(nil, only_public, 0, "pt")) == [public.id]
      assert Gallery.count_plans(nil, only_public, "pt") == 1
    end

    test "a withdrawn :public publication is absent", %{author_scope: author_scope} do
      publish_both!(author_scope)
      withdraw_all!()

      assert Gallery.list_plans(nil, no_filters(), 0, "pt") == []
      assert Gallery.count_plans(nil, no_filters(), "pt") == 0
    end

    test "own? is always false and team cards keep a nil author", %{author_scope: author_scope} do
      publish_both!(author_scope)
      load(plan_input(%{key: "equipe"}))

      cards = Gallery.list_plans(nil, no_filters(), 0, "pt")

      assert Enum.sort(Enum.map(cards, & &1.kind)) == [:community, :team]
      assert Enum.all?(cards, &(&1.own? == false))
      assert %{author_name: nil} = Enum.find(cards, &(&1.kind == :team))
      assert %{author_name: "Ana Souza"} = Enum.find(cards, &(&1.kind == :community))
    end

    test "the source filter keeps its side", %{author_scope: author_scope} do
      publish_both!(author_scope)
      load(plan_input(%{key: "equipe"}))

      team = Gallery.parse_filters(%{"source" => "team"})
      community = Gallery.parse_filters(%{"source" => "community"})

      assert [%{kind: :team}] = Gallery.list_plans(nil, team, 0, "pt")
      assert [%{kind: :community}] = Gallery.list_plans(nil, community, 0, "pt")
      assert Gallery.count_plans(nil, community, "pt") == 1
    end

    test "any_plans?(nil) is false when only :signed_in publications exist and no team plan",
         %{author_scope: author_scope} do
      narrowed = publication_fixture(author_scope, nil, %{})
      narrow(narrowed)

      refute Gallery.any_plans?(nil)
      assert Gallery.any_plans?(author_scope)
    end

    test "any_plans?(nil) is true for a listed team plan or a :public publication",
         %{author_scope: author_scope} do
      refute Gallery.any_plans?(nil)

      publication_fixture(author_scope, nil, %{})
      assert Gallery.any_plans?(nil)

      withdraw_all!()
      refute Gallery.any_plans?(nil)

      load(plan_input(%{key: "equipe"}))
      assert Gallery.any_plans?(nil)
    end

    test "a %Scope{} reader still gets both reaches and the own? mark",
         %{author_scope: author_scope, signed_in: signed_in} do
      %{public: public, narrowed: narrowed} = publish_both!(author_scope)

      for reader <- [signed_in, author_scope] do
        assert Enum.sort(ids(Gallery.list_plans(reader, no_filters(), 0, "pt"))) ==
                 Enum.sort([public.id, narrowed.id])

        assert Gallery.count_plans(reader, no_filters(), "pt") == 2
      end

      assert Enum.all?(Gallery.list_plans(author_scope, no_filters(), 0, "pt"), & &1.own?)
      refute Enum.any?(Gallery.list_plans(signed_in, no_filters(), 0, "pt"), & &1.own?)

      assert Gallery.list_plans(signed_in, no_filters(), 0, "pt") ==
               Gallery.list_plans(signed_in, no_filters(), 0)
    end
  end

  describe "landing_plans/2" do
    test "returns the newest listed team plans as team cards, at most the limit" do
      for key <- ~w(um dois tres quatro), do: load(plan_input(%{key: key}))

      cards = Gallery.landing_plans("pt")

      assert keys(cards) == ["quatro", "tres", "dois"]
      assert Enum.all?(cards, &(&1.kind == :team and &1.author_name == nil and &1.own? == false))
      assert keys(Gallery.landing_plans("pt", 1)) == ["quatro"]
    end

    test "is empty without listed plans and never lists a publication" do
      publication_fixture(scope_fixture(user_fixture()), nil, %{})

      assert Gallery.landing_plans("pt") == []
    end
  end

  describe "fetch_for_copy/2 legacy tools" do
    test "locked blocks come back as readable tool atoms" do
      load(plan_input(%{key: "legacy-tools-plan"}))

      Repo.update_all(Fretmonk.Gallery.ReadyBlock,
        set: [tools: ["metronome"]]
      )

      assert {:ok, %{blocks: [%{tools: [:metronome]}]}} =
               Gallery.fetch_for_copy("legacy-tools-plan", "pt")
    end
  end
end
