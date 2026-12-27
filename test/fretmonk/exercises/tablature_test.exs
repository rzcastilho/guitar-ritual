defmodule Fretmonk.Exercises.TablatureTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.{Exercise, TabNote, TabVariation, Tablature}

  @max Entitlements.limit(Entitlements.for_tier(:pro), :tablatures_per_exercise)

  setup do
    Gettext.put_locale(FretmonkWeb.Gettext, "en")
    :ok
  end

  describe "signatures" do
    test "lists the three signatures" do
      assert Tablature.signatures() == ["4/4", "3/4", "6/8"]
    end

    test "per_measure/1" do
      assert Tablature.per_measure("4/4") == 16
      assert Tablature.per_measure("3/4") == 12
      assert Tablature.per_measure("6/8") == 12
    end

    test "measure limits and default" do
      assert Tablature.min_measures() == 1
      assert Tablature.max_measures() == 16
      assert Tablature.default() == %{signature: "4/4", measures: 2, notes: []}
    end

    test "beats/1" do
      assert Tablature.beats("4/4") == [{1, 1}, {5, 2}, {9, 3}, {13, 4}]
      assert Tablature.beats("3/4") == [{1, 1}, {5, 2}, {9, 3}]
      assert Tablature.beats("6/8") == [{1, 1}, {3, 2}, {5, 3}, {7, 4}, {9, 5}, {11, 6}]
    end

    test "locate/2" do
      assert Tablature.locate(1, "4/4") == {1, 1}
      assert Tablature.locate(16, "4/4") == {1, 16}
      assert Tablature.locate(17, "4/4") == {2, 1}
      assert Tablature.locate(14, "3/4") == {2, 2}
      assert Tablature.locate(24, "6/8") == {2, 12}
    end
  end

  describe "decode/1" do
    test "round trips the compact JSON form and the map form" do
      json =
        ~s({"signature":"4/4","measures":2,"notes":[[1,17,7,"h"],[3,1,12,null],[6,2,"x",null]]})

      assert {:ok, decoded} = Tablature.decode(json)
      assert decoded.signature == "4/4"
      assert decoded.measures == 2

      assert decoded.notes == [
               %{string: 3, position: 1, fret: 12, muted: false, technique: nil},
               %{string: 6, position: 2, fret: nil, muted: true, technique: nil},
               %{string: 1, position: 17, fret: 7, muted: false, technique: "h"}
             ]

      map = %{
        "signature" => "4/4",
        "measures" => 2,
        "notes" => [[1, 17, 7, "h"], [3, 1, 12, nil], [6, 2, "x", nil]]
      }

      assert Tablature.decode(map) == {:ok, decoded}
    end

    test "accepts an empty tablature and the limits" do
      assert {:ok, %{notes: []}} =
               Tablature.decode(~s({"signature":"6/8","measures":16,"notes":[]}))

      assert {:ok, %{measures: 1}} =
               Tablature.decode(~s({"signature":"3/4","measures":1,"notes":[[1,12,24,"~"]]}))
    end

    @refused [
      {"fret 25", ~s({"signature":"4/4","measures":2,"notes":[[1,1,25,null]]})},
      {"negative fret", ~s({"signature":"4/4","measures":2,"notes":[[1,1,-1,null]]})},
      {"float fret", ~s({"signature":"4/4","measures":2,"notes":[[1,1,1.5,null]]})},
      {"position past capacity", ~s({"signature":"4/4","measures":2,"notes":[[1,33,1,null]]})},
      {"position past capacity 3/4",
       ~s({"signature":"3/4","measures":2,"notes":[[1,25,1,null]]})},
      {"position zero", ~s({"signature":"4/4","measures":2,"notes":[[1,0,1,null]]})},
      {"string 0", ~s({"signature":"4/4","measures":2,"notes":[[0,1,1,null]]})},
      {"string 7", ~s({"signature":"4/4","measures":2,"notes":[[7,1,1,null]]})},
      {"0 measures", ~s({"signature":"4/4","measures":0,"notes":[]})},
      {"17 measures", ~s({"signature":"4/4","measures":17,"notes":[]})},
      {"duplicate cell",
       ~s({"signature":"4/4","measures":2,"notes":[[1,1,1,null],[1,1,2,null]]})},
      {"technique on muted", ~s({"signature":"4/4","measures":2,"notes":[[1,1,"x","h"]]})},
      {"unknown technique", ~s({"signature":"4/4","measures":2,"notes":[[1,1,1,"z"]]})},
      {"unknown signature", ~s({"signature":"2/4","measures":2,"notes":[]})},
      {"unknown top-level key", ~s({"signature":"4/4","measures":2,"notes":[],"extra":1})},
      {"missing key", ~s({"signature":"4/4","measures":2})},
      {"bad note arity", ~s({"signature":"4/4","measures":2,"notes":[[1,1,1]]})},
      {"unknown muted marker", ~s({"signature":"4/4","measures":2,"notes":[[1,1,"y",null]]})},
      {"malformed json", ~s({"signature":"4/4","measures":)},
      {"not an object", ~s([1,2,3])},
      {"not a string or map", 42}
    ]

    for {name, input} <- @refused do
      test "refuses #{name}" do
        assert Tablature.decode(unquote(Macro.escape(input))) == :error
      end
    end

    test "refuses more than 1,536 notes" do
      notes =
        for p <- 1..257, s <- 1..6 do
          [s, p, 0, nil]
        end

      refute length(notes) <= 1536

      assert Tablature.decode(%{"signature" => "4/4", "measures" => 16, "notes" => notes}) ==
               :error
    end
  end

  defp tab(overrides \\ %{}) do
    Map.merge(
      %{
        "label" => nil,
        "signature" => "4/4",
        "measures" => 2,
        "tempo_hint" => nil,
        "notes" => []
      },
      overrides
    )
  end

  defp variation(attrs) do
    struct!(
      TabVariation,
      Map.merge(%{label: nil, signature: "4/4", measures: 2, tempo_hint: nil, notes: []}, attrs)
    )
  end

  describe "decode_list/2" do
    test "decodes a JSON array and a list of maps, storing labels trimmed and notes sorted" do
      list = [
        tab(%{
          "label" => "  Position 5 ",
          "tempo_hint" => 90,
          "notes" => [[2, 5, 3, nil], [1, 1, 0, nil]]
        }),
        tab(%{"label" => "Legato", "signature" => "3/4", "measures" => 1})
      ]

      assert {:ok, decoded} = Tablature.decode_list(list, @max)
      assert Tablature.decode_list(Jason.encode!(list), @max) == {:ok, decoded}

      assert [
               %{
                 label: "Position 5",
                 signature: "4/4",
                 measures: 2,
                 tempo_hint: 90,
                 notes: [%{string: 1, position: 1}, %{string: 2, position: 5}]
               },
               %{label: "Legato", signature: "3/4", measures: 1, tempo_hint: nil, notes: []}
             ] = decoded
    end

    test "one tablature may have no label; an empty or space-only label is stored as nil" do
      assert {:ok, [%{label: nil}]} = Tablature.decode_list([tab()], @max)
      assert {:ok, [%{label: nil}]} = Tablature.decode_list([tab(%{"label" => ""})], @max)
      assert {:ok, [%{label: nil}]} = Tablature.decode_list([tab(%{"label" => "   "})], @max)
    end

    test "accepts 1 and 8 tablatures" do
      assert {:ok, [_]} = Tablature.decode_list([tab()], @max)

      eight = for n <- 1..8, do: tab(%{"label" => "V#{n}"})
      assert {:ok, decoded} = Tablature.decode_list(eight, @max)
      assert length(decoded) == 8
    end

    test "L1 refuses a wrong shape" do
      for raw <- [
            "not json",
            "{}",
            ~s({"a":1}),
            42,
            nil,
            [1],
            ["x"],
            [Map.delete(tab(), "label")],
            [Map.delete(tab(), "tempo_hint")],
            [Map.put(tab(), "extra", 1)],
            [tab(%{"label" => 5})]
          ] do
        assert Tablature.decode_list(raw, @max) == {:error, {:invalid, nil}}, inspect(raw)
      end
    end

    test "L2 refuses 0 and 9 tablatures" do
      assert Tablature.decode_list([], @max) == {:error, {:limit, 8}}

      nine = for n <- 1..9, do: tab(%{"label" => "V#{n}"})
      assert Tablature.decode_list(nine, @max) == {:error, {:limit, 8}}
    end

    test "L3 refuses one invalid 021 tablature among valid ones, naming it" do
      bad = tab(%{"label" => "Broken", "notes" => [[1, 1, 25, nil]]})

      assert Tablature.decode_list([tab(%{"label" => "A"}), bad], @max) ==
               {:error, {:invalid_named, "Broken"}}

      assert Tablature.decode_list(
               [
                 tab(%{"label" => "A"}),
                 tab(%{"label" => "B", "signature" => "2/4"})
               ],
               @max
             ) ==
               {:error, {:invalid_named, "B"}}
    end

    test "an unlabeled tablature is named by position in the locale" do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")

      assert Tablature.decode_list([tab(%{"label" => "A"}), tab()], @max) ==
               {:error, {:label_required, "Tablatura 2"}}
    end

    test "L3 names an unlabeled tablature by position" do
      assert Tablature.decode_list([tab(%{"measures" => 0})], @max) ==
               {:error, {:invalid_named, "Tablature 1"}}
    end

    test "L4 tempo hint is an integer in 40..240, never rounded or clamped" do
      for hint <- [39, 241, 1.5, "90", 0, -90, true] do
        assert Tablature.decode_list([tab(%{"label" => "A", "tempo_hint" => hint})], @max) ==
                 {:error, {:tempo_hint_range, "A"}},
               inspect(hint)
      end

      for hint <- [40, 240, nil] do
        assert {:ok, [%{tempo_hint: ^hint}]} =
                 Tablature.decode_list([tab(%{"tempo_hint" => hint})], @max)
      end
    end

    test "L5 label is at most 40 code points" do
      ok = String.duplicate("é", 40)
      assert {:ok, [%{label: ^ok}]} = Tablature.decode_list([tab(%{"label" => ok})], @max)

      long = String.duplicate("é", 41)

      assert Tablature.decode_list([tab(%{"label" => long})], @max) ==
               {:error, {:label_too_long, String.duplicate("é", 40) <> "…"}}
    end

    test "L5 counts the trimmed label" do
      padded = "  " <> String.duplicate("a", 40) <> "  "
      assert {:ok, [%{label: label}]} = Tablature.decode_list([tab(%{"label" => padded})], @max)
      assert String.length(label) == 40
    end

    test "L6 requires a label on every tablature when there are two or more" do
      assert Tablature.decode_list([tab(%{"label" => "A"}), tab()], @max) ==
               {:error, {:label_required, "Tablature 2"}}

      assert Tablature.decode_list([tab(%{"label" => ""}), tab(%{"label" => "B"})], @max) ==
               {:error, {:label_required, "Tablature 1"}}
    end

    test "L6 counts a space-only label as empty" do
      assert Tablature.decode_list([tab(%{"label" => "A"}), tab(%{"label" => "   "})], @max) ==
               {:error, {:label_required, "Tablature 2"}}
    end

    test "L7 refuses a duplicate label ignoring case and surrounding spaces" do
      list = [tab(%{"label" => "Legato"}), tab(%{"label" => "  lEGATO "})]
      assert Tablature.decode_list(list, @max) == {:error, {:label_duplicate, "lEGATO"}}
    end

    test "the first failing rule wins" do
      # L2 before L3
      nine = for n <- 1..9, do: tab(%{"label" => "V#{n}", "measures" => 0})
      assert Tablature.decode_list(nine, @max) == {:error, {:limit, 8}}

      # L3 before L4
      list = [tab(%{"label" => "A", "tempo_hint" => 10}), tab(%{"label" => "B", "measures" => 0})]
      assert Tablature.decode_list(list, @max) == {:error, {:invalid_named, "B"}}

      # L6 before L7
      list = [tab(%{"label" => "A"}), tab(%{"label" => "a"}), tab()]
      assert Tablature.decode_list(list, @max) == {:error, {:label_required, "Tablature 3"}}
    end
  end

  describe "default_label/2" do
    test "is the lowest free Variation N" do
      assert Tablature.default_label([], "en") == "Variation 1"
      assert Tablature.default_label([nil], "en") == "Variation 1"
      assert Tablature.default_label(["Variation 1"], "en") == "Variation 2"
      assert Tablature.default_label(["Variation 1", "Variation 3"], "en") == "Variation 2"
      assert Tablature.default_label(["  variation 1 ", "Legato"], "en") == "Variation 2"
    end

    test "is localized for pt-BR" do
      assert Tablature.default_label([], "pt-BR") == "Variação 1"
      assert Tablature.default_label(["Variação 1"], "pt_BR") == "Variação 2"
      assert Tablature.default_label(["Variation 1"], "pt-BR") == "Variação 1"
    end
  end

  describe "decode_list_at/2 (057)" do
    test "accepts up to the passed maximum and refuses beyond with the maximum" do
      for max <- [1, 3, 8] do
        within = for n <- 1..max, do: tab(%{"label" => "V#{n}"})
        beyond = for n <- 1..(max + 1), do: tab(%{"label" => "V#{n}"})

        assert {:ok, decoded} = Tablature.decode_list_at(within, max)
        assert length(decoded) == max
        assert Tablature.decode_list_at(beyond, max) == {:error, {:limit, max, nil}}

        assert Tablature.decode_list_at(Jason.encode!(beyond), max) ==
                 {:error, {:limit, max, nil}}
      end
    end

    test "an empty list is refused with the maximum" do
      assert Tablature.decode_list_at([], 5) == {:error, {:limit, 5, nil}}
    end

    test "the arity-1 versions no longer exist" do
      refute function_exported?(Tablature, :decode_list_at, 1)
      refute function_exported?(Tablature, :decode_list, 1)
      refute function_exported?(Tablature, :max_variations, 0)
    end
  end

  test "max_measures/0 is the safety limit" do
    assert Tablature.max_measures() == Entitlements.safety(:measures_per_tablature)
  end

  describe "put_tablatures/3" do
    test "puts the decoded list as embedded variations" do
      raw =
        Jason.encode!([
          tab(%{"label" => " A ", "tempo_hint" => 60, "notes" => [[1, 1, "x", nil]]}),
          tab(%{"label" => "B"})
        ])

      changeset = Exercise.put_tablatures(Ecto.Changeset.change(%Exercise{}), raw, @max)

      assert changeset.valid?

      assert [
               %TabVariation{
                 label: "A",
                 tempo_hint: 60,
                 notes: [%TabNote{muted: true, fret: nil}]
               },
               %TabVariation{label: "B", signature: "4/4", measures: 2, notes: []}
             ] = Ecto.Changeset.get_field(changeset, :tablatures)
    end

    test "adds a single error naming the tablature and changes nothing" do
      raw = Jason.encode!([tab(%{"label" => "A"}), tab(%{"label" => "B", "tempo_hint" => 241})])
      changeset = Exercise.put_tablatures(Ecto.Changeset.change(%Exercise{}), raw, @max)

      refute changeset.valid?
      assert changeset.errors == [tablatures: {"tablature.error.tempo_hint_range", [name: "B"]}]
      assert changeset.changes == %{}
    end

    test "limit and shape errors" do
      cs = Exercise.put_tablatures(Ecto.Changeset.change(%Exercise{}), "[]", @max)
      assert cs.errors == [tablatures: {"tablature.error.limit", [count: 8]}]

      cs = Exercise.put_tablatures(Ecto.Changeset.change(%Exercise{}), "oops", @max)
      assert cs.errors == [tablatures: {"tablature.error.invalid", []}]
    end
  end

  describe "has_notes?/1 and to_payload/1" do
    test "reports notes on a list, visible or hidden" do
      refute Tablature.has_notes?([])
      refute Tablature.has_notes?([variation(%{}), variation(%{label: "B"})])
      refute Tablature.has_notes?(%Exercise{})

      note = %TabNote{string: 1, position: 1, fret: 0, muted: false}
      assert Tablature.has_notes?([variation(%{}), variation(%{label: "B", notes: [note]})])
      assert Tablature.has_notes?(%Exercise{tablatures: [variation(%{notes: [note]})]})
    end

    test "builds the compact payload with every tablature" do
      exercise = %Exercise{
        tuning: :drop_d,
        tablatures: [
          variation(%{
            label: "Position 5",
            signature: "6/8",
            tempo_hint: 90,
            notes: [
              %TabNote{string: 1, position: 17, fret: 7, muted: false, technique: "h"},
              %TabNote{string: 3, position: 1, fret: 12, muted: false, technique: nil},
              %TabNote{string: 6, position: 2, fret: nil, muted: true, technique: nil}
            ]
          }),
          variation(%{label: "Legato", measures: 1})
        ]
      }

      assert Tablature.to_payload(exercise) == %{
               tuning: "drop_d",
               tablatures: [
                 %{
                   label: "Position 5",
                   signature: "6/8",
                   measures: 2,
                   tempo_hint: 90,
                   notes: [[3, 1, 12, nil], [6, 2, "x", nil], [1, 17, 7, "h"]]
                 },
                 %{label: "Legato", signature: "4/4", measures: 1, tempo_hint: nil, notes: []}
               ]
             }
    end
  end
end
