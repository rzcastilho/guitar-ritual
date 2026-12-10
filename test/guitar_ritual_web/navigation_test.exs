defmodule GuitarRitualWeb.NavigationTest do
  use ExUnit.Case, async: true

  alias GuitarRitualWeb.Navigation

  test "destinations are plan, practice, exercises, gallery in order" do
    assert Enum.map(Navigation.destinations(), & &1.id) == [
             :plan,
             :practice,
             :exercises,
             :gallery
           ]

    assert Enum.map(Navigation.destinations(), & &1.path) == [
             "/plan",
             "/practice",
             "/exercises",
             "/gallery"
           ]
  end

  test "each destination has label and title keys" do
    for d <- Navigation.destinations() do
      assert d.label_key == "menu.#{d.id}"
      assert d.title_key == "page_title.#{d.id}"
      for live_view <- d.live_views, do: assert(Navigation.for_live_view(live_view) == d)
    end
  end

  test "the exercise editor highlights Exercises" do
    assert Navigation.for_live_view(GuitarRitualWeb.ExerciseEditorLive).id == :exercises
  end

  test "the gallery list and plan views highlight Galeria" do
    assert Navigation.for_live_view(GuitarRitualWeb.GalleryLive).id == :gallery
    assert Navigation.for_live_view(GuitarRitualWeb.GalleryPlanLive).id == :gallery
  end

  test "the plan is in its own live session so entering and leaving are document navigations" do
    sessions =
      for %{path: path, metadata: %{phoenix_live_view: {_, _, _, %{name: name}}}} <-
            GuitarRitualWeb.Router.__routes__(),
          path in ["/plan", "/plans", "/practice", "/exercises"],
          into: %{},
          do: {path, name}

    assert sessions == %{
             "/plan" => :plan,
             "/plans" => :plan,
             "/practice" => :frame,
             "/exercises" => :frame
           }

    assert Navigation.for_live_view(GuitarRitualWeb.PlanLive).id == :plan
    assert Navigation.for_live_view(GuitarRitualWeb.PlansLive).id == :plan
  end

  test "the Practice destination is the session LiveView the plan's practice link targets" do
    practice = Enum.find(Navigation.destinations(), &(&1.id == :practice))
    assert practice.live_views == [GuitarRitualWeb.PracticeLive]
    assert Navigation.for_live_view(GuitarRitualWeb.PracticeLive) == practice

    assert Enum.any?(GuitarRitualWeb.Router.__routes__(), fn
             %{path: "/practice", metadata: %{phoenix_live_view: {mod, _, _, _}}} ->
               mod == GuitarRitualWeb.PracticeLive

             _ ->
               false
           end)
  end

  test "an unknown LiveView has no destination" do
    assert Navigation.for_live_view(GuitarRitualWeb.NoSuchLive) == nil
  end
end
