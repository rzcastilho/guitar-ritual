defmodule Fretmonk.Exercises.AudioItemTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.AudioItem

  defp changeset(attrs) do
    base = %{"url" => "https://site.com/a.mp3", "kind" => "backing"}
    AudioItem.changeset(%AudioItem{}, Map.merge(base, attrs), 0)
  end

  defp error_messages(changeset, field),
    do: for({^field, {message, _}} <- changeset.errors, do: message)

  test "a valid item is accepted" do
    assert changeset(%{"start_seconds" => 0, "end_seconds" => 60, "name" => " Riff "}).valid?
    assert Ecto.Changeset.get_field(changeset(%{"name" => " Riff "}), :name) == "Riff"
  end

  test "a link that is not https is refused" do
    for url <- ["http://site.com/a.mp3", "ftp://site.com/a", "site.com/a.mp3", ""] do
      refute changeset(%{"url" => url}).valid?
    end

    assert ["audio.error.link_invalid"] =
             error_messages(changeset(%{"url" => "http://site.com/a.mp3"}), :url)
  end

  test "an end not after the start is refused" do
    cs = changeset(%{"start_seconds" => 60, "end_seconds" => 60})
    assert ["audio.error.end_after_start"] = error_messages(cs, :end_seconds)
  end

  test "times above 720:00 are refused" do
    assert ["audio.error.time_too_long"] =
             error_messages(changeset(%{"end_seconds" => 43_201}), :end_seconds)
  end

  test "a name over 100 characters is refused" do
    cs = changeset(%{"name" => String.duplicate("a", 101)})
    assert ["audio.error.name_too_long"] = error_messages(cs, :name)
  end

  test "an unknown kind is refused" do
    refute changeset(%{"kind" => "other"}).valid?
  end
end
