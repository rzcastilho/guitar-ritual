defmodule FretmonkWeb.Navigation do
  @moduledoc """
  The ordered main-menu destinations of the internal frame (data-model.md § 3).

  Label and title keys are Gettext message ids resolved at render time. A destination
  lists every LiveView that highlights it in `live_views`.
  """

  @destinations [
    %{
      id: :plan,
      path: "/plan",
      label_key: "menu.plan",
      title_key: "page_title.plan",
      live_views: [FretmonkWeb.PlanLive, FretmonkWeb.PlansLive, FretmonkWeb.PublishPlanLive]
    },
    %{
      id: :practice,
      path: "/practice",
      label_key: "menu.practice",
      title_key: "page_title.practice",
      live_views: [FretmonkWeb.PracticeLive]
    },
    %{
      id: :exercises,
      path: "/exercises",
      label_key: "menu.exercises",
      title_key: "page_title.exercises",
      live_views: [FretmonkWeb.ExercisesLive, FretmonkWeb.ExerciseEditorLive]
    },
    %{
      id: :gallery,
      path: "/gallery",
      label_key: "menu.gallery",
      title_key: "page_title.gallery",
      live_views: [FretmonkWeb.GalleryLive, FretmonkWeb.GalleryPlanLive]
    },
    %{
      id: :progress,
      path: "/progress",
      label_key: "menu.progress",
      title_key: "page_title.progress",
      live_views: [FretmonkWeb.ProgressLive]
    }
  ]

  @doc "All menu destinations, in menu order."
  def destinations, do: @destinations

  @doc "The destination served by `live_view`, or `nil`."
  def for_live_view(live_view),
    do: Enum.find(@destinations, &(live_view in &1.live_views))

  @doc "Translated menu label of a destination."
  def label(destination), do: Gettext.gettext(FretmonkWeb.Gettext, destination.label_key)

  @doc "Translated page title of a destination."
  def title(destination), do: Gettext.gettext(FretmonkWeb.Gettext, destination.title_key)
end
