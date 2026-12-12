defmodule Fretmonk.GalleryTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.AccountsFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.GalleryFixtures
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
      assert template.tab_measures == 1
      assert length(template.tab_notes) == 4
      assert is_map(template.fretboard)
      assert [%{position: 0}, %{position: 1}] = template.clips
      assert [%{kind: :backing}, %{kind: :reference}] = template.audio_items
      refute Map.has_key?(template, :id)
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
end
