defmodule FretmonkWeb.NavigationTest do
  use ExUnit.Case, async: true

  alias FretmonkWeb.Navigation

  test "destinations are plan, practice, exercises, gallery, progress in order" do
    assert Enum.map(Navigation.destinations(), & &1.id) == [
             :plan,
             :practice,
             :exercises,
             :gallery,
             :progress
           ]

    assert Enum.map(Navigation.destinations(), & &1.path) == [
             "/plan",
             "/practice",
             "/exercises",
             "/gallery",
             "/progress"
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
    assert Navigation.for_live_view(FretmonkWeb.ExerciseEditorLive).id == :exercises
  end

  test "the gallery list and plan views highlight Galeria" do
    assert Navigation.for_live_view(FretmonkWeb.GalleryLive).id == :gallery
    assert Navigation.for_live_view(FretmonkWeb.GalleryPlanLive).id == :gallery
  end

  test "Progress comes after Gallery and highlights on /progress" do
    ids = Enum.map(Navigation.destinations(), & &1.id)
    assert Enum.find_index(ids, &(&1 == :progress)) == Enum.find_index(ids, &(&1 == :gallery)) + 1

    progress = Enum.find(Navigation.destinations(), &(&1.id == :progress))
    assert progress.path == "/progress"
    assert Navigation.for_live_view(FretmonkWeb.ProgressLive) == progress
  end

  test "the plan is in its own live session so entering and leaving are document navigations" do
    sessions =
      for %{path: path, metadata: %{phoenix_live_view: {_, _, _, %{name: name}}}} <-
            FretmonkWeb.Router.__routes__(),
          path in ["/plan", "/plans", "/practice", "/exercises"],
          into: %{},
          do: {path, name}

    assert sessions == %{
             "/plan" => :plan,
             "/plans" => :plan,
             "/practice" => :frame,
             "/exercises" => :frame
           }

    assert Navigation.for_live_view(FretmonkWeb.PlanLive).id == :plan
    assert Navigation.for_live_view(FretmonkWeb.PlansLive).id == :plan
  end

  test "the Practice destination is the session LiveView the plan's practice link targets" do
    practice = Enum.find(Navigation.destinations(), &(&1.id == :practice))
    assert practice.live_views == [FretmonkWeb.PracticeLive]
    assert Navigation.for_live_view(FretmonkWeb.PracticeLive) == practice

    assert Enum.any?(FretmonkWeb.Router.__routes__(), fn
             %{path: "/practice", metadata: %{phoenix_live_view: {mod, _, _, _}}} ->
               mod == FretmonkWeb.PracticeLive

             _ ->
               false
           end)
  end

  test "an unknown LiveView has no destination" do
    assert Navigation.for_live_view(FretmonkWeb.NoSuchLive) == nil
  end
end
