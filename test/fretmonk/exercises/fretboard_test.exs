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
        "mirrored" => false
      },
      overrides
    )
  end

  test "id lists equal the formula file" do
    assert Fretboard.modes() == ["scale", "chord", "both"]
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
      for key <- ~w(region frets caged manual notes_per_string) do
        assert Fretboard.decode(Map.put(config(), key, 1)) == :error
      end

      assert Fretboard.decode(Map.delete(config(), "mirrored")) == :error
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
