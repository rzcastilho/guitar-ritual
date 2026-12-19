defmodule Fretmonk.Publications.SnapshotTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.{TabNote, TabVariation}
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
        tablatures: [%TabVariation{}],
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
                 [
                   exercise("a", %{
                     tablatures: [%TabVariation{notes: [note]}],
                     email: "someone@example.com"
                   })
                 ]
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

  describe "tablatures (049)" do
    defp built(tablatures) do
      {:ok, document} =
        Snapshot.build([block("a", 1, 0)], [exercise("a", %{tablatures: tablatures})])

      hd(document["exercises"])
    end

    @note %TabNote{string: 1, position: 1, fret: 3, muted: false, technique: "h"}

    test "one unlabeled tablature without a hint keeps the legacy keys, byte for byte" do
      doc = built([%TabVariation{signature: "3/4", measures: 3, notes: [@note]}])

      assert doc["tab_signature"] == "3/4"
      assert doc["tab_measures"] == 3

      assert doc["tab_notes"] == [
               %{
                 "string" => 1,
                 "position" => 1,
                 "fret" => 3,
                 "muted" => false,
                 "technique" => "h"
               }
             ]

      refute Map.has_key?(doc, "tablatures")
    end

    test "the document of a plan with one default tablature is unchanged by the feature" do
      doc = built([%TabVariation{}])

      assert Map.take(doc, ["tab_signature", "tab_measures", "tab_notes", "tablatures"]) ==
               %{"tab_signature" => "4/4", "tab_measures" => 2, "tab_notes" => []}
    end

    test "a label, a tempo hint or several tablatures write the list without the legacy keys" do
      for list <- [
            [%TabVariation{label: "Legato"}],
            [%TabVariation{tempo_hint: 90}],
            [
              %TabVariation{label: "A", notes: [@note]},
              %TabVariation{label: "B", tempo_hint: 100}
            ]
          ] do
        doc = built(list)
        refute Map.has_key?(doc, "tab_signature")
        refute Map.has_key?(doc, "tab_measures")
        refute Map.has_key?(doc, "tab_notes")

        assert Enum.map(doc["tablatures"], &{&1["label"], &1["tempo_hint"]}) ==
                 Enum.map(list, &{&1.label, &1.tempo_hint})
      end

      assert [%{"label" => "A", "notes" => [%{"fret" => 3}]}, %{"label" => "B", "notes" => []}] =
               built([%TabVariation{label: "A", notes: [@note]}, %TabVariation{label: "B"}])[
                 "tablatures"
               ]
    end

    test "template/1 reads both shapes as a list of variations, through a JSON round trip" do
      legacy = built([%TabVariation{measures: 4, notes: [@note]}])

      multi =
        built([
          %TabVariation{label: "A", tempo_hint: 80, notes: [@note]},
          %TabVariation{label: "B", signature: "6/8"}
        ])

      roundtrip = &(&1 |> Jason.encode!() |> Jason.decode!())

      assert [%TabVariation{label: nil, tempo_hint: nil, measures: 4, notes: [%TabNote{fret: 3}]}] =
               Snapshot.template(roundtrip.(legacy)).tablatures

      assert [
               %TabVariation{label: "A", tempo_hint: 80, notes: [%TabNote{technique: "h"}]},
               %TabVariation{label: "B", signature: "6/8", notes: []}
             ] = Snapshot.template(roundtrip.(multi)).tablatures

      assert Snapshot.template(roundtrip.(multi)).material.tablature?
    end

    test "a document published before the feature still loads, and tablature? reads any note" do
      old =
        built([%TabVariation{notes: [@note]}])
        |> Map.take(
          ~w(ref name category tuning clips audio fretboard instructions default_duration_minutes default_start_bpm default_target_bpm tab_signature tab_measures tab_notes)
        )

      assert [%{"notes" => [_], "label" => nil, "tempo_hint" => nil}] = Snapshot.tablatures(old)
      assert Snapshot.template(old).material.tablature?

      blank_multi = built([%TabVariation{label: "A"}, %TabVariation{label: "B"}])
      refute Snapshot.template(blank_multi).material.tablature?
    end

    test "a plan of unlabeled single tablatures yields the document and digest of before the feature" do
      written = [%TabVariation{signature: "3/4", measures: 3, notes: [@note]}]

      {:ok, document} =
        Snapshot.build(
          [block("a", 1, 0), block("b", 1, 1)],
          [exercise("a", %{tablatures: written}), exercise("b")]
        )

      legacy_exercise = fn ref, name, signature, measures, notes ->
        %{
          "ref" => ref,
          "name" => name,
          "category" => "technique",
          "default_duration_minutes" => 10,
          "default_start_bpm" => 60,
          "default_target_bpm" => 90,
          "instructions" => "Play slowly",
          "tuning" => "standard",
          "fretboard" => nil,
          "clips" => [],
          "audio" => [],
          "tab_signature" => signature,
          "tab_measures" => measures,
          "tab_notes" => notes
        }
      end

      legacy_block = fn position, exercise ->
        %{
          "day" => 1,
          "position" => position,
          "duration_minutes" => 15,
          "start_bpm" => 60,
          "target_bpm" => 90,
          "tools" => ["metronome"],
          "exercise" => exercise
        }
      end

      legacy = %{
        "v" => 1,
        "blocks" => [legacy_block.(0, "1"), legacy_block.(1, "2")],
        "exercises" => [
          legacy_exercise.("1", "Exercise a", "3/4", 3, [
            %{
              "string" => 1,
              "position" => 1,
              "fret" => 3,
              "muted" => false,
              "technique" => "h"
            }
          ]),
          legacy_exercise.("2", "Exercise b", "4/4", 2, [])
        ]
      }

      assert document == legacy
      assert Jason.encode!(document) == Jason.encode!(legacy)
      assert Snapshot.digest(document, @form) == Snapshot.digest(legacy, @form)
    end

    test "three labeled tablatures survive the JSON round trip with label, order, hint and notes" do
      other = %TabNote{string: 2, position: 3, fret: nil, muted: true, technique: nil}

      doc =
        built([
          %TabVariation{label: "Position 5", tempo_hint: 90, measures: 3, notes: [@note, other]},
          %TabVariation{label: "Legato", signature: "6/8", measures: 1},
          %TabVariation{label: "Alternate", tempo_hint: 120, notes: [other]}
        ])
        |> Jason.encode!()
        |> Jason.decode!()

      assert [
               %TabVariation{
                 label: "Position 5",
                 tempo_hint: 90,
                 measures: 3,
                 notes: [
                   %TabNote{string: 1, position: 1, fret: 3, technique: "h"},
                   %TabNote{string: 2, position: 3, fret: nil, muted: true}
                 ]
               },
               %TabVariation{label: "Legato", tempo_hint: nil, signature: "6/8", notes: []},
               %TabVariation{label: "Alternate", tempo_hint: 120, notes: [%TabNote{muted: true}]}
             ] = Snapshot.template(doc).tablatures

      assert Enum.map(Snapshot.tablatures(doc), & &1["label"]) ==
               ["Position 5", "Legato", "Alternate"]
    end

    test "a document keeps its tablatures after the exercise is edited" do
      {:ok, before} =
        Snapshot.build(
          [block("a", 1, 0)],
          [exercise("a", %{tablatures: [%TabVariation{label: "A"}, %TabVariation{label: "B"}]})]
        )

      frozen = Jason.encode!(before)

      # An edit of the exercise builds another document; the first value is plain data.
      {:ok, edited} =
        Snapshot.build(
          [block("a", 1, 0)],
          [exercise("a", %{tablatures: [%TabVariation{label: "B"}, %TabVariation{label: "C"}]})]
        )

      assert Jason.encode!(before) == frozen
      refute Jason.encode!(edited) == frozen

      assert Enum.map(Snapshot.template(hd(before["exercises"])).tablatures, & &1.label) ==
               ["A", "B"]
    end

    test "one tablature, labeled or not, is a list of one: nothing for a switcher to show" do
      for list <- [[%TabVariation{}], [%TabVariation{label: "Only"}]] do
        assert [_] = Snapshot.template(built(list)).tablatures
        assert [_] = Snapshot.tablatures(built(list))
      end
    end

    test "the digest changes with a label, an order or a hint" do
      digest = fn list ->
        {:ok, document} =
          Snapshot.build([block("a", 1, 0)], [exercise("a", %{tablatures: list})])

        Snapshot.digest(document, @form)
      end

      a = %TabVariation{label: "A"}
      b = %TabVariation{label: "B"}
      assert digest.([a, b]) == digest.([a, b])
      refute digest.([a, b]) == digest.([b, a])
      refute digest.([a, b]) == digest.([%{a | tempo_hint: 60}, b])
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
