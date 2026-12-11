defmodule Fretmonk.Exercises.FretboardTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.{Exercise, Fretboard}

  @formulas "assets/js/music/formulas.json" |> File.read!() |> Jason.decode!()

  defp config(overrides \\ %{}) do
    Map.merge(
      %{
        "mode" => "scale",
        "root" => 9,
        "scale" => "minor_pentatonic",
        "chord" => "major",
        "chord_root" => 0,
        "extras" => [],
        "highlights" => [0],
        "strings" => List.duplicate(true, 6),
        "label" => "interval",
        "mirrored" => false,
        "region" => Fretboard.default_region(),
        "marks" => [],
        "name" => ""
      },
      overrides
    )
  end

  test "id lists equal the formula file" do
    assert Fretboard.modes() == ["scale", "chord", "both", "manual"]
    assert Fretboard.mark_types() == ~w(note root third fifth seventh highlight)
    assert Fretboard.scales() == @formulas["scales"] |> Map.keys() |> Enum.sort()
    assert Fretboard.chords() == @formulas["chords"] |> Map.keys() |> Enum.sort()
    assert length(Fretboard.scales()) == 12
    assert length(Fretboard.chords()) == 16
    assert Fretboard.labels() == @formulas["labels"]
  end

  describe "base/1" do
    test "scale mode" do
      assert Fretboard.base(config()) == MapSet.new([0, 3, 5, 7, 10])
    end

    test "chord mode" do
      assert Fretboard.base(config(%{"mode" => "chord", "chord" => "dom7"})) ==
               MapSet.new([0, 4, 7, 10])
    end

    test "both: chord plus the scale shifted by root - chord_root" do
      # C major scale (root 0) over A min7 (chord_root 9): scale degrees from A are 3 5 7 8 10 0 2.
      both =
        config(%{
          "mode" => "both",
          "scale" => "major",
          "root" => 0,
          "chord" => "min7",
          "chord_root" => 9
        })

      assert Fretboard.base(both) == MapSet.new([0, 2, 3, 5, 7, 8, 10])
    end
  end

  describe "decode/1" do
    test "blank" do
      assert Fretboard.decode("blank") == {:ok, nil}
    end

    test "JSON string and map" do
      assert Fretboard.decode(Jason.encode!(config())) == {:ok, config()}
      assert Fretboard.decode(config()) == {:ok, config()}
    end

    test "atom keys are accepted as strings" do
      atoms = Map.new(config(), fn {k, v} -> {String.to_atom(k), v} end)
      assert Fretboard.decode(atoms) == {:ok, config()}
    end

    test "non-JSON and non-object values are refused" do
      for raw <- ["", "nope", "[]", "1", nil, 3, []] do
        assert Fretboard.decode(raw) == :error
      end
    end

    test "rule 1: unknown or missing keys" do
      for key <- ~w(frets caged manual notes_per_string) do
        assert Fretboard.decode(Map.put(config(), key, 1)) == :error
      end

      assert Fretboard.decode(Map.delete(config(), "mirrored")) == :error
    end

    test "absent region, marks and name take their defaults" do
      legacy = Map.drop(config(), ~w(region marks name))
      assert Fretboard.decode(legacy) == {:ok, config()}
    end

    test "rule 2: ids" do
      for {key, value} <- [
            {"mode", "blank"},
            {"mode", "layers"},
            {"scale", "nope"},
            {"chord", "nope"},
            {"label", "none"}
          ] do
        assert Fretboard.decode(config(%{key => value})) == :error
      end
    end

    test "rule 3: roots" do
      for key <- ["root", "chord_root"], value <- [-1, 12, 1.5, "3", nil] do
        assert Fretboard.decode(config(%{key => value})) == :error
      end
    end

    test "rule 4: extras and highlights" do
      for key <- ["extras", "highlights"],
          value <- [[12], [-1], ["1"], 3, nil, Enum.to_list(0..11) ++ [0]] do
        assert Fretboard.decode(config(%{key => value})) == :error
      end
    end

    test "rule 5: strings and mirrored" do
      five = List.duplicate(true, 5)
      seven = List.duplicate(true, 7)

      for value <- [five, seven, [1, 1, 1, 1, 1, 1], "tttttt", nil] do
        assert Fretboard.decode(config(%{"strings" => value})) == :error
      end

      for value <- ["true", 1, nil] do
        assert Fretboard.decode(config(%{"mirrored" => value})) == :error
      end
    end
  end

  describe "decode/1 region" do
    defp region(overrides), do: Map.merge(Fretboard.default_region(), overrides)

    defp with_region(overrides, extra \\ %{}),
      do: config(Map.put(extra, "region", region(overrides)))

    test "catalogs" do
      assert Fretboard.regions() == ["whole", "frets", "caged", "nps"]
      assert Fretboard.shapes() == ["C", "A", "G", "E", "D"]

      assert Fretboard.default_region() ==
               %{"kind" => "whole", "from" => 0, "to" => 17, "shape" => "E", "position" => 1}
    end

    test "an absent region decodes to the default" do
      assert {:ok, decoded} = Fretboard.decode(Map.delete(config(), "region"))
      assert decoded["region"] == Fretboard.default_region()
    end

    test "valid regions are accepted as given" do
      for overrides <- [
            %{"kind" => "frets", "from" => 5, "to" => 8},
            %{"kind" => "frets", "from" => 5, "to" => 5},
            %{"kind" => "caged", "shape" => "A"},
            %{"kind" => "nps", "position" => 5},
            %{"kind" => "whole", "from" => 9, "to" => 9, "shape" => "D", "position" => 7}
          ] do
        assert {:ok, %{"region" => stored}} = Fretboard.decode(with_region(overrides))
        assert stored == region(overrides)
      end
    end

    test "non-applicable values are stored as given" do
      cfg = with_region(%{"kind" => "frets", "position" => 7})
      assert {:ok, %{"region" => %{"position" => 7}}} = Fretboard.decode(cfg)
    end

    test "caged is accepted in every mode" do
      for mode <- ["scale", "chord", "both"] do
        assert {:ok, _} = Fretboard.decode(with_region(%{"kind" => "caged"}, %{"mode" => mode}))
      end
    end

    test "each refusal" do
      scale = %{"scale" => "major"}

      for cfg <- [
            with_region(%{"kind" => "manual"}),
            with_region(%{"kind" => nil}),
            with_region(%{"from" => -1}),
            with_region(%{"from" => 18, "to" => 18}),
            with_region(%{"to" => 18}),
            with_region(%{"to" => -1}),
            with_region(%{"from" => 3.5}),
            with_region(%{"to" => "3"}),
            with_region(%{"from" => 9, "to" => 4}),
            with_region(%{"shape" => "B"}),
            with_region(%{"shape" => "e"}),
            with_region(%{"position" => 0}),
            with_region(%{"position" => 8}),
            with_region(%{"position" => "2"}),
            with_region(%{"position" => 2.0}),
            config(%{"region" => Map.delete(Fretboard.default_region(), "shape")}),
            config(%{"region" => Map.put(Fretboard.default_region(), "extra", 1)}),
            config(%{"region" => "whole"}),
            config(%{"region" => nil}),
            config(%{"region" => []}),
            with_region(%{"kind" => "nps"}, %{"mode" => "chord"}),
            with_region(%{"kind" => "nps"}, %{"mode" => "both"}),
            with_region(%{"kind" => "nps"}, %{"scale" => "blues"}),
            with_region(%{"kind" => "nps", "position" => 6}, %{"scale" => "minor_pentatonic"}),
            with_region(%{"kind" => "nps", "position" => 6}, %{"scale" => "major_pentatonic"})
          ] do
        assert Fretboard.decode(cfg) == :error
      end

      assert {:ok, _} = Fretboard.decode(with_region(%{"kind" => "nps", "position" => 7}, scale))
    end
  end

  describe "manual drawings: marks and name" do
    defp mark(string, fret, type \\ "note"),
      do: %{"string" => string, "fret" => fret, "type" => type}

    defp manual(overrides), do: config(Map.merge(%{"mode" => "manual"}, overrides))

    test "valid marks are accepted, unsorted marks are stored sorted" do
      cfg = manual(%{"marks" => [mark(6, 5, "root"), mark(3, 7, "highlight"), mark(3, 2)]})
      assert {:ok, decoded} = Fretboard.decode(cfg)

      assert Fretboard.normalize(decoded)["marks"] ==
               [mark(3, 2), mark(3, 7, "highlight"), mark(6, 5, "root")]
    end

    test "every mark type, fret 0 and fret 17 are accepted" do
      marks = for {type, i} <- Enum.with_index(Fretboard.mark_types()), do: mark(1, i * 3, type)
      assert {:ok, _} = Fretboard.decode(manual(%{"marks" => [mark(6, 0), mark(1, 17) | marks]}))
    end

    test "each marks refusal" do
      for marks <- [
            [mark(1, 1, "ninth")],
            [mark(0, 1)],
            [mark(7, 1)],
            [mark(1, -1)],
            [mark(1, 18)],
            [mark(1, "3")],
            [mark("1", 3)],
            [mark(1, 3.0)],
            [mark(2, 5), mark(2, 5)],
            [mark(2, 5), mark(2, 5, "root")],
            [Map.put(mark(1, 1), "color", "red")],
            [Map.delete(mark(1, 1), "type")],
            ["x"],
            [nil],
            %{},
            "x",
            nil
          ] do
        assert Fretboard.decode(manual(%{"marks" => marks})) == :error
      end
    end

    test "name rules" do
      assert {:ok, _} = Fretboard.decode(manual(%{"name" => String.duplicate("🎸", 60)}))
      assert Fretboard.decode(manual(%{"name" => String.duplicate("🎸", 61)})) == :error
      assert Fretboard.decode(manual(%{"name" => 5})) == :error
      assert Fretboard.decode(manual(%{"name" => nil})) == :error

      padded = "  " <> String.duplicate("a", 60) <> "  "
      assert {:ok, _} = Fretboard.decode(manual(%{"name" => padded}))
      assert Fretboard.decode(manual(%{"name" => String.duplicate("a", 61)})) == :error

      # A combining sequence is one grapheme cluster.
      assert {:ok, _} = Fretboard.decode(manual(%{"name" => String.duplicate("e\u0301", 60)}))
    end

    test "the name is trimmed; blanks become empty" do
      assert Fretboard.normalize(manual(%{"name" => "  Lick 1 — Am  "}))["name"] == "Lick 1 — Am"
      assert Fretboard.normalize(manual(%{"name" => "   "}))["name"] == ""
    end

    test "marks and name are kept as given in the automatic modes" do
      cfg = config(%{"marks" => [mark(6, 5, "root")], "name" => " X "})
      assert {:ok, decoded} = Fretboard.decode(cfg)
      normalized = Fretboard.normalize(decoded)
      assert normalized["marks"] == [mark(6, 5, "root")]
      assert normalized["name"] == "X"
    end

    test "the Notes-per-string rule checks the scale in Manual" do
      nps = %{"kind" => "nps", "position" => 3}
      assert {:ok, _} = Fretboard.decode(manual(%{"scale" => "major", "region" => with_nps(nps)}))
      assert Fretboard.decode(manual(%{"scale" => "blues", "region" => with_nps(nps)})) == :error

      assert Fretboard.decode(
               manual(%{
                 "scale" => "minor_pentatonic",
                 "region" => with_nps(%{nps | "position" => 6})
               })
             ) == :error
    end

    defp with_nps(overrides), do: Map.merge(Fretboard.default_region(), overrides)

    test "automatic fields are stored as given in Manual, not normalized" do
      assert {:ok, decoded} = Fretboard.decode(manual(%{"extras" => [1], "highlights" => [4, 4]}))
      normalized = Fretboard.normalize(decoded)
      assert normalized["extras"] == [1]
      assert normalized["highlights"] == [4, 4]
    end

    test "put_change refuses a bad mark with the single error" do
      cs = Fretboard.put_change(changeset(), manual(%{"marks" => [mark(9, 1)]}))
      assert cs.errors == [fretboard: {"fretboard.error.invalid", []}]
    end
  end

  describe "normalize/1" do
    test "extras already in the base are dropped" do
      assert %{"extras" => []} = Fretboard.normalize(config(%{"extras" => [3]}))
    end

    test "highlights fall back to the root" do
      assert %{"highlights" => [0]} = Fretboard.normalize(config(%{"highlights" => []}))
    end

    test "highlights that are not shown are dropped" do
      assert %{"highlights" => [0]} = Fretboard.normalize(config(%{"highlights" => [0, 4]}))
    end

    test "a shown extra keeps its highlight" do
      normalized = Fretboard.normalize(config(%{"extras" => [11], "highlights" => [11]}))
      assert normalized["extras"] == [11]
      assert normalized["highlights"] == [0, 11]
    end

    test "sorts and removes duplicates" do
      normalized =
        Fretboard.normalize(config(%{"extras" => [11, 1, 11], "highlights" => [11, 7, 3, 7]}))

      assert normalized["extras"] == [1, 11]
      assert normalized["highlights"] == [0, 3, 7, 11]
    end

    test "is idempotent" do
      once = Fretboard.normalize(config(%{"extras" => [3, 11, 1], "highlights" => [4, 3, 11]}))
      assert Fretboard.normalize(once) == once
    end
  end

  describe "put_change/2" do
    defp changeset, do: Ecto.Changeset.change(%Exercise{})

    test "puts the normalized map" do
      cs = Fretboard.put_change(changeset(), Jason.encode!(config(%{"extras" => [3]})))
      assert cs.valid?
      assert Ecto.Changeset.get_change(cs, :fretboard)["extras"] == []
    end

    test "blank puts nil on a stored diagram" do
      cs = Fretboard.put_change(Ecto.Changeset.change(%Exercise{fretboard: config()}), "blank")
      assert cs.valid?
      assert Ecto.Changeset.fetch_change(cs, :fretboard) == {:ok, nil}
    end

    test "invalid input adds the single error" do
      cs = Fretboard.put_change(changeset(), config(%{"mode" => "nope"}))
      refute cs.valid?
      assert cs.errors == [fretboard: {"fretboard.error.invalid", []}]
    end
  end

  test "has_diagram?/1" do
    assert Fretboard.has_diagram?(%Exercise{fretboard: config()})
    refute Fretboard.has_diagram?(%Exercise{fretboard: nil})
  end

  test "to_payload/2" do
    assert Fretboard.to_payload(nil, :standard) == nil
    assert Fretboard.to_payload(config(), :drop_d) == Map.put(config(), "tuning", "drop_d")
  end
end
