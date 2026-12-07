defmodule GuitarRitual.Observability.ErrorReporterTest do
  use GuitarRitualWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  @capture [level: :error, metadata: :all]

  defp entries(log), do: log |> String.split("blocking_error") |> length() |> Kernel.-(1)

  test "a raising HTTP route logs one complete entry without sensitive values", %{conn: conn} do
    log =
      capture_log(@capture, fn ->
        assert_error_sent 500, fn ->
          conn
          |> put_req_header("cookie", "_guitar_ritual_key=SECRETCOOKIE123")
          |> put_req_header("x-forwarded-for", "203.0.113.77")
          |> get("/__test__/boom?email=jane@example.com&name=Jane+Doe&token=abc&title=x")
        end
      end)

    assert entries(log) == 1
    assert log =~ "route=/__test__/boom"
    assert log =~ "action=show"
    assert log =~ "error_kind=error:RuntimeError"
    assert log =~ "message=boom"
    assert log =~ "request_id="
    assert log =~ "user_id=nil"
    assert log =~ "BoomController.show/2"
    assert log =~ "[FILTERED]"
    assert log =~ "title"

    for forbidden <- ["SECRETCOOKIE123", "203.0.113.77", "jane@example.com", "Jane", "abc"] do
      refute log =~ forbidden
    end
  end

  test "a raising LiveView callback logs one complete entry", %{conn: conn} do
    Process.flag(:trap_exit, true)
    {:ok, view, _html} = live(conn, "/__test__/boom_live")

    log =
      capture_log(@capture, fn ->
        assert catch_exit(render_click(view, "boom", %{"token" => "t0k", "title" => "x"}))
      end)

    assert entries(log) == 1
    assert log =~ "route=GuitarRitualWeb.BoomLive"
    assert log =~ "action=handle_event:boom"
    assert log =~ "error_kind=error:RuntimeError"
    assert log =~ "message=live boom"
    assert log =~ "request_id="
    assert log =~ "user_id=nil"
    assert log =~ "[FILTERED]"
    refute log =~ "t0k"
  end

  test "404 produces no entry", %{conn: conn} do
    log =
      capture_log(@capture, fn ->
        conn = get(conn, "/no-such-page")
        assert html_response(conn, 404)
      end)

    refute log =~ "blocking_error"
  end

  test "the production formatter prints every metadata field" do
    {config, _} = Config.Reader.read_imports!("config/prod.exs", env: :prod)
    metadata = config[:logger][:default_formatter][:metadata]

    for key <- [:request_id, :route, :action, :error_kind, :message, :params, :user_id] do
      assert key in metadata
    end
  end
end
