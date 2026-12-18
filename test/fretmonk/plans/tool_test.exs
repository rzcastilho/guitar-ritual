defmodule Fretmonk.Plans.ToolTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Plans.Tool

  test "values stay storable, including the legacy value" do
    assert Tool.values() == [:metronome, :tuner, :fretboard_scales, :recorder, :note_reader]
  end

  test "settable and readable" do
    assert Tool.settable() == [:metronome, :tuner, :recorder, :note_reader]
    assert Tool.readable() == [:metronome, :tuner, :recorder, :note_reader]
  end

  test "cast_settable/1" do
    assert Tool.cast_settable("tuner") == {:ok, :tuner}
    assert Tool.cast_settable("recorder") == {:ok, :recorder}
    assert Tool.cast_settable("note_reader") == {:ok, :note_reader}
    assert Tool.cast_settable("fretboard_scales") == :error
    assert Tool.cast_settable("note-reader") == :error
    assert Tool.cast_settable(:metronome) == :error
  end

  test "readable/1 orders, dedupes and drops unknown values" do
    assert Tool.readable(["recorder", "fretboard_scales", "metronome", "metronome", "x"]) ==
             [:metronome, :recorder]

    assert Tool.readable(["note_reader", "recorder", "metronome", "x"]) ==
             [:metronome, :recorder, :note_reader]

    assert Tool.readable([:tuner, :fretboard_scales]) == [:tuner]
    assert Tool.readable([]) == []
    assert Tool.readable(nil) == []
  end

  test "publishable/1 keeps the readable tools a publication carries, never note_reader" do
    assert Tool.publishable(["note_reader", "tuner", "metronome"]) == [:metronome, :tuner]
    assert Tool.publishable(["recorder", "fretboard_scales", "note_reader", "x"]) == [:recorder]
    assert Tool.publishable([:note_reader]) == []
    assert Tool.publishable([]) == []
    assert Tool.publishable(nil) == []
  end
end
