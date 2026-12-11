defmodule Fretmonk.Exercises.AudioLinkTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.AudioLink

  describe "validate/1" do
    test "trims a valid link" do
      assert {:ok, "https://site.com/track.mp3"} =
               AudioLink.validate("  https://site.com/track.mp3  ")
    end

    test "keeps the link as typed" do
      assert {:ok, "HTTPS://Site.com/a.mp3?x=1#t"} =
               AudioLink.validate("HTTPS://Site.com/a.mp3?x=1#t")
    end

    test "allows a non-ASCII path" do
      assert {:ok, _} = AudioLink.validate("https://cdn.site.com/ä.mp3")
    end

    test "allows an xn-- host" do
      assert {:ok, _} = AudioLink.validate("https://xn--bcher-kva.example/a.mp3")
    end

    test "requires a value" do
      for input <- ["", "   ", nil] do
        assert {:error, :required} = AudioLink.validate(input)
      end
    end

    test "refuses more than 2048 codepoints" do
      url = "https://site.com/" <> String.duplicate("a", 2048 - 16)
      assert String.length(url) == 2049
      assert {:error, :too_long} = AudioLink.validate(url)
      assert {:ok, _} = AudioLink.validate(String.slice(url, 0, 2048))
    end

    test "refuses incomplete or insecure links" do
      for input <- [
            "www.site.com/track.mp3",
            "site.com/a.mp3",
            "http://site.com/a.mp3",
            "ftp://site.com/a",
            "javascript:alert(1)",
            "data:audio/mp3;base64,AA",
            "https://",
            "https:///a.mp3",
            "//site.com/a.mp3",
            "https://user:pass@site.com/a.mp3",
            "https://site.com/a b.mp3",
            "https://bücher.example/a.mp3"
          ] do
        assert {:error, :invalid} = AudioLink.validate(input), input
      end
    end
  end

  describe "domain/1" do
    test "lowercases, drops the port and one leading www." do
      assert AudioLink.domain("https://WWW.Site.com:8443/a.mp3") == "site.com"
      assert AudioLink.domain("https://cdn.site.com/a.mp3") == "cdn.site.com"
      assert AudioLink.domain("https://www.www.site.com/") == "www.site.com"
    end
  end
end
