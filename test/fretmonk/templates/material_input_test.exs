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
      assert material.tablature.notes == []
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
      assert length(material.tablature.notes) == 4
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
