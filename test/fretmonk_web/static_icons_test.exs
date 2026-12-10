defmodule FretmonkWeb.StaticIconsTest do
  use ExUnit.Case, async: true

  # contracts/brand-symbol.md § 3

  @images Path.expand("../../priv/static/images", __DIR__)
  @favicon Path.expand("../../priv/static/favicon.ico", __DIR__)

  describe "icon.svg" do
    setup do
      %{svg: File.read!(Path.join(@images, "icon.svg"))}
    end

    test "holds the reduced hood", %{svg: svg} do
      assert svg =~ "transform=\"matrix(1 0 0 -1 0 64)\""
      assert svg =~ "stroke-width=\"5\""
      assert svg =~ ~r/<circle[^>]*cx="32"[^>]*cy="39"[^>]*r="7"/
    end

    test "switches colors for the light scheme", %{svg: svg} do
      assert svg =~ "prefers-color-scheme: light"
      assert svg =~ "#ececf4"
      assert svg =~ "#14151c"
      assert svg =~ "#a5a8ff"
      assert svg =~ "#4f52c9"
    end

    test "has no text and no external references", %{svg: svg} do
      refute svg =~ "<text"
      refute svg =~ ~r/(href|src)\s*=\s*"https?:\/\//
    end
  end

  test "favicon.ico holds exactly the 16 and 32 pixel images" do
    assert <<0, 0, 1, 0, 2::little-16, w1, h1, _::binary-size(14), w2, h2, _::binary>> =
             File.read!(@favicon)

    assert [{w1, h1}, {w2, h2}] == [{16, 16}, {32, 32}]
  end

  test "the Phoenix default logo is removed" do
    refute File.exists?(Path.join(@images, "logo.svg"))
  end
end
