defmodule FretmonkWeb.StaticFontsTest do
  use FretmonkWeb.ConnCase, async: true

  # contracts/static-assets.md § 3

  @fonts_dir "priv/static/fonts"

  test "every url() in fonts.css resolves under priv/static" do
    urls = Regex.scan(~r/url\("?([^")]+)"?\)/, File.read!("assets/css/fonts.css"))
    assert urls != []

    for [_, url] <- urls do
      assert File.regular?(Path.join("priv/static", url)), "#{url} is missing"
    end
  end

  test "each font family directory ships its OFL.txt" do
    families = @fonts_dir |> File.ls!() |> Enum.filter(&File.dir?(Path.join(@fonts_dir, &1)))
    assert Enum.sort(families) == ~w(inter jetbrains-mono noto-music space-grotesk)

    for family <- families do
      assert File.regular?(Path.join([@fonts_dir, family, "OFL.txt"])), "#{family} has no OFL.txt"
    end
  end

  test "SOURCES.md lists every woff2 with its SHA-256" do
    sources = File.read!(Path.join(@fonts_dir, "SOURCES.md"))
    # `mix phx.digest` leaves hashed copies next to the sources; only the sources are listed.
    files =
      @fonts_dir
      |> Path.join("*/*.woff2")
      |> Path.wildcard()
      |> Enum.reject(&Regex.match?(~r/-[0-9a-f]{32}\.woff2$/, &1))

    assert files != []

    for file <- files do
      relative = Path.relative_to(file, @fonts_dir)
      sha = :crypto.hash(:sha256, File.read!(file)) |> Base.encode16(case: :lower)
      row = sources |> String.split("\n") |> Enum.find(&String.contains?(&1, "`#{relative}`"))

      assert row, "#{relative} is not listed in SOURCES.md"
      assert String.contains?(row, sha), "SHA-256 of #{relative} differs from SOURCES.md"
    end
  end

  test "fonts are served as font/woff2", %{conn: conn} do
    conn = get(conn, "/fonts/inter/inter-latin-wght-normal.woff2")
    assert response(conn, 200)
    assert [content_type] = get_resp_header(conn, "content-type")
    assert content_type =~ "font/woff2"
  end

  # contracts/static-assets.md § 4

  describe "tab icon" do
    test "icon.svg holds the reduced hood and a light-scheme switch", %{conn: conn} do
      conn = get(conn, "/images/icon.svg")
      assert response(conn, 200) =~ "<svg"
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "image/svg+xml"

      svg = conn.resp_body
      assert svg =~ "M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z"
      assert svg =~ "transform=\"matrix(1 0 0 -1 0 64)\""
      assert svg =~ ~r/<circle[^>]*cx="32"[^>]*cy="39"[^>]*r="7"/
      assert svg =~ "prefers-color-scheme: light"
      refute svg =~ "<text"
      refute svg =~ ~r/(href|src)\s*=\s*"https?:\/\//
    end

    test "favicon.ico is served as a PNG-in-ICO with 16 and 32 images", %{conn: conn} do
      conn = get(conn, "/favicon.ico")
      assert <<0, 0, 1, 0, count::little-16, _::binary>> = response(conn, 200)
      assert count == 2
    end

    test "every document head links both icons", %{conn: conn} do
      doc = conn |> get("/") |> html_response(200) |> LazyHTML.from_document()
      assert doc |> LazyHTML.query(~s(link[rel=icon][type="image/svg+xml"])) |> Enum.count() == 1
      assert doc |> LazyHTML.query(~s(link[rel=icon][sizes="32x32"])) |> Enum.count() == 1
    end
  end
end
