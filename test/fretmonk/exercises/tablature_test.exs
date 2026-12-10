defmodule Fretmonk.Exercises.TablatureTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.{Exercise, TabNote, Tablature}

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

  describe "put_changes/2" do
    test "puts sorted notes and the signature on the changeset" do
      raw = ~s({"signature":"3/4","measures":3,"notes":[[2,5,3,null],[1,5,0,"/"],[1,1,"x",null]]})
      changeset = Tablature.put_changes(Ecto.Changeset.change(%Exercise{}), raw)

      assert changeset.valid?
      assert Ecto.Changeset.get_field(changeset, :tab_signature) == "3/4"
      assert Ecto.Changeset.get_field(changeset, :tab_measures) == 3

      assert [
               %TabNote{string: 1, position: 1, muted: true, fret: nil},
               %TabNote{string: 1, position: 5, fret: 0, technique: "/"},
               %TabNote{string: 2, position: 5, fret: 3, technique: nil}
             ] = Ecto.Changeset.get_field(changeset, :tab_notes)
    end

    test "adds a single error for an invalid value and changes nothing" do
      changeset =
        Tablature.put_changes(Ecto.Changeset.change(%Exercise{}), ~s({"signature":"9/9"}))

      refute changeset.valid?
      assert changeset.errors == [tablature: {"tablature.error.invalid", []}]
      assert changeset.changes == %{}
    end
  end

  describe "has_notes?/1 and to_payload/1" do
    test "reports notes and builds the compact payload" do
      blank = %Exercise{}
      refute Tablature.has_notes?(blank)

      exercise = %Exercise{
        tuning: :drop_d,
        tab_signature: "6/8",
        tab_measures: 2,
        tab_notes: [
          %TabNote{string: 3, position: 1, fret: 12, muted: false, technique: nil},
          %TabNote{string: 6, position: 2, fret: nil, muted: true, technique: nil},
          %TabNote{string: 1, position: 17, fret: 7, muted: false, technique: "h"}
        ]
      }

      assert Tablature.has_notes?(exercise)

      assert Tablature.to_payload(exercise) == %{
               tuning: "drop_d",
               signature: "6/8",
               measures: 2,
               notes: [[3, 1, 12, nil], [6, 2, "x", nil], [1, 17, 7, "h"]]
             }
    end
  end
end
