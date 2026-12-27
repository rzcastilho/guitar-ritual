defmodule FretmonkWeb.TestSupportControllerTest do
  # The load seams live in :persistent_term, so this file does not run concurrently.
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Exercises.FaultInjection

  # contracts/live-events.md § 6

  setup :register_and_sign_in

  describe "POST /__test__/loads/fail-next" do
    for screen <- ~w(exercises plan practice) do
      test "arms the #{screen} load seam for the signed-in user only", %{conn: conn, user: user} do
        assert conn
               |> post(~p"/__test__/loads/fail-next", %{"screen" => unquote(screen)})
               |> response(204)

        assert FaultInjection.maybe_fail!({:load, unquote(screen)}, Ecto.UUID.generate()) == :ok

        assert_raise DBConnection.ConnectionError, fn ->
          FaultInjection.maybe_fail!({:load, unquote(screen)}, user.id)
        end
      end
    end

    test "answers 422 for an unknown or missing screen", %{conn: conn} do
      assert conn |> post(~p"/__test__/loads/fail-next", %{"screen" => "nope"}) |> response(422)
      assert conn |> post(~p"/__test__/loads/fail-next", %{}) |> response(422)
    end
  end

  describe "POST /__test__/loads/delay-next" do
    test "arms the delay for the signed-in user and answers 204", %{conn: conn, user: user} do
      params = %{"screen" => "exercises", "ms" => "60"}
      assert conn |> post(~p"/__test__/loads/delay-next", params) |> response(204)

      {elapsed, _} =
        :timer.tc(
          fn -> FaultInjection.maybe_delay!({:load, "exercises"}, user.id) end,
          :millisecond
        )

      assert elapsed >= 60
    end

    test "accepts the bounds 0 and 15000", %{conn: conn, user: user} do
      for ms <- ["0", "15000"] do
        assert conn
               |> post(~p"/__test__/loads/delay-next", %{"screen" => "plan", "ms" => ms})
               |> response(204)

        :persistent_term.put({FaultInjection, :delay, {{:load, "plan"}, user.id}}, nil)
      end
    end

    test "answers 422 for an invalid screen or ms outside 0..15000", %{conn: conn} do
      for params <- [
            %{"screen" => "nope", "ms" => "10"},
            %{"screen" => "plan", "ms" => "15001"},
            %{"screen" => "plan", "ms" => "-1"},
            %{"screen" => "plan", "ms" => "abc"},
            %{"screen" => "plan"}
          ] do
        assert conn |> post(~p"/__test__/loads/delay-next", params) |> response(422)
      end
    end
  end

  describe "feature-use test support" do
    test "POST /__test__/metrics/fail-next-feature-use arms the seam for the signed-in user only",
         %{
           conn: conn,
           user: user
         } do
      assert conn |> post(~p"/__test__/metrics/fail-next-feature-use") |> response(204)

      assert FaultInjection.maybe_fail!(:feature_use_write, Ecto.UUID.generate()) == :ok

      assert_raise DBConnection.ConnectionError, fn ->
        FaultInjection.maybe_fail!(:feature_use_write, user.id)
      end
    end

    test "GET /__test__/metrics/feature-use lists only the signed-in account's rows", %{
      conn: conn,
      user: user
    } do
      other = Fretmonk.AccountsFixtures.user_fixture()
      today = Date.utc_today()
      :stored = Fretmonk.Metrics.record_feature_use(user.id, "recorder", Date.to_iso8601(today))

      :stored =
        Fretmonk.Metrics.record_feature_use(user.id, "note_reader", Date.to_iso8601(today))

      :stored =
        Fretmonk.Metrics.record_feature_use(other.id, "speed_trainer", Date.to_iso8601(today))

      body = conn |> get(~p"/__test__/metrics/feature-use") |> json_response(200)

      assert body == [
               %{"feature" => "note_reader", "date" => Date.to_iso8601(today), "mine" => true},
               %{"feature" => "recorder", "date" => Date.to_iso8601(today), "mine" => true}
             ]
    end
  end
end
