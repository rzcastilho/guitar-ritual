defmodule FretmonkWeb.ScreenRegistryTest do
  @moduledoc """
  Constitution, Principle VIII, rule 1: every page route of the router has a row in the
  registry of `docs/system-design/06-screens.md`, section 2, with one of the three statuses.
  """
  use ExUnit.Case, async: true

  @registry "docs/system-design/06-screens.md"
  @statuses ["Conformant", "Deviations recorded", "Not built to design", "Not a page"]

  # A page route renders a screen: a LiveView or an HTML action of the page controller. The
  # sign-in popup's routes (AuthController), JSON endpoints and development-only simulations
  # render none.
  @page_plugs [
    Phoenix.LiveView.Plug,
    FretmonkWeb.PageController,
    FretmonkWeb.EmailSignInController,
    FretmonkWeb.EmailLinkController
  ]
  @dev_prefixes ["/__", "/dev", "/test"]

  defp page_routes do
    FretmonkWeb.Router.__routes__()
    |> Enum.filter(&(&1.verb == :get and &1.plug in @page_plugs))
    |> Enum.map(& &1.path)
    |> Enum.reject(fn path -> Enum.any?(@dev_prefixes, &String.starts_with?(path, &1)) end)
    |> Enum.uniq()
  end

  test "the router has page routes to check" do
    assert "/plan" in page_routes()
    assert "/terms" in page_routes()
  end

  defp registry_rows do
    [_, section] = @registry |> File.read!() |> String.split("## 2. Screens", parts: 2)
    [table | _] = String.split(section, "### Landing scope cuts", parts: 2)

    table
    |> String.split("\n")
    |> Enum.filter(&String.starts_with?(&1, "| "))
    |> Enum.drop(1)
    |> Enum.map(fn line ->
      cells = line |> String.split("|") |> Enum.map(&String.trim/1)
      %{route: Enum.at(cells, 4), status: Enum.at(cells, 5)}
    end)
  end

  defp registered_routes do
    registry_rows()
    |> Enum.flat_map(fn %{route: route} ->
      ~r/`([^`]+)`/ |> Regex.scan(route) |> Enum.map(fn [_, path] -> path end)
    end)
  end

  test "every page route of the router has a registry row" do
    registered = registered_routes()
    missing = Enum.reject(page_routes(), &(&1 in registered))
    assert missing == [], "page routes with no row in #{@registry}: #{inspect(missing)}"
  end

  test "every registry row has one of the allowed statuses" do
    for %{route: route, status: status} <- registry_rows() do
      assert Enum.any?(@statuses, &String.starts_with?(status, &1)),
             "row #{route} has status #{inspect(status)}"

      if String.starts_with?(status, "Not built to design") do
        assert status =~ ~r/#\d+/, "row #{route} is not built to design but names no issue"
      end
    end
  end

  test "the registry lists the error pages" do
    assert Enum.any?(registry_rows(), &(&1.route =~ "404"))
  end
end
