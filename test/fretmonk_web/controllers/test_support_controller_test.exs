defmodule FretmonkWeb.TestSupportControllerTest do
  # The load seams live in :persistent_term, so this file does not run concurrently.
  use FretmonkWeb.ConnCase, async: false

  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.BillingFixtures, only: [purchase_fixture: 2, free!: 1]

  alias Fretmonk.Billing.{PaymentIssue, ProEntitlement, Purchase, Sales}
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Workers.ApplyEvent
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Repo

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

  # spec 070, contracts/http-routes.md § 6

  describe "billing test support" do
    setup %{user: user} do
      on_exit(&Store.reset/0)
      %{user: free!(user)}
    end

    test "POST /__test__/sales opens and closes the sales", %{conn: conn} do
      assert conn |> post(~p"/__test__/sales", %{"open" => "true"}) |> response(204)
      assert Repo.one(Fretmonk.Billing.SalesState).open
      assert conn |> post(~p"/__test__/sales", %{"open" => "false"}) |> response(204)
      refute Repo.one(Fretmonk.Billing.SalesState).open
      assert conn |> post(~p"/__test__/sales", %{"open" => "maybe"}) |> response(400)
      refute Sales.open?()
    end

    test "POST /__test__/billing/paid-until moves the end of the signed-in account's period", %{
      conn: conn,
      user: user
    } do
      Repo.insert!(%ProEntitlement{
        user_id: user.id,
        paid_until: DateTime.utc_now(:second),
        source: :pix
      })

      soon = DateTime.utc_now(:second) |> DateTime.add(3, :day)

      assert conn
             |> post(~p"/__test__/billing/paid-until", %{
               "paid_until" => DateTime.to_iso8601(soon)
             })
             |> response(204)

      assert Repo.get!(ProEntitlement, user.id).paid_until == soon

      assert conn
             |> post(~p"/__test__/billing/paid-until", %{"paid_until" => "soon"})
             |> response(400)
    end

    test "POST /__test__/billing/trial puts the signed-in account's trial at a state and an instant",
         %{conn: conn, user: user} do
      Sales.put(true, "test")
      Repo.delete_all(Fretmonk.Billing.Trial)
      start = DateTime.utc_now(:second) |> DateTime.add(-5, :day)

      assert conn
             |> post(~p"/__test__/billing/trial", %{
               "state" => "running",
               "starts_at" => DateTime.to_iso8601(start)
             })
             |> response(204)

      trial = Repo.get!(Fretmonk.Billing.Trial, user.id)
      assert trial.state == :running
      assert trial.starts_at == start
      assert DateTime.diff(trial.ends_at, start) == 14 * 86_400
      assert Repo.get!(Fretmonk.Accounts.User, user.id).tier == :pro

      assert conn |> post(~p"/__test__/billing/trial", %{"state" => "ended"}) |> response(204)
      assert Repo.get!(Fretmonk.Billing.Trial, user.id).state == :ended

      assert conn |> post(~p"/__test__/billing/trial", %{"state" => "none"}) |> response(204)
      assert Repo.get(Fretmonk.Billing.Trial, user.id) == nil
      assert Repo.get!(Fretmonk.Accounts.User, user.id).tier == :free

      assert conn |> post(~p"/__test__/billing/trial", %{"state" => "bogus"}) |> response(400)

      assert conn
             |> post(~p"/__test__/billing/trial", %{"state" => "running", "starts_at" => "x"})
             |> response(400)
    end

    test "POST /__test__/billing/trial-sweep ends a due trial at the given instant",
         %{conn: conn, user: user} do
      Sales.put(true, "test")
      Repo.delete_all(Fretmonk.Billing.Trial)
      start = DateTime.utc_now(:second) |> DateTime.add(-11, :day)

      conn
      |> post(~p"/__test__/billing/trial", %{
        "state" => "running",
        "starts_at" => DateTime.to_iso8601(start)
      })
      |> response(204)

      past_end = start |> DateTime.add(14 * 86_400 + 60) |> DateTime.to_iso8601()

      assert %{"ended" => 1} =
               conn
               |> post(~p"/__test__/billing/trial-sweep", %{"now" => past_end})
               |> json_response(200)

      assert Repo.get!(Fretmonk.Billing.Trial, user.id).state == :ended
      assert Repo.get!(Fretmonk.Accounts.User, user.id).tier == :free
    end

    test "POST /__test__/billing/launch/open and close run the team action; cancel-in-product toggles its flag",
         %{conn: conn, user: user} do
      Sales.put(false, "test")
      Repo.delete_all(Fretmonk.Billing.Trial)

      assert %{"result" => "refused", "missing" => ["terms_statement", "test_purchase_statement"]} =
               conn
               |> post(~p"/__test__/billing/launch/open", %{"by" => "Ana"})
               |> json_response(200)

      refute Sales.open?()

      params = %{"by" => "Ana", "terms_published" => "true", "test_purchase_passed" => true}

      assert %{"result" => "opened", "info" => %{"kind" => "open", "trials_granted" => 1}} =
               conn |> post(~p"/__test__/billing/launch/open", params) |> json_response(200)

      assert Sales.open?()
      assert Repo.get!(Fretmonk.Billing.Trial, user.id).origin == :at_opening

      assert %{"result" => "already_open"} =
               conn |> post(~p"/__test__/billing/launch/open", params) |> json_response(200)

      assert %{"result" => "closed", "info" => %{"trials_paused" => 1}} =
               conn
               |> post(~p"/__test__/billing/launch/close", %{"by" => "Ana"})
               |> json_response(200)

      refute Sales.open?()

      on_exit(fn -> Application.put_env(:fretmonk, :cancel_in_product, true) end)

      assert conn
             |> post(~p"/__test__/billing/cancel-in-product", %{"available" => "false"})
             |> response(204)

      refute Fretmonk.Billing.cancel_in_product?()

      assert conn
             |> post(~p"/__test__/billing/cancel-in-product", %{"available" => "true"})
             |> response(204)

      assert Fretmonk.Billing.cancel_in_product?()
      assert conn |> post(~p"/__test__/billing/cancel-in-product", %{}) |> response(400)
    end

    test "GET /__test__/billing/pix-reminder-link gives the account a working stop link", %{
      conn: conn,
      user: user
    } do
      body = conn |> get(~p"/__test__/billing/pix-reminder-link") |> json_response(200)

      assert "/pro/reminders/off/" <> token = body["path"]
      assert {:ok, _locale} = Fretmonk.Billing.pix_reminder_off_locale(token)
      assert Repo.get!(ProEntitlement, user.id).source == :pix

      # A second call keeps the entitlement and the same link.
      assert conn |> get(~p"/__test__/billing/pix-reminder-link") |> json_response(200) == body
    end

    test "POST /__test__/payments/confirm sends a signed paid event that the webhook queues", %{
      conn: conn,
      user: user
    } do
      purchase = purchase_fixture(user, %{})

      params = %{"purchase_id" => purchase.id, "kind" => "paid"}
      assert conn |> post(~p"/__test__/payments/confirm", params) |> response(204)

      assert_enqueued(worker: ApplyEvent, args: %{"purchase_id" => purchase.id})
      assert length(all_enqueued(worker: ApplyEvent)) == 2
    end

    test "a Pix purchase is confirmed by the Pix event", %{conn: conn, user: user} do
      purchase = purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1900})
      params = %{"purchase_id" => purchase.id, "kind" => "paid"}

      assert conn |> post(~p"/__test__/payments/confirm", params) |> response(204)
      assert [%{args: %{"type" => "payment_intent.succeeded"}}] = all_enqueued(worker: ApplyEvent)
    end

    test "a refusal and a repeated renewal are queued once per event", %{conn: conn, user: user} do
      purchase = purchase_fixture(user, %{})

      refused = %{"purchase_id" => purchase.id, "kind" => "refused"}
      assert conn |> post(~p"/__test__/payments/confirm", refused) |> response(204)

      renewal = %{"purchase_id" => purchase.id, "kind" => "renewal", "repeat" => "2"}
      assert conn |> post(~p"/__test__/payments/confirm", renewal) |> response(204)

      types = for job <- all_enqueued(worker: ApplyEvent), do: job.args["type"]
      assert Enum.sort(types) == ["invoice.paid", "payment_intent.payment_failed"]
    end

    test "confirm answers 422 for an unknown purchase, kind or repeat", %{conn: conn, user: user} do
      purchase = purchase_fixture(user, %{})

      for params <- [
            %{"purchase_id" => Ecto.UUID.generate(), "kind" => "paid"},
            %{"purchase_id" => "nope", "kind" => "paid"},
            %{"purchase_id" => purchase.id, "kind" => "gift"},
            %{"purchase_id" => purchase.id, "kind" => "paid", "repeat" => "0"},
            %{"purchase_id" => purchase.id, "kind" => "paid", "delay_s" => "-1"}
          ] do
        assert conn |> post(~p"/__test__/payments/confirm", params) |> response(422)
      end

      assert all_enqueued(worker: ApplyEvent) == []
    end

    test "POST /__test__/payments/forged is refused by the webhook and recorded", %{
      conn: conn,
      user: user
    } do
      purchase = purchase_fixture(user, %{})

      assert conn
             |> post(~p"/__test__/payments/forged", %{"purchase_id" => purchase.id})
             |> response(204)

      assert [%PaymentIssue{kind: :forged}] = Repo.all(PaymentIssue)
      assert all_enqueued(worker: ApplyEvent) == []
    end

    test "POST /__test__/payments/down switches the company down and up", %{conn: conn} do
      assert conn |> post(~p"/__test__/payments/down", %{"on" => "true"}) |> response(204)
      assert Store.down?()
      assert conn |> post(~p"/__test__/payments/down", %{"on" => "false"}) |> response(204)
      refute Store.down?()
      assert conn |> post(~p"/__test__/payments/down", %{}) |> response(400)
    end

    test "POST /__test__/payments/expire expires the Pix code now", %{conn: conn, user: user} do
      purchase =
        purchase_fixture(user, %{
          method: :pix,
          currency: :brl,
          amount: 1900,
          expires_at: DateTime.utc_now(:second) |> DateTime.add(1, :hour)
        })

      params = %{"purchase_id" => purchase.id}
      assert conn |> post(~p"/__test__/payments/expire", params) |> response(204)
      assert %Purchase{state: :expired} = Repo.get!(Purchase, purchase.id)

      assert conn |> post(~p"/__test__/payments/expire", %{"purchase_id" => "x"}) |> response(422)
    end
  end
end
