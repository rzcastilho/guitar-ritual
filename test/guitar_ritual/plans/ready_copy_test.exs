defmodule GuitarRitual.Plans.ReadyCopyTest do
  use ExUnit.Case, async: true

  alias GuitarRitual.Plans.ReadyCopy

  @mark " (from the team)"

  describe "assign_names/3" do
    test "keeps the name when nothing clashes" do
      assert %{"a" => "Scales"} =
               ReadyCopy.assign_names([%{id: "a", name: "Scales"}], MapSet.new(["other"]), @mark)
    end

    test "marks a clash regardless of case, accents and whitespace" do
      taken = MapSet.new(["acao"])

      assert %{"a" => "  Ação" <> @mark} =
               ReadyCopy.assign_names([%{id: "a", name: "  Ação"}], taken, @mark)
    end

    test "numbers further clashes from 2" do
      taken = MapSet.new(["scales", "scales" <> String.downcase(@mark)])

      assert %{"a" => "Scales (from the team) 2"} =
               ReadyCopy.assign_names([%{id: "a", name: "Scales"}], taken, @mark)

      taken = MapSet.put(taken, "scales (from the team) 2")

      assert %{"a" => "Scales (from the team) 3"} =
               ReadyCopy.assign_names([%{id: "a", name: "Scales"}], taken, @mark)
    end

    test "two templates with equal keys get distinct names" do
      names =
        ReadyCopy.assign_names(
          [%{id: 1, name: "Scales"}, %{id: 2, name: "scales"}],
          MapSet.new(),
          @mark
        )

      assert names == %{1 => "Scales", 2 => "scales" <> @mark}
    end

    test "names assigned earlier count as taken" do
      names =
        ReadyCopy.assign_names(
          [%{id: 1, name: "A"}, %{id: 2, name: "A" <> @mark}],
          MapSet.new(["a"]),
          @mark
        )

      assert names[1] == "A" <> @mark
      assert names[2] == "A" <> @mark <> @mark
    end
  end

  describe "fit/3" do
    test "leaves short names alone" do
      assert ReadyCopy.fit("Scales", @mark) == "Scales" <> @mark
    end

    test "limits to 100 code points keeping the suffix" do
      result = ReadyCopy.fit(String.duplicate("a", 100), @mark)
      assert length(String.to_charlist(result)) == 100
      assert String.ends_with?(result, @mark)
    end

    test "counts code points, not bytes, and never cuts a mark" do
      original = String.duplicate("é", 98) <> "é"
      result = ReadyCopy.fit(original, " 2")
      assert length(String.to_charlist(result)) <= 100
      assert String.valid?(result)
      refute String.contains?(result, "́") and not String.contains?(result, "é")
      assert String.ends_with?(result, " 2")
    end

    test "right-trims the shortened original" do
      result = ReadyCopy.fit(String.duplicate("a", 83) <> " " <> String.duplicate("b", 20), @mark)
      refute String.contains?(result, " " <> @mark)
    end
  end

  describe "positions/1" do
    test "dense 0..m-1 per day, order kept" do
      blocks = [
        %{day: 2, position: 5, id: :c},
        %{day: 1, position: 30, id: :b},
        %{day: 1, position: 2, id: :a},
        %{day: 2, position: 9, id: :d}
      ]

      assert ReadyCopy.positions(blocks) == [
               %{day: 1, position: 0, id: :a},
               %{day: 1, position: 1, id: :b},
               %{day: 2, position: 0, id: :c},
               %{day: 2, position: 1, id: :d}
             ]
    end
  end

  describe "distinct_templates/1" do
    test "first-use order, each once" do
      blocks = [
        %{day: 2, position: 1, template_id: :x},
        %{day: 1, position: 2, template_id: :y},
        %{day: 1, position: 1, template_id: :x}
      ]

      assert ReadyCopy.distinct_templates(blocks) == [:x, :y]
    end
  end
end
