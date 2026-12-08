defmodule GuitarRitual.Exercises.ClipTimeTest do
  use ExUnit.Case, async: true

  alias GuitarRitual.Exercises.ClipTime

  test "parses minutes:seconds" do
    assert ClipTime.parse("0:00") == {:ok, 0}
    assert ClipTime.parse("2:15") == {:ok, 135}
    assert ClipTime.parse(" 3:00 ") == {:ok, 180}
    assert ClipTime.parse("02:05") == {:ok, 125}
    assert ClipTime.parse("59:59") == {:ok, 3599}
    assert ClipTime.parse("100:00") == {:ok, 6000}
  end

  test "the limit is 720:00" do
    assert ClipTime.parse("720:00") == {:ok, 43_200}
    assert ClipTime.parse("720:01") == {:error, :too_long}
    assert ClipTime.parse("721:00") == {:error, :too_long}
  end

  test "huge digit strings are refused without conversion" do
    assert ClipTime.parse(String.duplicate("9", 5_000) <> ":59") == {:error, :too_long}
  end

  for input <- ["2:7x", "2:5", "2:60", ":30", "90", "1:02:03", "1:30.5", "-1:00", "", "a:bc"] do
    test "refuses #{inspect(input)} as a format error" do
      assert ClipTime.parse(unquote(input)) == {:error, :format}
    end
  end

  test "format/1 gives m:ss with unbounded minutes" do
    assert ClipTime.format(0) == "0:00"
    assert ClipTime.format(45) == "0:45"
    assert ClipTime.format(135) == "2:15"
    assert ClipTime.format(3600) == "60:00"
    assert ClipTime.format(43_200) == "720:00"
  end

  test "interval/2 and duration/2" do
    assert ClipTime.interval(135, 180) == "2:15–3:00"
    assert ClipTime.duration(135, 180) == "0:45"
  end
end
