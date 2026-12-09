defmodule GuitarRitual.Exercises.YouTubeLinkTest do
  use ExUnit.Case, async: true

  alias GuitarRitual.Exercises.YouTubeLink

  @id "dQw4w9WgXcQ"

  @accepted [
    "https://www.youtube.com/watch?v=#{@id}",
    "https://youtu.be/#{@id}?t=90",
    "youtube.com/watch?feature=share&v=#{@id}#t=5",
    "https://music.youtube.com/watch?v=#{@id}",
    "https://m.youtube.com/watch?v=#{@id}",
    "https://www.youtube-nocookie.com/embed/#{@id}",
    "https://www.youtube.com/embed/#{@id}",
    "https://www.youtube.com/shorts/#{@id}",
    "https://www.youtube.com/live/#{@id}",
    "HTTP://WWW.YOUTUBE.COM/watch?v=#{@id}",
    "  https://youtu.be/#{@id}  "
  ]

  @not_recognized [
    @id,
    "https://youtube.com.evil.example/watch?v=#{@id}",
    "https://youtube.com@evil.example/watch?v=#{@id}",
    "https://www.youtube.com/@channel",
    "https://www.youtube.com/playlist?list=PLabcdefghijk",
    "https://www.youtube.com/watch?v=short",
    "https://www.youtube.com:8080/watch?v=#{@id}",
    "ftp://www.youtube.com/watch?v=#{@id}",
    "https://example.com/watch?v=#{@id}"
  ]

  test "accepts every supported link form" do
    for input <- @accepted do
      assert YouTubeLink.video_id(input) == {:ok, @id},
             "expected #{inspect(input)} to be accepted"
    end
  end

  test "refuses what is not a YouTube video link" do
    for input <- @not_recognized do
      assert YouTubeLink.video_id(input) == {:error, :not_recognized},
             "expected #{inspect(input)} to be refused"
    end
  end

  test "an empty or blank link is required" do
    assert YouTubeLink.video_id("") == {:error, :required}
    assert YouTubeLink.video_id("   ") == {:error, :required}
    assert YouTubeLink.video_id(nil) == {:error, :required}
  end

  test "watch_url/1 builds the canonical URL" do
    assert YouTubeLink.watch_url(@id) == "https://www.youtube.com/watch?v=#{@id}"
  end

  describe "display_url/1" do
    test "is the short watch link of the stored id" do
      assert YouTubeLink.display_url(@id) == "youtube.com/watch?v=dQw4w9WgXcQ"
    end

    test "is recognised again by video_id/1" do
      assert YouTubeLink.video_id(YouTubeLink.display_url(@id)) == {:ok, @id}
    end
  end
end
