defmodule GuitarRitualWeb.TestSupportControllerTest do
  # The load seams are global, so this file does not run concurrently.
  use GuitarRitualWeb.ConnCase, async: false

  alias GuitarRitual.Exercises.FaultInjection

  # contracts/live-events.md § 6

  setup :register_and_sign_in

  describe "POST /__test__/loads/fail-next" do
    for screen <- ~w(exercises plan practice) do
      test "arms the #{screen} load seam and answers 204", %{conn: conn} do
        assert conn
               |> post(~p"/__test__/loads/fail-next", %{"screen" => unquote(screen)})
               |> response(204)

        assert_raise DBConnection.ConnectionError, fn ->
          FaultInjection.maybe_fail!({:load, unquote(screen)})
        end
      end
    end

    test "answers 422 for an unknown or missing screen", %{conn: conn} do
      assert conn |> post(~p"/__test__/loads/fail-next", %{"screen" => "nope"}) |> response(422)
      assert conn |> post(~p"/__test__/loads/fail-next", %{}) |> response(422)
    end
  end

  describe "POST /__test__/loads/delay-next" do
    test "arms the delay and answers 204", %{conn: conn} do
      params = %{"screen" => "exercises", "ms" => "60"}
      assert conn |> post(~p"/__test__/loads/delay-next", params) |> response(204)

      {elapsed, _} =
        :timer.tc(fn -> FaultInjection.maybe_delay!({:load, "exercises"}) end, :millisecond)

      assert elapsed >= 60
    end

    test "accepts the bounds 0 and 15000", %{conn: conn} do
      for ms <- ["0", "15000"] do
        assert conn
               |> post(~p"/__test__/loads/delay-next", %{"screen" => "plan", "ms" => ms})
               |> response(204)

        :persistent_term.put({FaultInjection, :delay, {:load, "plan"}}, nil)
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
end
