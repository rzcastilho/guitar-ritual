defmodule FretmonkWeb.AppManifest do
  @moduledoc """
  Installation information for the web app: the manifest served at `/manifest.webmanifest`
  and the window colors written in the `theme-color` tags of the root layout.

  The colors are the `color.bg.page` values of the design tokens (dark and light), read at
  compile time, so a token change rebuilds them and no second copy of a color exists.
  """

  @dark_path Path.expand("../../docs/system-design/tokens.json", __DIR__)
  @light_path Path.expand("../../docs/system-design/tokens.light.json", __DIR__)
  @external_resource @dark_path
  @external_resource @light_path

  @page_color fn path ->
    path
    |> File.read!()
    |> Jason.decode!()
    |> get_in(["color", "bg", "page", "$value"])
  end

  @dark @page_color.(@dark_path)
  @light @page_color.(@light_path)

  @icons [
    %{
      "src" => "/images/app/icon-192.png",
      "sizes" => "192x192",
      "type" => "image/png",
      "purpose" => "any"
    },
    %{
      "src" => "/images/app/icon-512.png",
      "sizes" => "512x512",
      "type" => "image/png",
      "purpose" => "any"
    },
    %{
      "src" => "/images/app/icon-maskable-512.png",
      "sizes" => "512x512",
      "type" => "image/png",
      "purpose" => "maskable"
    }
  ]

  @manifest %{
    "id" => "/",
    "name" => "Fretmonk",
    "short_name" => "Fretmonk",
    "start_url" => "/practice",
    "scope" => "/",
    "display" => "standalone",
    "background_color" => @dark,
    "theme_color" => @dark,
    "icons" => @icons
  }

  @doc """
  The web app manifest as a JSON-encodable map. Name and short name are invariant (no
  translatable text); the colors are the dark `color.bg.page` token.
  """
  @spec manifest() :: map()
  def manifest, do: @manifest

  @doc "The `color.bg.page` value of each theme, for the `theme-color` tags."
  @spec theme_colors() :: %{dark: String.t(), light: String.t()}
  def theme_colors, do: %{dark: @dark, light: @light}
end
