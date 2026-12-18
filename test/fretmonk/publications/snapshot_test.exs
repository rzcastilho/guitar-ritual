defmodule Fretmonk.Publications.SnapshotTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.TabNote
  alias Fretmonk.Publications.Snapshot

  @form %{title: "Week", description: "Warm-ups", level: "beginner", topics: ["scales"]}

  defp exercise(id, attrs \\ %{}) do
    Map.merge(
      %{
        id: id,
        name: "Exercise #{id}",
        category: :technique,
        default_duration_minutes: 10,
        default_start_bpm: 60,
        default_target_bpm: 90,
        instructions: "Play slowly",
        tuning: :standard,
        tab_signature: "4/4",
        tab_measures: 2,
        tab_notes: [],
        fretboard: nil,
        clips: [],
        audio_items: [],
        # fields that must never reach the document
        user_id: "owner-secret",
        template_id: "template-secret",
        lock_version: 7
      },
      attrs
    )
  end

  defp block(exercise_id, day, position, attrs \\ %{}) do
    Map.merge(
      %{
        day: day,
        position: position,
        duration_minutes: 15,
        start_bpm: 60,
        target_bpm: 90,
        tools: [:metronome],
        exercise_id: exercise_id,
        id: "block-secret",
        notes: "my private notes",
        plan_id: "plan-secret"
      },
      attrs
    )
  end

  describe "build/2" do
    test "an empty plan has no blocks" do
      assert Snapshot.build([], [exercise("a")]) == {:error, :no_blocks}
    end

    test "keeps only allow-listed fields (notes, ids, owner never appear)" do
      note = %TabNote{string: 1, position: 0, fret: 3, muted: false, technique: nil}

      assert {:ok, document} =
               Snapshot.build(
                 [block("a", 1, 0)],
                 [exercise("a", %{tab_notes: [note], email: "someone@example.com"})]
               )

      encoded = inspect(document, limit: :infinity)

      secrets = [
        "my private notes",
        "block-secret",
        "plan-secret",
        "owner-secret",
        "template-secret",
        "someone@example.com"
      ]

      for secret <- secrets do
        refute encoded =~ secret
      end

      assert %{"v" => 1, "blocks" => [%{"exercise" => "1"}], "exercises" => [%{"ref" => "1"}]} =
               document

      assert [%{"fret" => 3, "string" => 1}] = hd(document["exercises"])["tab_notes"]
    end

    test "orders blocks, renumbers positions and refs in first-use order, one entry per exercise" do
      blocks = [block("b", 2, 5), block("a", 1, 3), block("b", 1, 9), block("a", 2, 7)]

      assert {:ok, document} = Snapshot.build(blocks, [exercise("a"), exercise("b")])

      assert [
               %{"day" => 1, "position" => 0, "exercise" => "1"},
               %{"day" => 1, "position" => 1, "exercise" => "2"},
               %{"day" => 2, "position" => 0, "exercise" => "2"},
               %{"day" => 2, "position" => 1, "exercise" => "1"}
             ] = Enum.map(document["blocks"], &Map.take(&1, ["day", "position", "exercise"]))

      assert ["Exercise a", "Exercise b"] = Enum.map(document["exercises"], & &1["name"])
    end

    test "an invalid video id names the exercise" do
      bad =
        exercise("a", %{
          name: "Bad clip",
          clips: [
            %{video_id: "nope", start_seconds: nil, end_seconds: nil, name: nil, loop: false}
          ]
        })

      assert Snapshot.build([block("a", 1, 0)], [bad]) == {:error, {:invalid_media, "Bad clip"}}
    end

    test "a non-https audio link names the exercise" do
      bad =
        exercise("a", %{
          name: "Bad audio",
          audio_items: [
            %{
              url: "http://example.com/a.mp3",
              start_seconds: nil,
              end_seconds: nil,
              name: nil,
              kind: :backing,
              loop: false
            }
          ]
        })

      assert Snapshot.build([block("a", 1, 0)], [bad]) == {:error, {:invalid_media, "Bad audio"}}
    end

    test "valid media is kept" do
      good =
        exercise("a", %{
          clips: [
            %{video_id: "dQw4w9WgXcQ", start_seconds: 1, end_seconds: 9, name: "c", loop: true}
          ],
          audio_items: [
            %{
              url: "https://example.com/a.mp3",
              start_seconds: nil,
              end_seconds: nil,
              name: nil,
              kind: :reference,
              loop: false
            }
          ]
        })

      assert {:ok, %{"exercises" => [%{"clips" => [clip], "audio" => [audio]}]}} =
               Snapshot.build([block("a", 1, 0)], [good])

      assert %{"video_id" => "dQw4w9WgXcQ", "loop" => true} = clip
      assert %{"url" => "https://example.com/a.mp3", "kind" => "reference"} = audio
    end

    test "media of an exercise no block uses is not checked" do
      unused =
        exercise("z", %{
          clips: [
            %{video_id: "nope", start_seconds: nil, end_seconds: nil, name: nil, loop: false}
          ]
        })

      assert {:ok, %{"exercises" => [%{"ref" => "1"}]}} =
               Snapshot.build([block("a", 1, 0)], [exercise("a"), unused])
    end
  end

  describe "detail/1 and summary/1" do
    setup do
      blocks = [block("a", 1, 0), block("b", 1, 1, %{duration_minutes: 30}), block("a", 3, 0)]
      {:ok, document} = Snapshot.build(blocks, [exercise("a"), exercise("b")])
      {:ok, document: document}
    end

    test "derive study days and weekly minutes", %{document: document} do
      assert %{study_days: 2, weekly_minutes: 60} = Snapshot.summary(document)
    end

    test "read model has blocks, exercises and totals", %{document: document} do
      detail = Snapshot.detail(document)

      assert %{study_days: 2, weekly_minutes: 60, totals: %{week_minutes: 60, study_days: 2}} =
               detail

      assert [%{template: %{key: "1", category: :technique}, tools: [:metronome]} | _] =
               detail.blocks

      assert [%{key: "1", material: %{clips: 0, tablature?: false, fretboard?: false}}, _] =
               detail.exercises
    end

    test "survives a JSON round trip", %{document: document} do
      round_tripped = document |> Jason.encode!() |> Jason.decode!()
      assert Snapshot.detail(round_tripped) == Snapshot.detail(document)
    end
  end

  describe "digest/2" do
    setup do
      {:ok, document} = Snapshot.build([block("a", 1, 0)], [exercise("a")])
      {:ok, document: document}
    end

    test "is deterministic", %{document: document} do
      assert Snapshot.digest(document, @form) == Snapshot.digest(document, @form)
      assert byte_size(Snapshot.digest(document, @form)) == 32
    end

    test "changes with each form value and with the content", %{document: document} do
      base = Snapshot.digest(document, @form)

      for change <- [
            %{title: "Other"},
            %{description: "Other"},
            %{level: "advanced"},
            %{topics: ["scales", "chords"]}
          ] do
        refute Snapshot.digest(document, Map.merge(@form, change)) == base
      end

      {:ok, other} = Snapshot.build([block("a", 1, 0, %{duration_minutes: 20})], [exercise("a")])
      refute Snapshot.digest(other, @form) == base
    end
  end

  describe "legacy fretboard_scales tool" do
    test "build/3 drops it from block tools" do
      {:ok, document} =
        Snapshot.build(
          [block("e1", 1, 0, %{tools: [:fretboard_scales, :tuner, :metronome]})],
          [exercise("e1")]
        )

      assert [%{"tools" => ["metronome", "tuner"]}] = Snapshot.normalize(document)["blocks"]
    end

    test "readable/1 drops it from a stored document" do
      stored = %{"blocks" => [%{"tools" => ["fretboard_scales", "recorder"]}, %{"tools" => []}]}

      assert %{"blocks" => [%{"tools" => ["recorder"]}, %{"tools" => []}]} =
               Snapshot.readable(stored)
    end
  end

  describe "note_reader tool" do
    @all_tools [:note_reader, :recorder, :tuner, :metronome]

    test "build/3 omits it and keeps the tuner and recorder" do
      {:ok, document} =
        Snapshot.build([block("e1", 1, 0, %{tools: @all_tools})], [exercise("e1")])

      assert [%{"tools" => ["metronome", "tuner", "recorder"]}] =
               Snapshot.normalize(document)["blocks"]
    end

    test "readable/1 drops it from a stored document" do
      stored = %{
        "blocks" => [
          %{"tools" => ["note_reader", "tuner", "recorder"]},
          %{"tools" => ["note_reader"]}
        ]
      }

      assert %{"blocks" => [%{"tools" => ["tuner", "recorder"]}, %{"tools" => []}]} =
               Snapshot.readable(stored)
    end

    test "detail/1 omits it from a stored document" do
      {:ok, document} = Snapshot.build([block("e1", 1, 0)], [exercise("e1")])

      stored =
        update_in(document, ["blocks", Access.at(0), "tools"], &["note_reader" | &1])
        |> Jason.encode!()
        |> Jason.decode!()

      assert %{blocks: [%{tools: [:metronome]}]} = Snapshot.detail(stored)
    end

    test "toggling it does not change the fingerprint" do
      {:ok, without} =
        Snapshot.build([block("e1", 1, 0, %{tools: [:metronome]})], [exercise("e1")])

      {:ok, with_reader} =
        Snapshot.build([block("e1", 1, 0, %{tools: [:metronome, :note_reader]})], [exercise("e1")])

      assert Snapshot.digest(with_reader, @form) == Snapshot.digest(without, @form)
    end
  end
end
