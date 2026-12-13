defmodule Fretmonk.Plans.ToolTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Plans.Tool

  test "values stay storable, including the legacy value" do
    assert Tool.values() == [:metronome, :tuner, :fretboard_scales, :recorder]
  end

  test "settable and readable" do
    assert Tool.settable() == [:metronome, :tuner, :recorder]
    assert Tool.readable() == [:metronome, :tuner, :recorder]
  end

  test "cast_settable/1" do
    assert Tool.cast_settable("tuner") == {:ok, :tuner}
    assert Tool.cast_settable("recorder") == {:ok, :recorder}
    assert Tool.cast_settable("fretboard_scales") == :error
    assert Tool.cast_settable(:metronome) == :error
  end

  test "readable/1 orders, dedupes and drops unknown values" do
    assert Tool.readable(["recorder", "fretboard_scales", "metronome", "metronome", "x"]) ==
             [:metronome, :recorder]

    assert Tool.readable([:tuner, :fretboard_scales]) == [:tuner]
    assert Tool.readable([]) == []
    assert Tool.readable(nil) == []
  end
end
