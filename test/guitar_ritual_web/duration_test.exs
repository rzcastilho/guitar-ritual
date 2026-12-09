defmodule GuitarRitualWeb.DurationTest do
  use ExUnit.Case, async: true

  alias GuitarRitualWeb.Duration

  test "minutes under an hour" do
    assert Duration.format_minutes(5) == "5 min"
    assert Duration.format_minutes(45) == "45 min"
    assert Duration.format_minutes(59) == "59 min"
  end

  test "whole hours" do
    assert Duration.format_minutes(60) == "1 h"
    assert Duration.format_minutes(240) == "4 h"
  end

  test "hours and minutes" do
    assert Duration.format_minutes(245) == "4 h 5 min"
    assert Duration.format_minutes(65) == "1 h 5 min"
  end

  test "the longest plan week (25200 min) is 420 h" do
    assert Duration.format_minutes(25_200) == "420 h"
  end
end
