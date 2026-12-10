defmodule GuitarRitual.Gallery.PlanInputTest do
  use ExUnit.Case, async: true

  import GuitarRitual.GalleryFixtures, only: [plan_input: 1]

  alias GuitarRitual.Gallery.PlanInput

  @visible MapSet.new(["chromatic-1-2-3-4", "other-1"])

  defp validate(plans), do: PlanInput.validate_batch(%{"plans" => plans}, @visible)

  defp block(overrides \\ %{}) do
    Map.merge(
      %{
        "template" => "chromatic-1-2-3-4",
        "day" => 1,
        "position" => 1,
        "duration_minutes" => 10,
        "start_bpm" => 60,
        "target_bpm" => 80
      },
      overrides
    )
  end

  defp codes({:error, errors}), do: Enum.map(errors, &{&1.field, &1.code})

  describe "valid input" do
    test "normalizes titles, topic order, tools and block order" do
      plan =
        plan_input(%{
          key: "ok-1",
          topics: ["scales", "technique"],
          texts: %{"pt" => %{"title" => "  Título  "}},
          blocks: [
            block(%{"day" => 2, "position" => 1}),
            block(%{"day" => 1, "position" => 2, "tools" => ["metronome"]}),
            block(%{"day" => 1, "position" => 1})
          ]
        })

      assert {:ok, [item]} = validate([plan])
      assert item.key == "ok-1"
      assert item.topics == ["technique", "scales"]
      assert item.texts == %{"pt" => %{title: "Título", description: ""}}
      assert Enum.map(item.blocks, &{&1.day, &1.position}) == [{1, 1}, {1, 2}, {2, 1}]
      assert Enum.map(item.blocks, & &1.tools) == [[], ["metronome"], []]
    end

    test "accepts atom keys" do
      assert {:ok, [_]} =
               PlanInput.validate_batch(
                 %{
                   plans: [
                     %{
                       key: "atoms",
                       level: "advanced",
                       topics: ["rhythm"],
                       texts: %{pt: %{title: "T"}},
                       blocks: [
                         %{
                           template: "other-1",
                           day: 7,
                           position: 30,
                           duration_minutes: 120,
                           start_bpm: 40,
                           target_bpm: 240
                         }
                       ]
                     }
                   ]
                 },
                 @visible
               )
    end
  end

  describe "batch" do
    test "needs a non-empty plans list" do
      for body <- [%{}, %{"plans" => []}, %{"plans" => "x"}] do
        assert {:error, [%{code: "plans_required", field: "plans"}]} =
                 PlanInput.validate_batch(body, @visible)
      end
    end

    test "refuses more than 100 plans" do
      plans = for n <- 1..101, do: plan_input(%{key: "p-#{n}"})
      assert {:error, [%{code: "batch_too_large"}]} = validate(plans)
    end

    test "refuses invalid and duplicate keys" do
      result =
        validate([
          plan_input(%{key: "Bad Key"}),
          plan_input(%{key: "a"}),
          plan_input(%{key: "a"})
        ])

      assert {:error, errors} = result

      assert %{key: nil, index: 0, code: "key_invalid"} =
               Enum.find(errors, &(&1.code == "key_invalid"))

      assert %{key: "a", index: 2, code: "key_duplicate"} =
               Enum.find(errors, &(&1.code == "key_duplicate"))
    end

    test "refuses a plan that is not an object" do
      assert {:error, [%{code: "key_invalid", index: 0}]} = validate(["x"])
    end

    test "refuses unknown fields on plans and blocks" do
      plan = plan_input(%{key: "u", extra: 1, blocks: [block(%{"notes" => "x"})]})

      assert {:error, errors} = validate([plan])
      assert {"extra", "field_unknown"} in Enum.map(errors, &{&1.field, &1.code})
      assert {"blocks[0].notes", "field_unknown"} in Enum.map(errors, &{&1.field, &1.code})
    end
  end

  describe "fields" do
    test "level" do
      assert codes(validate([plan_input(%{level: "expert"})])) == [{"level", "level_invalid"}]
      assert codes(validate([plan_input(%{level: nil})])) == [{"level", "level_invalid"}]
    end

    test "topics" do
      assert codes(validate([plan_input(%{topics: []})])) == [{"topics", "topics_required"}]

      assert codes(validate([plan_input(%{topics: ["scales", "dance", "scales"]})])) ==
               [{"topics[1]", "topic_invalid"}, {"topics[2]", "topic_duplicate"}]
    end

    test "texts: language, title and description" do
      assert codes(validate([plan_input(%{texts: %{}})])) == [{"texts", "texts_required"}]

      assert codes(validate([plan_input(%{texts: %{"fr" => %{"title" => "x"}}})])) ==
               [{"texts.fr", "language_unsupported"}]

      assert codes(validate([plan_input(%{texts: %{"pt" => %{"description" => "x"}}})])) ==
               [{"texts.pt.title", "title_required"}]

      assert codes(validate([plan_input(%{texts: %{"pt" => %{"title" => "   "}}})])) ==
               [{"texts.pt.title", "title_required"}]

      long = String.duplicate("a", 101)

      assert codes(validate([plan_input(%{texts: %{"en" => %{"title" => long}}})])) ==
               [{"texts.en.title", "title_too_long"}]

      assert {:ok, _} =
               validate([
                 plan_input(%{texts: %{"en" => %{"title" => String.duplicate("a", 100)}}})
               ])

      assert codes(
               validate([plan_input(%{texts: %{"pt" => %{"title" => "x", "description" => 5}}})])
             ) ==
               [{"texts.pt.description", "description_invalid"}]

      big = String.duplicate("a", 10_001)

      assert codes(
               validate([
                 plan_input(%{texts: %{"pt" => %{"title" => "x", "description" => big}}})
               ])
             ) ==
               [{"texts.pt.description", "description_too_long"}]
    end

    test "blocks required" do
      assert codes(validate([plan_input(%{blocks: []})])) == [{"blocks", "blocks_required"}]
    end

    test "block template must be visible" do
      assert codes(validate([plan_input(%{blocks: [block(%{"template" => "nope"})]})])) ==
               [{"blocks[0].template", "template_unknown"}]
    end

    test "block day, position, duration, tempo and tools" do
      assert codes(validate([plan_input(%{blocks: [block(%{"day" => 8})]})])) ==
               [{"blocks[0].day", "day_invalid"}]

      assert codes(validate([plan_input(%{blocks: [block(%{"position" => 0})]})])) ==
               [{"blocks[0].position", "position_invalid"}]

      assert codes(validate([plan_input(%{blocks: [block(%{"duration_minutes" => 7})]})])) ==
               [{"blocks[0].duration_minutes", "duration_invalid"}]

      assert codes(validate([plan_input(%{blocks: [block(%{"duration_minutes" => 125})]})])) ==
               [{"blocks[0].duration_minutes", "duration_invalid"}]

      assert codes(
               validate([
                 plan_input(%{blocks: [block(%{"start_bpm" => 39, "target_bpm" => 241})]})
               ])
             ) ==
               [
                 {"blocks[0].start_bpm", "tempo_invalid"},
                 {"blocks[0].target_bpm", "tempo_invalid"}
               ]

      assert codes(validate([plan_input(%{blocks: [block(%{"tools" => ["tuner"]})]})])) ==
               [{"blocks[0].tools", "tool_invalid"}]

      assert codes(
               validate([
                 plan_input(%{blocks: [block(%{"tools" => ["metronome", "metronome"]})]})
               ])
             ) ==
               [{"blocks[0].tools", "tool_invalid"}]
    end

    test "duplicate position within a day, but not across days" do
      dup = [block(), block(%{"duration_minutes" => 15})]

      assert codes(validate([plan_input(%{blocks: dup})])) == [
               {"blocks[1].position", "position_duplicate"}
             ]

      assert {:ok, _} = validate([plan_input(%{blocks: [block(), block(%{"day" => 2})]})])
    end

    test "31 blocks on one day" do
      blocks = for p <- 1..31, do: block(%{"position" => p})
      codes = codes(validate([plan_input(%{blocks: blocks})]))
      assert {"blocks[30].position", "position_invalid"} in codes
      assert {"blocks", "day_full"} in codes
      assert {:ok, _} = validate([plan_input(%{blocks: Enum.take(blocks, 30)})])
    end
  end

  test "reports every problem of every item together" do
    bad = plan_input(%{key: "bad", level: "x", topics: [], texts: %{}, blocks: []})
    worse = plan_input(%{key: "worse", blocks: [block(%{"duration_minutes" => 7})]})

    assert {:error, errors} = validate([bad, worse])

    assert Enum.map(errors, & &1.code) |> Enum.sort() ==
             Enum.sort(
               ~w(level_invalid topics_required texts_required blocks_required duration_invalid)
             )

    assert Enum.all?(errors, &(&1.key in ["bad", "worse"]))
  end

  test "messages never echo titles or descriptions" do
    secret = "SEGREDO-TITULO"
    long = secret <> String.duplicate("a", 200)

    {:error, errors} =
      validate([
        plan_input(%{
          level: "x",
          texts: %{"pt" => %{"title" => long, "description" => 5}, "xx" => %{"title" => secret}}
        })
      ])

    refute Enum.any?(errors, &String.contains?(inspect(&1), secret))
  end
end
