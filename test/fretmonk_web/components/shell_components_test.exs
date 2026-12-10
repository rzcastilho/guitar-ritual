defmodule FretmonkWeb.ShellComponents.HoodSymbolTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias FretmonkWeb.ShellComponents

  # contracts/brand-symbol.md § 1

  defp symbol(assigns) do
    render_component(&ShellComponents.hood_symbol/1, assigns)
    |> LazyHTML.from_fragment()
  end

  defp attr(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  for size <- [24, 12] do
    test "size #{size} draws the reduced hood" do
      doc = symbol(size: unquote(size))

      assert attr(doc, "svg", "data-drawing") == ["reduced"]
      assert attr(doc, "svg", "class") == ["brand-symbol"]
      assert attr(doc, "svg", "aria-hidden") == ["true"]
      assert attr(doc, "svg", "width") == ["#{unquote(size)}"]
      assert attr(doc, "path", "stroke-width") == ["5"]
      assert attr(doc, "path", "stroke") == ["currentColor"]
      assert attr(doc, "circle", "cx") == ["32"]
      assert attr(doc, "circle", "cy") == ["39"]
      assert attr(doc, "circle", "r") == ["7"]
    end
  end

  test "size 56 draws the full hood with the arch" do
    doc = symbol(size: 56)

    assert attr(doc, "svg", "data-drawing") == ["full"]
    assert attr(doc, "svg", "class") == ["brand-symbol"]
    assert attr(doc, "svg", "aria-hidden") == ["true"]
    assert attr(doc, "path", "stroke-width") == ["4", "4"]
    assert attr(doc, "path", "d") |> Enum.member?("M21 49v-9a11 11 0 0 1 22 0v9")
    assert attr(doc, "circle", "cx") == ["32"]
    assert attr(doc, "circle", "cy") == ["41"]
    assert attr(doc, "circle", "r") == ["4"]
  end

  test "the default size is 24 and the dot uses the accent token" do
    doc = symbol([])

    assert attr(doc, "svg", "width") == ["24"]
    assert attr(doc, "svg", "data-drawing") == ["reduced"]
    assert attr(doc, "circle", "fill") == ["var(--fm-color-accent-default)"]
  end

  test "pick_symbol/1 is gone" do
    refute function_exported?(ShellComponents, :pick_symbol, 1)
  end
end
