defmodule GuitarRitualWeb.TemplatesLoggingTest do
  use GuitarRitualWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Templates

  @secret_name "ZEBRA-NOME-SECRETO"
  @secret_text "ZEBRA-INSTRUCOES-SECRETAS"

  setup do
    previous = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: previous) end)
    {:ok, _identity, token} = Templates.grant_identity("Ana")
    %{token: token}
  end

  test "team requests log no template text and no token", %{conn: conn, token: token} do
    item =
      template_attrs(%{
        "key" => "log-1",
        "texts" => %{"pt" => %{"name" => @secret_name, "instructions" => @secret_text}}
      })

    bad =
      template_attrs(%{
        "key" => "log-2",
        "default_duration_minutes" => 7,
        "texts" => %{"pt" => %{"name" => @secret_name, "instructions" => @secret_text}}
      })

    log =
      capture_log(fn ->
        conn
        |> put_req_header("authorization", "Bearer " <> token)
        |> put("/team/templates", %{"templates" => [item]})

        conn
        |> put_req_header("authorization", "Bearer " <> token)
        |> put("/team/templates", %{"templates" => [bad]})

        conn
        |> put_req_header("authorization", "Bearer " <> token)
        |> get("/team/templates/changes", key: "log-1")
      end)

    refute log =~ "ZEBRA"
    refute log =~ token
  end

  test "library views and tempo logs log no template text", %{conn: conn} do
    template_fixture(%{
      "key" => "log-3",
      texts: %{"pt" => %{"name" => @secret_name, "instructions" => @secret_text}}
    })

    conn = log_in_user(conn, user_fixture())

    log =
      capture_log(fn ->
        {:ok, view, _html} = live(conn, ~p"/exercises")
        render(view)
        live(conn, ~p"/plan")
      end)

    refute log =~ "ZEBRA"
  end
end
