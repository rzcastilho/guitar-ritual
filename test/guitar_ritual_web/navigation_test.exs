defmodule GuitarRitualWeb.NavigationTest do
  use ExUnit.Case, async: true

  alias GuitarRitualWeb.Navigation

  test "destinations are plan, practice, exercises in order" do
    assert Enum.map(Navigation.destinations(), & &1.id) == [:plan, :practice, :exercises]
    assert Enum.map(Navigation.destinations(), & &1.path) == ["/plan", "/practice", "/exercises"]
  end

  test "each destination has label and title keys" do
    for d <- Navigation.destinations() do
      assert d.label_key == "menu.#{d.id}"
      assert d.title_key == "page_title.#{d.id}"
      assert Navigation.for_live_view(d.live_view) == d
    end
  end
end
