defmodule FretmonkWeb.StaticPreviewImageTest do
  @moduledoc "The link-preview image is a 1200x630 PNG (FR-012, SC-006)."
  use ExUnit.Case, async: true

  @path Path.expand("../../priv/static/images/og-image.png", __DIR__)

  test "og-image.png is a PNG of 1200x630" do
    assert <<137, "PNG\r\n", 26, 10, _length::32, "IHDR", width::32, height::32, _rest::binary>> =
             File.read!(@path)

    assert {width, height} == {1200, 630}
  end
end
