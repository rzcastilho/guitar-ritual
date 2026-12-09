defmodule GuitarRitual.ProductionBuildTest do
  use GuitarRitualWeb.ConnCase, async: false

  import ExUnit.CaptureLog

  alias GuitarRitual.Application, as: App

  describe "the production configuration (FR-019)" do
    setup do
      config = Config.Reader.read!("config/config.exs", env: :prod)
      %{app: Keyword.fetch!(config, :guitar_ritual)}
    end

    test "talks to the real Google only", %{app: app} do
      assert app[:identity_provider] == GuitarRitual.Accounts.Google
      assert app[:simulated_google] == false
    end

    test "has no test-only routes", %{app: app} do
      assert app[:test_routes] == false
    end

    test "has neither exercise test-only route", %{app: app} do
      # The routes are compiled under `:test_routes` only, which the production
      # configuration turns off (http-routes.md).
      assert app[:test_routes] == false

      source = File.read!("lib/guitar_ritual_web/router.ex")

      [_, guarded] =
        String.split(source, "if Application.compile_env(:guitar_ritual, :test_routes, false) do")

      for path <- ["/exercises/seed", "/exercises/fail-next-save", "/exercises/fail-next-delete"] do
        assert guarded =~ ~s(post "#{path}")

        refute String.split(
                 source,
                 "if Application.compile_env(:guitar_ritual, :test_routes, false) do"
               )
               |> hd() =~ path
      end
    end
  end

  describe "the YouTube test routes" do
    test "are compiled under :test_routes only" do
      source = File.read!("lib/guitar_ritual_web/router.ex")
      marker = "if Application.compile_env(:guitar_ritual, :test_routes, false) do"
      [before, guarded] = String.split(source, marker)

      for path <- ["/youtube/oembed", "/youtube/thumb/:id/mqdefault.jpg"] do
        assert guarded =~ ~s(get "#{path}")
        refute before =~ path
      end
    end
  end

  describe "the plan test routes" do
    test "are compiled under :test_routes only" do
      source = File.read!("lib/guitar_ritual_web/router.ex")
      marker = "if Application.compile_env(:guitar_ritual, :test_routes, false) do"
      [before, guarded] = String.split(source, marker)

      for path <- ["/plans/fail-next-change", "/plans/seed"] do
        assert guarded =~ ~s(post "#{path}")
        refute before =~ path
      end

      refute before =~ "/__test__/plans"
    end

    test "are absent from the production configuration" do
      config = Config.Reader.read!("config/config.exs", env: :prod)
      assert config |> Keyword.fetch!(:guitar_ritual) |> Keyword.fetch!(:test_routes) == false
    end
  end

  describe "the practice test routes" do
    test "are compiled under :test_routes only" do
      source = File.read!("lib/guitar_ritual_web/router.ex")
      marker = "if Application.compile_env(:guitar_ritual, :test_routes, false) do"
      [before, guarded] = String.split(source, marker)

      assert guarded =~ ~s(post "/practice/fail-next-fact")
      assert guarded =~ ~s(get "/practice/sessions")
      refute before =~ "/__test__/practice"
      refute before =~ "fail-next-fact"
    end

    test "the production configuration leaves them out" do
      config = Config.Reader.read!("config/config.exs", env: :prod)
      assert config |> Keyword.fetch!(:guitar_ritual) |> Keyword.fetch!(:test_routes) == false
    end
  end

  describe "booting without Google credentials (FR-020)" do
    setup do
      previous = Application.get_env(:guitar_ritual, GuitarRitual.Accounts.Google)

      Application.put_env(:guitar_ritual, GuitarRitual.Accounts.Google,
        client_id: nil,
        client_secret: nil
      )

      on_exit(fn ->
        Application.put_env(:guitar_ritual, GuitarRitual.Accounts.Google, previous || [])
      end)
    end

    test "logs one google_credentials_missing error" do
      log = capture_log([level: :error], fn -> App.log_missing_credentials(false) end)

      assert log =~ "[error] google_credentials_missing"
      assert length(String.split(log, "google_credentials_missing")) == 2
    end

    test "logs nothing for a build with the simulator" do
      assert capture_log([level: :error], fn -> App.log_missing_credentials(true) end) == ""
    end

    test "logs nothing once both credentials are set" do
      Application.put_env(:guitar_ritual, GuitarRitual.Accounts.Google,
        client_id: "id",
        client_secret: "secret"
      )

      assert capture_log([level: :error], fn -> App.log_missing_credentials(false) end) == ""
    end

    test "the app keeps serving /health and /terms", %{conn: conn} do
      assert text_response(get(conn, ~p"/health"), 200)
      assert html_response(get(conn, ~p"/terms"), 200)
    end
  end
end
