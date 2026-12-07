defmodule GuitarRitualWeb.Router do
  use GuitarRitualWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {GuitarRitualWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  # Machine-facing: no session, no CSRF, plain text.
  pipeline :health do
    plug :accepts, ["text"]
  end

  scope "/", GuitarRitualWeb do
    pipe_through :health

    get "/health", HealthController, :show
  end

  scope "/", GuitarRitualWeb do
    pipe_through :browser

    get "/", PageController, :sign_in
    get "/terms", PageController, :terms
    get "/privacy", PageController, :privacy
    get "/offline", PageController, :offline

    live_session :frame, on_mount: GuitarRitualWeb.FrameHooks do
      live "/plan", PlanLive
      live "/practice", PracticeLive
      live "/exercises", ExercisesLive
    end
  end

  # Routes that always raise, compiled only in the test environment.
  if Application.compile_env(:guitar_ritual, :test_routes, false) do
    scope "/__test__", GuitarRitualWeb do
      pipe_through :browser

      get "/boom", BoomController, :show
      live "/boom_live", BoomLive
    end
  end
end
