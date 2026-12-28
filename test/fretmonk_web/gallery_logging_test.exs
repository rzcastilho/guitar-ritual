defmodule FretmonkWeb.GalleryLoggingTest do
  use FretmonkWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import Fretmonk.GalleryFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Templates

  @secret_title "ZEBRA-TITULO-SECRETO"
  @secret_description "ZEBRA-DESCRICAO-SECRETA"
  @secret_name "ZEBRA-NOME-SECRETO"
  @secret_text "ZEBRA-INSTRUCOES-SECRETAS"

  setup do
    previous = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: previous) end)
    {:ok, _identity, token} = Templates.grant_identity("Ana")
    %{token: token}
  end

  defp secret_template(key) do
    template_attrs(%{
      "key" => key,
      "texts" => %{"pt" => %{"name" => @secret_name, "instructions" => @secret_text}}
    })
  end

  defp secret_plan(key, template) do
    plan_input(%{
      key: key,
      template: template,
      texts: %{"pt" => %{"title" => @secret_title, "description" => @secret_description}}
    })
  end

  test "PUT /team/content logs no plan or template text and no token", %{conn: conn, token: token} do
    good = secret_plan("log-plan-1", "log-tpl-1")
    bad = secret_plan("log-plan-2", "log-tpl-missing")

    log =
      capture_log(fn ->
        conn
        |> put_req_header("authorization", "Bearer " <> token)
        |> put("/team/content", %{
          "templates" => [secret_template("log-tpl-1")],
          "plans" => [good, bad]
        })
      end)

    refute log =~ "ZEBRA"
    refute log =~ token
  end

  test "browsing, searching and viewing plans and exercises log no plan or template text", %{
    conn: conn
  } do
    load_plans!([secret_plan("log-plan-3", "log-tpl-3")],
      templates: [secret_template("log-tpl-3")]
    )

    conn = log_in_user(conn, user_fixture())

    log =
      capture_log(fn ->
        {:ok, view, _html} = live(conn, ~p"/gallery")
        render(view)

        view
        |> form("#gallery-filters", %{"q" => "ZEBRA-TITULO", "level" => "", "topic" => ""})
        |> render_change()

        assert_patch(view)

        {:ok, plan_view, _html} = live(conn, ~p"/gallery/plans/log-plan-3?q=ZEBRA-TITULO")
        render(plan_view)

        {:ok, exercise_view, _html} =
          live(conn, ~p"/gallery/plans/log-plan-3/exercises/log-tpl-3?q=ZEBRA-TITULO")

        render(exercise_view)
        get(conn, ~p"/gallery/plans/no-such-plan")
      end)

    refute log =~ "ZEBRA"
  end

  test "a visitor's browsing and filtering log no plan or template text", %{conn: conn} do
    load_plans!([secret_plan("log-plan-4", "log-tpl-4")],
      templates: [secret_template("log-tpl-4")]
    )

    log =
      capture_log(fn ->
        {:ok, view, _html} = live(conn, ~p"/gallery")
        render(view)

        view
        |> form("#gallery-filters", %{"q" => "ZEBRA-TITULO", "level" => "", "topic" => ""})
        |> render_change()

        assert_patch(view)
        get(conn, ~p"/gallery?q=ZEBRA-TITULO&level=beginner")
      end)

    refute log =~ "ZEBRA"
    refute log =~ "q=ZEBRA"
  end
end
