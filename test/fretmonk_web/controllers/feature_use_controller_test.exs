defmodule FretmonkWeb.FeatureUseControllerTest do
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics.FeatureUse
  alias Fretmonk.Repo

  # ConnTest skips CSRF by default; the endpoint under test enforces it.
  defp with_csrf(conn) do
    token = Plug.CSRFProtection.get_csrf_token()
    state = Plug.CSRFProtection.dump_state()

    conn
    |> put_private(:plug_skip_csrf_protection, false)
    |> put_session("_csrf_token", state)
    |> put_req_header("x-csrf-token", token)
  end

  defp today, do: Date.to_iso8601(Date.utc_today())
  defp post_use(conn, body), do: post(conn, ~p"/metrics/feature-use", body)
  defp rows, do: Repo.all(from(f in FeatureUse, select: {f.account_id, f.feature, f.date}))

  describe "signed in" do
    setup :register_and_sign_in

    setup %{conn: conn}, do: %{conn: with_csrf(conn)}

    test "204 for stored then duplicate, with one row", %{conn: conn, user: user} do
      body = %{"feature" => "speed_trainer", "date" => today()}

      assert conn |> post_use(body) |> response(204) == ""
      assert conn |> post_use(body) |> response(204) == ""
      assert rows() == [{user.id, :speed_trainer, Date.utc_today()}]
    end

    test "204 and nothing stored for an unknown feature or an implausible date", %{conn: conn} do
      assert conn |> post_use(%{"feature" => "karaoke", "date" => today()}) |> response(204)
      assert conn |> post_use(%{"feature" => "recorder", "date" => "2001-01-01"}) |> response(204)
      assert conn |> post_use(%{"feature" => "recorder", "date" => "not a date"}) |> response(204)
      assert conn |> post_use(%{"feature" => "recorder"}) |> response(204)
      assert rows() == []
    end

    test "413 over 1024 bytes of content-length", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-length", "1025")
        |> post_use(%{"feature" => "recorder", "date" => today()})

      assert json_response(conn, 413) == %{"status" => "invalid"}
      assert rows() == []
    end

    test "the :feature_use_write seam answers 503 once, stores nothing, then recovers", %{
      conn: conn,
      user: user
    } do
      body = %{"feature" => "recorder", "date" => today()}
      FaultInjection.fail_next!(:feature_use_write, user.id)

      assert json_response(post_use(conn, body), 503) == %{"status" => "unavailable"}
      assert rows() == []

      assert conn |> post_use(body) |> response(204)
      assert rows() == [{user.id, :recorder, Date.utc_today()}]
    end

    test "the seam armed for another account does not fail this one", %{conn: conn, user: user} do
      FaultInjection.fail_next!(:feature_use_write, Ecto.UUID.generate())

      assert conn |> post_use(%{"feature" => "recorder", "date" => today()}) |> response(204)
      assert rows() == [{user.id, :recorder, Date.utc_today()}]
    end

    test "extra fields are never stored and the account comes from the scope", %{
      conn: conn,
      user: user
    } do
      body = %{
        "feature" => "note_reader",
        "date" => today(),
        "account_id" => Ecto.UUID.generate(),
        "exercise_id" => 7,
        "tempo" => 120
      }

      assert conn |> post_use(body) |> response(204)
      assert rows() == [{user.id, :note_reader, Date.utc_today()}]
    end
  end

  test "401 when signed out, and nothing stored" do
    conn =
      Phoenix.ConnTest.build_conn()
      |> init_test_session(%{})
      |> with_csrf()
      |> post_use(%{"feature" => "recorder", "date" => today()})

    assert json_response(conn, 401) == %{"status" => "unauthorized"}
    assert rows() == []
  end
end
