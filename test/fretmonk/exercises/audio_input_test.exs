defmodule Fretmonk.Exercises.AudioInputTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.AudioInput

  defp input(attrs) do
    Map.merge(
      %{"url" => "https://site.com/track.mp3", "start" => "", "end" => "", "name" => ""},
      attrs
    )
  end

  defp apply_input(attrs), do: attrs |> input() |> AudioInput.changeset() |> AudioInput.apply()

  test "empty start, end and name give nil" do
    assert {:ok, values} = apply_input(%{})

    assert values == %{
             url: "https://site.com/track.mp3",
             start_seconds: nil,
             end_seconds: nil,
             name: nil
           }
  end

  test "an explicit 0:00 start is stored as 0" do
    assert {:ok, %{start_seconds: 0, end_seconds: nil}} = apply_input(%{"start" => "0:00"})
  end

  test "times, trimmed link and trimmed name are returned" do
    assert {:ok, values} =
             apply_input(%{
               "url" => "  https://site.com/a.mp3  ",
               "start" => "0:30",
               "end" => "2:15",
               "name" => "  Slow groove  "
             })

    assert values == %{
             url: "https://site.com/a.mp3",
             start_seconds: 30,
             end_seconds: 135,
             name: "Slow groove"
           }
  end

  test "an end without a start is accepted when after 0:00" do
    assert {:ok, %{start_seconds: nil, end_seconds: 90}} = apply_input(%{"end" => "1:30"})
  end

  test "a blank name becomes nil" do
    assert {:ok, %{name: nil}} = apply_input(%{"name" => "   "})
  end

  defp errors(attrs) do
    {:error, changeset} = apply_input(attrs)
    Map.new(changeset.errors, fn {field, {message, _}} -> {field, message} end)
  end

  test "malformed times are refused with the format message" do
    for bad <- ["2:7x", "2:5", "2:60", ":30", "90", "1:02:03", "1:30.5", "-1:00"] do
      assert %{start: "audio.error.time_format"} = errors(%{"start" => bad})
      assert %{end: "audio.error.time_format"} = errors(%{"end" => bad})
    end
  end

  test "720:00 is accepted and anything above is refused" do
    assert {:ok, %{start_seconds: 43_200}} = apply_input(%{"start" => "720:00"})
    assert %{start: "audio.error.time_too_long"} = errors(%{"start" => "720:01"})
    assert %{end: "audio.error.time_too_long"} = errors(%{"end" => "999:00"})
  end

  test "the end must come after the start" do
    assert %{end: "audio.error.end_after_start"} = errors(%{"start" => "1:00", "end" => "1:00"})
    assert %{end: "audio.error.end_after_start"} = errors(%{"start" => "1:30", "end" => "0:45"})
    assert %{end: "audio.error.end_after_start"} = errors(%{"start" => "", "end" => "0:00"})
  end

  test "a name over 100 characters is refused, 100 is accepted" do
    assert {:ok, _} = apply_input(%{"name" => String.duplicate("a", 100)})
    assert %{name: "audio.error.name_too_long"} = errors(%{"name" => String.duplicate("a", 101)})
  end

  test "links that are empty, insecure or incomplete are refused" do
    assert %{url: "audio.error.link_required"} = errors(%{"url" => ""})
    assert %{url: "audio.error.link_invalid"} = errors(%{"url" => "www.site.com/track.mp3"})
    assert %{url: "audio.error.link_invalid"} = errors(%{"url" => "http://site.com/a.mp3"})
  end

  test "every problem is reported at once" do
    assert %{url: _, start: _, end: _, name: _} =
             errors(%{
               "url" => "nope",
               "start" => "2:7x",
               "end" => "1:2x",
               "name" => String.duplicate("a", 101)
             })
  end
end
