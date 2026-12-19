defmodule Fretmonk.Templates.MaterialTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.{AudioItem, TabVariation, VideoClip}
  alias Fretmonk.Templates.Material

  @fretboard %{
    "mode" => "scale",
    "scale" => "major",
    "extras" => [],
    "highlights" => [0],
    "marks" => [],
    "name" => ""
  }

  defp notes do
    [
      %{string: 5, position: 5, fret: 4, muted: false, technique: nil},
      %{string: 6, position: 1, fret: 5, muted: false, technique: nil}
    ]
  end

  defp tab(notes, overrides \\ %{}) do
    Map.merge(
      %{label: nil, signature: "4/4", measures: 2, tempo_hint: nil, notes: notes},
      overrides
    )
  end

  defp input(overrides \\ %{}) do
    Map.merge(
      %{
        tuning: :drop_d,
        tablatures: [tab(notes())],
        fretboard: nil,
        clips: [
          %{video_id: "dQw4w9WgXcQ", start_seconds: 1, end_seconds: 9, name: "A", loop: false},
          %{video_id: "aaaaaaaaaaa", start_seconds: nil, end_seconds: nil, name: nil, loop: true}
        ],
        audio_items: [
          %{
            url: "https://example.com/a.mp3",
            start_seconds: nil,
            end_seconds: nil,
            name: nil,
            kind: :backing,
            loop: false
          }
        ]
      },
      overrides
    )
  end

  defp exercise(item) do
    %{
      tuning: item.tuning,
      tablatures: Enum.map(item.tablatures, &TabVariation.from_decoded/1),
      fretboard: item.fretboard,
      clips: Enum.map(item.clips, &struct!(VideoClip, &1)),
      audio_items: Enum.map(item.audio_items, &struct!(AudioItem, &1))
    }
  end

  test "a stored template equals the input it was written from" do
    item = input(%{fretboard: @fretboard})
    assert Material.from_exercise(exercise(item)) == Material.from_input(item)
  end

  test "tab note order does not matter" do
    reordered = input(%{tablatures: [tab(Enum.reverse(notes()))]})

    assert Material.from_input(reordered) == Material.from_input(input())
  end

  test "tablatures compare as an ordered list with label and tempo hint" do
    a = tab(notes(), %{label: "A", tempo_hint: 80})
    b = tab(notes(), %{label: "B"})

    same = Material.from_input(input(%{tablatures: [a, b]}))
    assert same == Material.from_input(input(%{tablatures: [a, b]}))
    refute same == Material.from_input(input(%{tablatures: [b, a]}))
    refute same == Material.from_input(input(%{tablatures: [a]}))
    refute same == Material.from_input(input(%{tablatures: [%{a | tempo_hint: 81}, b]}))
    refute same == Material.from_input(input(%{tablatures: [%{a | label: "C"}, b]}))
  end

  test "names are trimmed and blank equals none" do
    padded =
      input(%{
        clips: [
          %{video_id: "dQw4w9WgXcQ", start_seconds: 1, end_seconds: 9, name: "  A ", loop: false},
          %{video_id: "aaaaaaaaaaa", start_seconds: nil, end_seconds: nil, name: "  ", loop: true}
        ]
      })

    assert Material.from_input(padded) == Material.from_input(input())
  end

  test "absent loop and kind equal their defaults" do
    item = input()
    stored = exercise(item)
    assert Material.from_exercise(stored) == Material.from_input(item)

    assert Material.from_exercise(%{
             stored
             | audio_items: [%AudioItem{url: "https://example.com/a.mp3", loop: nil, kind: nil}]
           }) ==
             Material.from_input(item)
  end

  test "clip and audio order is significant" do
    item = input()
    swapped = %{item | clips: Enum.reverse(item.clips)}
    refute Material.from_input(swapped) == Material.from_input(item)
  end

  test "any field change is a difference" do
    base = Material.from_input(input())
    refute Material.from_input(input(%{tuning: :standard})) == base
    refute Material.from_input(input(%{fretboard: @fretboard})) == base

    item = input()
    changed = List.update_at(item.clips, 0, fn clip -> %{clip | end_seconds: 10} end)
    refute Material.from_input(%{item | clips: changed}) == base
  end
end
