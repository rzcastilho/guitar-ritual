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

  describe "POST /__test__/practice/sessions/seed" do
    test "inserts one completed session per date for the signed-in user only", %{
      conn: conn,
      user: user
    } do
      other = Fretmonk.AccountsFixtures.user_fixture()

      assert conn
             |> post(~p"/__test__/practice/sessions/seed", %{
               "dates" => %{"0" => "2026-12-07", "1" => "2026-11-30", "2" => "2026-11-30"}
             })
             |> response(204)

      scope = %Fretmonk.Accounts.Scope{user: user}
      assert [%{weekday: 1}] = Fretmonk.Practice.list_sessions(scope, ~D[2026-12-07])
      assert length(Fretmonk.Practice.list_sessions(scope, ~D[2026-11-30])) == 2

      other_scope = %Fretmonk.Accounts.Scope{user: other}
      assert Fretmonk.Practice.list_sessions(other_scope, ~D[2026-12-07]) == []
    end

    test "answers 400 for a missing, empty or malformed list", %{conn: conn} do
      assert conn |> post(~p"/__test__/practice/sessions/seed", %{}) |> response(400)

      assert conn
             |> post(~p"/__test__/practice/sessions/seed", %{"dates" => %{"0" => "nope"}})
             |> response(400)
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

  describe "GET /__test__/reminders/off-link" do
    test "answers the path of the signed-in user's turn-off link and saves the setting once", %{
      conn: conn,
      user: user
    } do
      %{"path" => path} = conn |> get(~p"/__test__/reminders/off-link") |> json_response(200)

      assert %{"path" => ^path} =
               conn |> get(~p"/__test__/reminders/off-link") |> json_response(200)

      assert "/reminders/off/" <> token = path
      assert {:ok, _locale} = Fretmonk.Reminders.turn_off_by_token(token)

      assert Fretmonk.Reminders.get_settings(%Fretmonk.Accounts.Scope{user: user}).user_id ==
               user.id
    end

    test "answers 404 with nobody signed in" do
      assert build_conn() |> get(~p"/__test__/reminders/off-link") |> response(404)
    end
  end

  describe "POST /__test__/sign-in-methods/age-proofs" do
    test "moves every proof's expiry into the past" do
      user = Fretmonk.AccountsFixtures.user_with_methods(:google, [])

      {:ok, _} =
        Fretmonk.Accounts.SignInMethods.create_proof(:connect_email, user.id, "a@example.com")

      conn = post(build_conn(), ~p"/__test__/sign-in-methods/age-proofs")
      assert response(conn, 204)

      [proof] = Fretmonk.Repo.all(Fretmonk.Accounts.SignInMethodProof)
      assert DateTime.compare(proof.expires_at, Fretmonk.Clock.utc_now()) == :lt
    end
  end

  describe "POST /__test__/sign-in-methods/fail-notices" do
    setup do
      pid =
        Process.whereis(Fretmonk.Reminders.FakeMailbox) ||
          start_supervised!(Fretmonk.Reminders.FakeMailbox)

      Fretmonk.Reminders.FakeMailbox.reset()
      on_exit(fn -> if Process.alive?(pid), do: Fretmonk.Reminders.FakeMailbox.reset() end)
      :ok
    end

    test "makes the capture mailbox refuse sends until it recovers" do
      email = Swoosh.Email.new(to: "a@example.com", from: "b@example.com", subject: "s")

      assert {:ok, _} = Fretmonk.Reminders.FakeMailbox.deliver(email, [])

      conn = post(build_conn(), ~p"/__test__/sign-in-methods/fail-notices")
      assert response(conn, 204)
      assert {:error, _} = Fretmonk.Reminders.FakeMailbox.deliver(email, [])

      conn = post(build_conn(), ~p"/__test__/reminders/mailbox/recover")
      assert response(conn, 204)
      assert {:ok, _} = Fretmonk.Reminders.FakeMailbox.deliver(email, [])
    end
  end

  describe "POST /__test__/sign-in/links/age" do
    test "moves every link and request record back by the given seconds" do
      now = Fretmonk.Clock.utc_now()

      link =
        Fretmonk.Repo.insert!(%Fretmonk.Accounts.EmailSignInLink{
          id: Ecto.UUID.generate(),
          email: "ana@example.com",
          device_hash: :crypto.strong_rand_bytes(32),
          locale: "en-US",
          inserted_at: now,
          expires_at: DateTime.add(now, 900, :second)
        })

      request =
        Fretmonk.Repo.insert!(%Fretmonk.Accounts.EmailSignInRequest{
          kind: :address,
          key_hash: :crypto.strong_rand_bytes(32),
          inserted_at: now
        })

      conn = post(build_conn(), ~p"/__test__/sign-in/links/age", %{"seconds" => 901})
      assert response(conn, 204)

      aged = Fretmonk.Repo.reload!(link)
      assert DateTime.diff(link.inserted_at, aged.inserted_at) == 901
      assert DateTime.diff(link.expires_at, aged.expires_at) == 901
      assert DateTime.diff(request.inserted_at, Fretmonk.Repo.reload!(request).inserted_at) == 901
    end

    test "with only: requests it leaves the links where they are" do
      now = Fretmonk.Clock.utc_now()

      link =
        Fretmonk.Repo.insert!(%Fretmonk.Accounts.EmailSignInLink{
          id: Ecto.UUID.generate(),
          email: "ana@example.com",
          device_hash: :crypto.strong_rand_bytes(32),
          locale: "en-US",
          inserted_at: now,
          expires_at: DateTime.add(now, 900, :second)
        })

      request =
        Fretmonk.Repo.insert!(%Fretmonk.Accounts.EmailSignInRequest{
          kind: :place,
          key_hash: :crypto.strong_rand_bytes(32),
          inserted_at: now
        })

      conn =
        post(build_conn(), ~p"/__test__/sign-in/links/age", %{
          "seconds" => 3700,
          "only" => "requests"
        })

      assert response(conn, 204)
      assert Fretmonk.Repo.reload!(link) == link

      assert DateTime.diff(request.inserted_at, Fretmonk.Repo.reload!(request).inserted_at) ==
               3700
    end

    test "with an email it moves only that address's link" do
      now = Fretmonk.Clock.utc_now()

      [ana, bia] =
        for email <- ["ana@example.com", "bia@example.com"] do
          Fretmonk.Repo.insert!(%Fretmonk.Accounts.EmailSignInLink{
            id: Ecto.UUID.generate(),
            email: email,
            device_hash: :crypto.strong_rand_bytes(32),
            locale: "en-US",
            inserted_at: now,
            expires_at: DateTime.add(now, 900, :second)
          })
        end

      request =
        Fretmonk.Repo.insert!(%Fretmonk.Accounts.EmailSignInRequest{
          kind: :address,
          key_hash: :crypto.strong_rand_bytes(32),
          inserted_at: now
        })

      conn =
        post(build_conn(), ~p"/__test__/sign-in/links/age", %{
          "seconds" => 901,
          "email" => "ana@example.com"
        })

      assert response(conn, 204)
      assert DateTime.diff(ana.expires_at, Fretmonk.Repo.reload!(ana).expires_at) == 901
      assert Fretmonk.Repo.reload!(bia) == bia
      assert Fretmonk.Repo.reload!(request) == request
    end

    test "refuses a body without a whole number of seconds" do
      conn = post(build_conn(), ~p"/__test__/sign-in/links/age", %{"seconds" => "soon"})
      assert response(conn, 400)
    end
  end
end
