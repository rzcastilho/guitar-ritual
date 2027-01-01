defmodule Fretmonk.Exercises.ProMaterialTest do
  @moduledoc """
  Feature 069, FR-008 … FR-010 and R-12: the write rule of Pro material, tested on the
  changeset against an in-memory baseline (no database).
  """
  use ExUnit.Case, async: true

  import Fretmonk.ExercisesFixtures,
    only: [audio_attrs: 1, default_region: 1, fretboard_config: 1, valid_exercise_attrs: 1]

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.{AudioItem, Exercise, ProMaterial}

  @free Entitlements.for_tier(:free)
  @pro Entitlements.for_tier(:pro)

  defp audio_items(count) do
    for n <- 1..count//1 do
      %AudioItem{
        id: Ecto.UUID.generate(),
        position: n - 1,
        url: "https://audio.fretmonk.test/track-#{n}.mp3",
        start_seconds: 0,
        end_seconds: 60,
        name: "Audio #{n}",
        kind: :backing,
        loop: false
      }
    end
  end

  defp config(region, marks \\ []) do
    fretboard_config(%{"region" => default_region(region), "marks" => marks})
  end

  defp stored(opts \\ []) do
    %Exercise{
      name: "Stored",
      audio_items: Keyword.get(opts, :audio, audio_items(3)),
      fretboard: Keyword.get(opts, :fretboard, config(%{"kind" => "caged", "position" => 2}))
    }
  end

  defp attrs(extra), do: Map.merge(stringify(valid_exercise_attrs(%{})), stringify(extra))

  defp stringify(map), do: Map.new(map, fn {key, value} -> {to_string(key), value} end)

  defp save(baseline, extra, entitlements \\ @free) do
    Exercise.changeset(baseline, attrs(extra), entitlements)
  end

  defp errors(changeset, field), do: for({^field, {message, _}} <- changeset.errors, do: message)

  defp audio_params(items) do
    items
    |> Enum.with_index()
    |> Map.new(fn {item, index} ->
      {Integer.to_string(index),
       %{
         "url" => item.url,
         "start_seconds" => item.start_seconds,
         "end_seconds" => item.end_seconds,
         "name" => item.name,
         "kind" => Atom.to_string(item.kind),
         "loop" => item.loop
       }}
    end)
  end

  describe "project/1" do
    test "nil and a Blank diagram project to nothing" do
      empty = %{audio: [], region: :whole, marks: MapSet.new()}

      assert ProMaterial.project(nil) == empty
      assert ProMaterial.project(%Exercise{fretboard: nil}) == empty
    end

    test "whole-neck settings are ignored" do
      a = %Exercise{fretboard: config(%{"kind" => "whole", "from" => 2, "to" => 9})}
      b = %Exercise{fretboard: config(%{"kind" => "whole", "from" => 0, "to" => 17})}

      assert ProMaterial.project(a).region == :whole
      assert ProMaterial.project(a) == ProMaterial.project(b)
    end

    test "each region kind keeps only its own settings" do
      assert ProMaterial.project(%Exercise{fretboard: config(%{"kind" => "frets"})}).region ==
               {:frets, 0, 17}

      assert ProMaterial.project(%Exercise{fretboard: config(%{"kind" => "caged"})}).region ==
               {:caged, "E", 1}

      assert ProMaterial.project(%Exercise{fretboard: config(%{"kind" => "nps"})}).region ==
               {:nps, 1}
    end

    test "audio follows position order and marks are a set" do
      [first, second | _] = audio_items(3)
      shuffled = %Exercise{audio_items: [%{second | position: 1}, %{first | position: 0}]}

      assert [{url, _, _, _, _, _} | _] = ProMaterial.project(shuffled).audio
      assert url == first.url

      marks = [
        %{"string" => 6, "fret" => 3, "type" => "root"},
        %{"string" => 5, "fret" => 5, "type" => "note"}
      ]

      assert ProMaterial.project(%Exercise{fretboard: config(%{}, marks)}).marks ==
               ProMaterial.project(%Exercise{fretboard: config(%{}, Enum.reverse(marks))}).marks
    end
  end

  describe "audio on Free" do
    test "an identical re-send is accepted, whatever the key order or format" do
      baseline = stored()
      cs = save(baseline, %{"audio_items" => audio_params(baseline.audio_items)})

      assert errors(cs, :audio_items) == []
    end

    test "removing one or every entry is accepted" do
      baseline = stored()
      [first, _second, third] = baseline.audio_items

      assert errors(
               save(baseline, %{"audio_items" => audio_params([first, third])}),
               :audio_items
             ) ==
               []

      assert errors(save(baseline, %{"audio_items" => %{}}), :audio_items) == []
    end

    test "adding an entry is refused" do
      baseline = stored(audio: audio_items(1))
      cs = save(baseline, %{"audio_items" => audio_params(audio_items(2))})

      assert "pro.error.audio_changed" in errors(cs, :audio_items)
      refute cs.valid?
    end

    test "editing any field of an entry is refused" do
      baseline = stored()

      edits = [
        {"url", "https://audio.fretmonk.test/other.mp3"},
        {"start_seconds", 5},
        {"end_seconds", 90},
        {"name", "Renamed"},
        {"kind", "reference"},
        {"loop", true}
      ]

      for {field, value} <- edits do
        params = baseline.audio_items |> audio_params() |> put_in(["1", field], value)
        cs = save(baseline, %{"audio_items" => params})

        assert errors(cs, :audio_items) == ["pro.error.audio_changed"], "#{field} must be refused"
      end
    end

    test "reordering is refused" do
      baseline = stored()
      params = baseline.audio_items |> Enum.reverse() |> audio_params()

      assert errors(save(baseline, %{"audio_items" => params}), :audio_items) ==
               ["pro.error.audio_changed"]
    end

    test "absent audio params leave the stored list and pass" do
      assert errors(save(stored(), %{}), :audio_items) == []
    end

    test "random removals pass and random reorders are refused" do
      :rand.seed(:exsss, {69, 4, 2})
      baseline = stored(audio: audio_items(6))

      for _ <- 1..40 do
        kept = Enum.filter(baseline.audio_items, fn _ -> :rand.uniform() > 0.4 end)
        assert errors(save(baseline, %{"audio_items" => audio_params(kept)}), :audio_items) == []

        shuffled = Enum.shuffle(baseline.audio_items)

        if shuffled != baseline.audio_items do
          assert errors(save(baseline, %{"audio_items" => audio_params(shuffled)}), :audio_items) ==
                   ["pro.error.audio_changed"]
        end
      end
    end
  end

  describe "fretboard on Free" do
    defp board(region, marks \\ []), do: %{"fretboard" => Jason.encode!(config(region, marks))}

    test "the same diagram in another scale, root or chord is accepted" do
      baseline = stored()
      moved = baseline.fretboard |> Map.merge(%{"root" => 5, "scale" => "minor"})

      cs = save(baseline, %{"fretboard" => Jason.encode!(moved)})

      assert errors(cs, :fretboard) == []
    end

    test "resetting the region to the whole neck is accepted" do
      cs = save(stored(), board(%{"kind" => "whole"}))

      assert errors(cs, :fretboard) == []
    end

    test "clearing the diagram is accepted" do
      cs = save(stored(), %{"fretboard" => "blank"})

      assert errors(cs, :fretboard) == []
    end

    test "changing a CAGED region is refused" do
      cs = save(stored(), board(%{"kind" => "caged", "position" => 3}))

      assert "pro.error.caged_changed" in errors(cs, :fretboard)

      cs = save(stored(), board(%{"kind" => "caged", "shape" => "A", "position" => 2}))

      assert "pro.error.caged_changed" in errors(cs, :fretboard)
    end

    test "adding a region of the other kinds is refused" do
      cs = save(stored(), board(%{"kind" => "frets", "from" => 3, "to" => 8}))
      assert errors(cs, :fretboard) == ["pro.error.region_changed"]

      cs = save(stored(), board(%{"kind" => "nps", "position" => 4}))
      assert errors(cs, :fretboard) == ["pro.error.region_changed"]
    end

    test "a stored frets region is kept, a changed one refused" do
      baseline = stored(fretboard: config(%{"kind" => "frets", "from" => 3, "to" => 8}))

      assert errors(
               save(baseline, board(%{"kind" => "frets", "from" => 3, "to" => 8})),
               :fretboard
             ) ==
               []

      assert errors(
               save(baseline, board(%{"kind" => "frets", "from" => 3, "to" => 9})),
               :fretboard
             ) ==
               ["pro.error.region_changed"]
    end

    test "the dormant settings of a whole neck do not count" do
      baseline = stored(fretboard: config(%{"kind" => "whole", "from" => 0, "to" => 17}))
      cs = save(baseline, board(%{"kind" => "whole", "from" => 4, "to" => 9}))

      assert errors(cs, :fretboard) == []
    end

    test "removing marks is accepted, adding, moving or retyping one is refused" do
      mark = %{"string" => 6, "fret" => 3, "type" => "root"}
      other = %{"string" => 5, "fret" => 5, "type" => "note"}
      baseline = stored(fretboard: config(%{"kind" => "whole"}, [mark, other]))
      whole = %{"kind" => "whole"}

      assert errors(save(baseline, board(whole, [other, mark])), :fretboard) == []
      assert errors(save(baseline, board(whole, [mark])), :fretboard) == []
      assert errors(save(baseline, board(whole, [])), :fretboard) == []

      added = %{"string" => 4, "fret" => 2, "type" => "note"}
      moved = %{mark | "fret" => 4}
      retyped = %{mark | "type" => "fifth"}

      for marks <- [[mark, other, added], [moved, other], [retyped, other]] do
        assert errors(save(baseline, board(whole, marks)), :fretboard) ==
                 ["pro.error.drawing_changed"]
      end
    end

    test "a new exercise with no baseline refuses any Pro material" do
      cs =
        Exercise.changeset(
          %Exercise{},
          attrs(%{"audio_items" => audio_attrs(1)}),
          @free,
          nil
        )

      assert "pro.error.audio_changed" in errors(cs, :audio_items)
    end
  end

  describe "on Pro" do
    test "every check is a no-op" do
      baseline = stored()

      cs =
        save(
          baseline,
          Map.merge(
            %{"audio_items" => audio_attrs(5)},
            board(%{"kind" => "nps", "position" => 4}, [
              %{"string" => 1, "fret" => 1, "type" => "note"}
            ])
          ),
          @pro
        )

      assert errors(cs, :audio_items) == []
      assert errors(cs, :fretboard) == []
    end
  end
end
