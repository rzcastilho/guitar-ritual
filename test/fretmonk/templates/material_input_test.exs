defmodule Fretmonk.Templates.MaterialInputTest do
  use ExUnit.Case, async: true

  import Fretmonk.TemplateMaterialFixtures

  alias Fretmonk.Templates.MaterialInput

  defp problems(item), do: item |> MaterialInput.validate() |> elem(1)
  defp codes(item), do: item |> problems() |> Enum.map(&{&1.field, &1.code})

  describe "valid material" do
    test "absent fields give the defaults" do
      assert {material, []} = MaterialInput.validate(%{})
      assert material.clips == []
      assert material.audio_items == []
      assert material.fretboard == nil
      assert material.tuning == :standard
      assert [%{label: nil, tempo_hint: nil, notes: []}] = material.tablatures
    end

    test "null and empty lists mean no material" do
      item = %{"clips" => nil, "audio_items" => [], "tablature" => nil, "fretboard" => nil}
      assert {_, []} = MaterialInput.validate(item)
    end

    test "full material is normalized" do
      item = %{
        "tuning" => "drop_d",
        "clips" => [clip_attrs(%{"name" => "  Shape E  "})],
        "audio_items" => [audio_attrs(%{"kind" => nil})],
        "tablature" => tablature_attrs(),
        "fretboard" => fretboard_attrs()
      }

      assert {material, []} = MaterialInput.validate(item)
      assert material.tuning == :drop_d
      assert [%{video_id: "dQw4w9WgXcQ", name: "Shape E", loop: true}] = material.clips
      assert [%{kind: :backing, url: "https://example.com/" <> _}] = material.audio_items
      assert [%{label: nil, tempo_hint: nil, notes: notes}] = material.tablatures
      assert length(notes) == 4
      assert is_map(material.fretboard)
    end
  end

  describe "invalid material" do
    test "three errors are reported together" do
      bad = clip_attrs(%{"start_seconds" => 50, "end_seconds" => 40})

      item = %{
        "clips" => [bad | List.duplicate(clip_attrs(), 20)],
        "tablature" => tablature_attrs(%{"measures" => 17})
      }

      assert Enum.sort(codes(item)) ==
               [
                 {"clips", "clips_invalid"},
                 {"clips.0.end_seconds", "end_after_start"},
                 {"tablature", "tablature_invalid"}
               ]
    end

    test "the first 20 entries are still checked when there are more" do
      clips = [
        clip_attrs(%{"end_seconds" => 1, "start_seconds" => 5}) | List.duplicate(clip_attrs(), 20)
      ]

      assert codes(%{"clips" => clips, "tablature" => tablature_attrs(%{"measures" => 17})}) ==
               [
                 {"clips", "clips_invalid"},
                 {"clips.0.end_seconds", "end_after_start"},
                 {"tablature", "tablature_invalid"}
               ]
    end

    test "shape of the lists" do
      assert codes(%{"clips" => "x"}) == [{"clips", "clips_invalid"}]
      assert codes(%{"audio_items" => %{}}) == [{"audio_items", "audio_items_invalid"}]
      assert codes(%{"clips" => ["x"]}) == [{"clips.0", "item_invalid"}]
      assert codes(%{"audio_items" => [1]}) == [{"audio_items.0", "item_invalid"}]
    end

    test "clip fields" do
      assert codes(%{"clips" => [clip_attrs(%{"url" => "https://example.com/x"})]}) ==
               [{"clips.0.url", "link_invalid"}]

      assert codes(%{"clips" => [Map.delete(clip_attrs(), "url")]}) ==
               [{"clips.0.url", "link_invalid"}]

      assert codes(%{"clips" => [clip_attrs(%{"url" => 5})]}) == [{"clips.0.url", "link_invalid"}]

      assert codes(%{"clips" => [clip_attrs(%{"bogus" => 1})]}) == [
               {"clips.0.bogus", "field_unknown"}
             ]

      assert codes(%{"clips" => [clip_attrs(%{"loop" => "yes"})]}) == [
               {"clips.0.loop", "loop_invalid"}
             ]

      assert codes(%{"clips" => [clip_attrs(%{"name" => 5})]}) == [
               {"clips.0.name", "item_invalid"}
             ]

      assert codes(%{"clips" => [clip_attrs(%{"name" => String.duplicate("a", 101)})]}) ==
               [{"clips.0.name", "name_too_long"}]

      assert codes(%{"clips" => [clip_attrs(%{"end_seconds" => 43_201})]}) ==
               [{"clips.0.end_seconds", "time_invalid"}]

      assert codes(%{"clips" => [clip_attrs(%{"start_seconds" => -1, "end_seconds" => 5})]}) ==
               [{"clips.0.start_seconds", "time_invalid"}]
    end

    test "times must be JSON integers" do
      assert codes(%{"clips" => [clip_attrs(%{"start_seconds" => "90"})]}) ==
               [{"clips.0.start_seconds", "time_invalid"}]

      assert codes(%{"audio_items" => [audio_attrs(%{"end_seconds" => "1:30"})]}) ==
               [{"audio_items.0.end_seconds", "time_invalid"}]

      assert codes(%{"clips" => [clip_attrs(%{"start_seconds" => 1.5})]}) ==
               [{"clips.0.start_seconds", "time_invalid"}]
    end

    test "audio fields" do
      assert codes(%{"audio_items" => [audio_attrs(%{"url" => "http://example.com/a.mp3"})]}) ==
               [{"audio_items.0.url", "link_invalid"}]

      assert codes(%{"audio_items" => [audio_attrs(%{"url" => String.duplicate("a", 2049)})]}) ==
               [{"audio_items.0.url", "link_invalid"}]

      assert codes(%{"audio_items" => [Map.delete(audio_attrs(), "url")]}) ==
               [{"audio_items.0.url", "link_invalid"}]

      assert codes(%{"audio_items" => [audio_attrs(%{"kind" => "other"})]}) ==
               [{"audio_items.0.kind", "kind_invalid"}]

      assert codes(%{"audio_items" => [audio_attrs(%{"start_seconds" => 9, "end_seconds" => 9})]}) ==
               [{"audio_items.0.end_seconds", "end_after_start"}]
    end

    test "tablature, fretboard and tuning" do
      assert codes(%{"tablature" => "blank"}) == [{"tablature", "tablature_invalid"}]

      assert codes(%{"tablature" => tablature_attrs(%{"signature" => "5/4"})}) == [
               {"tablature", "tablature_invalid"}
             ]

      assert codes(%{"tablature" => tablature_attrs(%{"extra" => 1})}) == [
               {"tablature", "tablature_invalid"}
             ]

      assert codes(%{"fretboard" => "blank"}) == [{"fretboard", "fretboard_invalid"}]
      assert codes(%{"fretboard" => %{"mode" => "nope"}}) == [{"fretboard", "fretboard_invalid"}]
      assert codes(%{"tuning" => "open_g"}) == [{"tuning", "tuning_invalid"}]
      assert codes(%{"tuning" => 1}) == [{"tuning", "tuning_invalid"}]
    end

    test "tablatures: the list shape and the legacy shape" do
      item = %{"tablatures" => tablatures_attrs([%{"label" => "  Up "}, %{"label" => "Down"}])}
      assert {material, []} = MaterialInput.validate(item)
      assert [%{label: "Up"}, %{label: "Down"}] = material.tablatures

      assert {material, []} = MaterialInput.validate(%{"tablature" => tablature_attrs()})
      assert [%{label: nil, tempo_hint: nil, notes: [_ | _]}] = material.tablatures

      assert {material, []} = MaterialInput.validate(%{"tablatures" => tablatures_attrs([%{}])})
      assert [%{label: nil}] = material.tablatures
    end

    test "tablatures: every problem names the field and has its own code" do
      one = fn overrides -> tablatures_attrs([overrides]) end
      two = fn a, b -> tablatures_attrs([a, b]) end

      assert codes(%{"tablature" => tablature_attrs(), "tablatures" => one.(%{})}) ==
               [{"tablature", "tablature_conflict"}]

      assert codes(%{"tablatures" => []}) == [{"tablatures", "tablature_limit"}]

      assert codes(%{"tablatures" => List.duplicate(hd(one.(%{"label" => "A"})), 9)}) ==
               [{"tablatures", "tablature_limit"}]

      assert codes(%{"tablatures" => "x"}) == [{"tablatures", "tablature_invalid"}]

      assert codes(%{"tablatures" => two.(%{"label" => "A"}, %{"label" => nil})}) ==
               [{"tablatures", "tablature_label"}]

      assert codes(%{
               "tablatures" => two.(%{"label" => "A"}, %{"label" => String.duplicate("x", 41)})
             }) ==
               [{"tablatures", "tablature_label"}]

      assert codes(%{"tablatures" => two.(%{"label" => "A"}, %{"label" => " a "})}) ==
               [{"tablatures", "tablature_label_duplicate"}]

      for hint <- [39, 241, 1.5, "90"] do
        assert codes(%{"tablatures" => one.(%{"tempo_hint" => hint})}) ==
                 [{"tablatures", "tablature_tempo_hint"}]
      end

      assert {_, []} = MaterialInput.validate(%{"tablatures" => one.(%{"tempo_hint" => 40})})
      assert {_, []} = MaterialInput.validate(%{"tablatures" => one.(%{"tempo_hint" => 240})})

      assert codes(%{
               "tablatures" => two.(%{"label" => "A"}, %{"label" => "B", "signature" => "5/4"})
             }) ==
               [{"tablatures", "tablature_invalid"}]
    end

    test "tablatures: a problem names the position, not the submitted label" do
      item = %{"tablatures" => tablatures_attrs([%{"label" => "SECRET"}, %{"label" => "secret"}])}
      assert [%{message: message}] = problems(item)
      assert message =~ "2"
      refute message =~ "SECRET"
      refute message =~ "secret"
    end

    test "messages never echo submitted values" do
      item = %{
        "clips" => [clip_attrs(%{"url" => "SECRET-LINK", "name" => 5})],
        "audio_items" => [audio_attrs(%{"url" => "SECRET-URL", "kind" => "SECRET-KIND"})],
        "tuning" => "SECRET-TUNING"
      }

      for %{message: message} <- problems(item) do
        refute message =~ "SECRET"
      end
    end
  end
end
