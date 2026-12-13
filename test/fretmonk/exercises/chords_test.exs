defmodule Fretmonk.Exercises.ChordsTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.Chords

  defp chord(overrides \\ %{}) do
    Map.merge(
      %{
        "name" => "Am",
        "starting_fret" => 1,
        "strings" => [
          %{"state" => "muted"},
          %{"state" => "open"},
          %{"state" => "fretted", "row" => 2, "finger" => 2},
          %{"state" => "fretted", "row" => 2, "finger" => 3},
          %{"state" => "fretted", "row" => 1, "finger" => 1},
          %{"state" => "open"}
        ],
        "barre" => nil
      },
      overrides
    )
  end

  # `x` muted, `0` open, otherwise the row (equal to the fret when starting at fret 1).
  defp shape(tab, start \\ 1) do
    strings =
      tab
      |> String.graphemes()
      |> Enum.map(fn
        "x" -> %{"state" => "muted"}
        "0" -> %{"state" => "open"}
        d -> %{"state" => "fretted", "row" => String.to_integer(d)}
      end)

    %{"starting_fret" => start, "strings" => strings}
  end

  defp strings_with(index, string), do: List.replace_at(chord()["strings"], index, string)

  defp valid?(overrides), do: Chords.valid_chord?(chord(overrides))

  test "limits" do
    assert Chords.max_chords() == 12
    assert Chords.max_name() == 30
  end

  describe "name" do
    test "trimmed 1..30 codepoints" do
      assert valid?(%{"name" => "A"})
      assert valid?(%{"name" => String.duplicate("é", 30)})
      refute valid?(%{"name" => String.duplicate("é", 31)})
      refute valid?(%{"name" => ""})
      refute valid?(%{"name" => "   "})
      refute valid?(%{"name" => 5})
    end
  end

  describe "starting_fret" do
    test "1..15 integer" do
      assert valid?(%{"starting_fret" => 15})
      refute valid?(%{"starting_fret" => 0})
      refute valid?(%{"starting_fret" => 16})
      refute valid?(%{"starting_fret" => 1.0})
      refute valid?(%{"starting_fret" => "1"})
    end
  end

  describe "strings" do
    test "exactly six" do
      refute valid?(%{"strings" => Enum.take(chord()["strings"], 5)})
      refute valid?(%{"strings" => chord()["strings"] ++ [%{"state" => "open"}]})
      refute valid?(%{"strings" => nil})
    end

    test "row 1..5 and finger 1..4 on fretted strings" do
      assert valid?(%{"strings" => strings_with(0, %{"state" => "fretted", "row" => 5})})
      refute valid?(%{"strings" => strings_with(0, %{"state" => "fretted", "row" => 6})})
      refute valid?(%{"strings" => strings_with(0, %{"state" => "fretted", "row" => 0})})
      refute valid?(%{"strings" => strings_with(0, %{"state" => "fretted"})})

      refute valid?(%{
               "strings" => strings_with(0, %{"state" => "fretted", "row" => 1, "finger" => 5})
             })

      refute valid?(%{
               "strings" => strings_with(0, %{"state" => "fretted", "row" => 1, "finger" => 0})
             })
    end

    test "row or finger on a muted or open string is rejected" do
      refute valid?(%{"strings" => strings_with(0, %{"state" => "muted", "row" => 1})})
      refute valid?(%{"strings" => strings_with(1, %{"state" => "open", "finger" => 1})})
    end

    test "unknown state or key is rejected" do
      refute valid?(%{"strings" => strings_with(0, %{"state" => "damped"})})

      refute valid?(%{
               "strings" => strings_with(0, %{"state" => "fretted", "row" => 1, "x" => 1})
             })
    end
  end

  describe "barre" do
    test "row 1..5, from 6..2" do
      assert valid?(%{"barre" => %{"row" => 1, "from" => 6}})
      assert valid?(%{"barre" => %{"row" => 5, "from" => 2}})
      refute valid?(%{"barre" => %{"row" => 0, "from" => 6}})
      refute valid?(%{"barre" => %{"row" => 6, "from" => 6}})
      refute valid?(%{"barre" => %{"row" => 1, "from" => 1}})
      refute valid?(%{"barre" => %{"row" => 1, "from" => 7}})
      refute valid?(%{"barre" => %{"row" => 1}})
      refute valid?(%{"barre" => %{"row" => 1, "from" => 6, "x" => 1}})
      refute valid?(%{"barre" => "yes"})
    end

    test "may share a row with fretted notes" do
      assert valid?(%{"barre" => %{"row" => 2, "from" => 6}})
    end
  end

  describe "something fretted or barre" do
    test "an all open/muted chord is invalid unless it has a barre" do
      blank = List.duplicate(%{"state" => "open"}, 6)
      refute valid?(%{"strings" => blank})
      assert valid?(%{"strings" => blank, "barre" => %{"row" => 1, "from" => 6}})
    end
  end

  describe "keys" do
    test "unknown keys rejected, missing barre allowed" do
      refute valid?(%{"extra" => 1})
      assert Chords.valid_chord?(Map.delete(chord(), "barre"))
      refute Chords.valid_chord?(Map.delete(chord(), "name"))
      refute Chords.valid_chord?("nope")
    end
  end

  describe "root and variation" do
    test "lists" do
      assert length(Chords.roots()) == 12
      assert length(Chords.variations()) == 16
      assert hd(Chords.roots()) == "C"
      assert List.last(Chords.variations()) == "5"
    end

    test "all 12 x 16 pairs are accepted" do
      for root <- Chords.roots(), variation <- Chords.variations() do
        assert valid?(%{"root" => root, "variation" => variation}),
               "#{root} #{variation} should be valid"
      end
    end

    test "a legacy chord without the pair stays valid, and nil/nil is the same as absent" do
      assert valid?(%{})
      assert valid?(%{"root" => nil, "variation" => nil})
    end

    test "half pairs and unknown values are rejected" do
      refute valid?(%{"root" => "A"})
      refute valid?(%{"variation" => "m"})
      refute valid?(%{"root" => "A", "variation" => nil})
      refute valid?(%{"root" => nil, "variation" => "m"})
      refute valid?(%{"root" => "Db", "variation" => "m"})
      refute valid?(%{"root" => "C♯", "variation" => "m"})
      refute valid?(%{"root" => "A", "variation" => "min"})
      refute valid?(%{"root" => 1, "variation" => "m"})
    end

    test "normalize keeps the pair and drops a nil pair" do
      assert [%{"root" => "A", "variation" => "m"}] =
               Chords.normalize([chord(%{"root" => "A", "variation" => "m"})])

      [plain] = Chords.normalize([chord(%{"root" => nil, "variation" => nil})])
      refute Map.has_key?(plain, "root")
      refute Map.has_key?(plain, "variation")
    end

    test "recognize matches the editor's checks (FR-025)" do
      assert Chords.recognize(shape("x02210")) == {"A", "m"}
      assert Chords.recognize(shape("332010")) == {"C", "maj"}
      assert Chords.recognize(shape("xx0212")) == {"D", "7"}
      assert Chords.recognize(shape("320003")) == {"G", "maj"}
      assert Chords.recognize(shape("x02010")) == {"A", "m7"}
      assert Chords.recognize(shape("xxxx1x")) == nil
    end

    test "recognize reads frets above the first through starting_fret" do
      # F barre 133211 drawn from fret 1; the same shape two frets up is G.
      assert Chords.recognize(shape("133211")) == {"F", "maj"}
      assert Chords.recognize(shape("133211", 3)) == {"G", "maj"}
    end

    test "backfill_roots fills legacy chords and keeps the rest" do
      legacy = chord()
      rooted = chord(%{"root" => "C", "variation" => "6"})
      odd = Map.put(shape("xxxx1x"), "name", "?")

      assert [%{"root" => "A", "variation" => "m"}, ^rooted, ^odd] =
               Chords.backfill_roots([legacy, rooted, odd])

      assert Enum.all?(Chords.backfill_roots([legacy]), &Chords.valid_chord?/1)
    end

    test "normalize is idempotent with the pair and the thumb" do
      thumb = strings_with(0, %{"state" => "fretted", "row" => 2, "finger" => "T"})

      once =
        Chords.normalize([chord(%{"root" => "E", "variation" => "m", "strings" => thumb})])

      assert Chords.normalize(once) == once
    end
  end

  describe "thumb finger" do
    test "\"T\" is accepted, other strings and numbers are not" do
      assert valid?(%{
               "strings" => strings_with(0, %{"state" => "fretted", "row" => 1, "finger" => "T"})
             })

      for bad <- ["t", 5, "1", 0, nil, "TT"] do
        refute valid?(%{
                 "strings" =>
                   strings_with(0, %{"state" => "fretted", "row" => 1, "finger" => bad})
               }),
               "finger #{inspect(bad)} should be rejected"
      end
    end
  end

  describe "decode/1" do
    test "nil and empty string give an empty list" do
      assert Chords.decode(nil) == {:ok, []}
      assert Chords.decode("") == {:ok, []}
      assert Chords.decode("[]") == {:ok, []}
    end

    test "accepts a JSON string and a list, normalizing" do
      raw = [chord(%{"name" => "  Am  "})]
      assert {:ok, [%{"name" => "Am"}]} = Chords.decode(raw)
      assert {:ok, [%{"name" => "Am"}]} = Chords.decode(Jason.encode!(raw))
    end

    test "fills barre nil and accepts atom keys" do
      assert {:ok, [%{"barre" => nil}]} = Chords.decode([Map.delete(chord(), "barre")])
      atoms = [%{name: "G", starting_fret: 1, strings: chord()["strings"], barre: nil}]
      assert {:ok, [%{"name" => "G"}]} = Chords.decode(atoms)
    end

    test "invalid json or shape" do
      assert Chords.decode("{") == {:error, :invalid}
      assert Chords.decode("{}") == {:error, :invalid}
      assert Chords.decode([chord(%{"name" => ""})]) == {:error, :invalid}
      assert Chords.decode(5) == {:error, :invalid}
    end

    test "12 chords pass, 13 are a limit error even when invalid" do
      assert {:ok, list} = Chords.decode(List.duplicate(chord(), 12))
      assert length(list) == 12
      assert Chords.decode(List.duplicate(chord(), 13)) == {:error, :limit}
      assert Chords.decode(List.duplicate(%{"bad" => 1}, 13)) == {:error, :limit}
    end
  end

  describe "normalize/1" do
    test "drops absent finger, trims, is idempotent" do
      once = Chords.normalize([chord(%{"name" => " Am "})])
      assert [%{"name" => "Am"}] = once
      assert Chords.normalize(once) == once
    end
  end

  describe "put_change/2" do
    test "puts, or adds the matching error" do
      base = {%{}, %{chords: {:array, :map}}} |> Ecto.Changeset.change()

      ok = Chords.put_change(base, [chord()])
      assert [%{"name" => "Am"}] = Ecto.Changeset.get_change(ok, :chords)

      assert [chords: {"chords.error.invalid", _}] = Chords.put_change(base, "{").errors

      assert [chords: {"chords.error.limit", _}] =
               Chords.put_change(base, List.duplicate(chord(), 13)).errors
    end
  end

  test "real_fret/2" do
    assert Chords.real_fret(chord(%{"starting_fret" => 3}), 2) == 4
    assert Chords.real_fret(chord(), 1) == 1
  end
end
