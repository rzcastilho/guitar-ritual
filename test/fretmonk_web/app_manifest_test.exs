defmodule FretmonkWeb.AppManifestTest do
  use ExUnit.Case, async: true

  alias FretmonkWeb.AppManifest

  @tokens Path.expand("../../docs/system-design/tokens.json", __DIR__)
  @tokens_light Path.expand("../../docs/system-design/tokens.light.json", __DIR__)

  defp page_color(path),
    do: path |> File.read!() |> Jason.decode!() |> get_in(["color", "bg", "page", "$value"])

  describe "manifest/0" do
    test "carries the identity, launch and display fields" do
      manifest = AppManifest.manifest()

      assert manifest["id"] == "/"
      assert manifest["name"] == "Fretmonk"
      assert manifest["short_name"] == "Fretmonk"
      assert manifest["start_url"] == "/practice"
      assert manifest["scope"] == "/"
      assert manifest["display"] == "standalone"
    end

    test "colors are the dark page token" do
      manifest = AppManifest.manifest()
      dark = page_color(@tokens)

      assert is_binary(dark)
      assert manifest["background_color"] == dark
      assert manifest["theme_color"] == dark
    end

    test "never carries orientation, related applications, shortcuts or share target" do
      keys = AppManifest.manifest() |> Map.keys()

      for forbidden <- ~w(orientation related_applications shortcuts share_target) do
        refute forbidden in keys
      end
    end

    test "lists any, any and maskable icons whose files exist with the declared size" do
      icons = AppManifest.manifest()["icons"]

      assert Enum.map(icons, &{&1["sizes"], &1["purpose"]}) == [
               {"192x192", "any"},
               {"512x512", "any"},
               {"512x512", "maskable"}
             ]

      for %{"src" => src, "sizes" => sizes, "type" => "image/png"} <- icons do
        path = Path.expand("../../priv/static" <> src, __DIR__)
        [w, h] = sizes |> String.split("x") |> Enum.map(&String.to_integer/1)

        assert <<137, 80, 78, 71, 13, 10, 26, 10, _len::32, "IHDR", width::32, height::32,
                 _rest::binary>> = File.read!(path)

        assert {width, height} == {w, h}
      end
    end

    test "the apple touch icon is 180 by 180" do
      path = Path.expand("../../priv/static/images/app/apple-touch-icon-180.png", __DIR__)

      assert <<137, 80, 78, 71, 13, 10, 26, 10, _len::32, "IHDR", 180::32, 180::32, _::binary>> =
               File.read!(path)
    end
  end

  describe "theme_colors/0" do
    test "are the dark and light page tokens" do
      assert AppManifest.theme_colors() == %{
               dark: page_color(@tokens),
               light: page_color(@tokens_light)
             }
    end
  end
end
