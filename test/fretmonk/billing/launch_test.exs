defmodule Fretmonk.Billing.LaunchTest do
  # Switches the sales state, a singleton row, and the global flags the refusals read
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [pix_period!: 2]
  import Fretmonk.LaunchHelpers
  import Fretmonk.TrialFixtures

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing.{Launch, Sales, SalesOpening, SalesState, Trial}
  alias Fretmonk.Billing.Workers.DeliverTrialEmail

  @day 86_400
  @now ~U[2027-02-01 12:00:00Z]

  @statements [by: "Ana", terms_published: true, test_purchase_passed: true, now: @now]

  defp open!(opts \\ []) do
    assert {:opened, info} = Launch.open(Keyword.merge(@statements, opts))
    info
  end

  defp state, do: Repo.get!(SalesState, 1)
  defp openings, do: Repo.all(from o in SalesOpening, order_by: o.id)

  setup do
    Sales.put(false, "test")
    :ok
  end

  describe "refusal" do
    test "lists every missing item, in order, and writes nothing" do
      Application.put_env(:fretmonk, :cancel_in_product, false)
      on_exit(fn -> Application.put_env(:fretmonk, :cancel_in_product, true) end)
      user = user_fixture()

      assert {:refused, [:cancel_in_product, :terms_statement, :test_purchase_statement]} =
               Launch.open(by: " ", now: @now)

      refute state().open
      assert is_nil(state().first_opened_at)
      assert openings() == []
      assert Repo.all(Trial) == []
      assert Repo.reload!(user).tier == :pro
      assert enqueued_count(DeliverTrialEmail) == 0
    end

    test "names the prices and the seller when they are not set" do
      prices = Application.get_env(:fretmonk, Fretmonk.Entitlements)

      Application.put_env(
        :fretmonk,
        Fretmonk.Entitlements,
        Keyword.merge(prices, prices: %{}, seller: %{})
      )

      on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Entitlements, prices) end)

      assert {:refused, [:prices, :seller_name]} = Launch.open(@statements)
      assert openings() == []
    end

    test "a missing statement is refused alone" do
      assert {:refused, [:terms_statement]} =
               Launch.open(Keyword.put(@statements, :terms_published, false))

      assert {:refused, [:terms_statement]} = Launch.open(Keyword.delete(@statements, :by))

      assert {:refused, [:test_purchase_statement]} =
               Launch.open(Keyword.put(@statements, :test_purchase_passed, false))
    end
  end

  describe "opening" do
    test "opens, records the opening once and gives each account one trial" do
      users = for _ <- 1..3, do: user_fixture()

      info = open!()
      assert %{at: @now, kind: :open, trials_granted: 3, trials_resumed: 0} = info
      assert info.announcements_enqueued == 3

      assert Sales.open?()
      assert state().first_opened_at == @now

      assert [
               %SalesOpening{
                 kind: :open,
                 at: @now,
                 run_by: "Ana",
                 terms_published_statement: true,
                 test_purchase_statement: true,
                 trials_granted: 3,
                 announcements_enqueued: 3
               }
             ] = openings()

      for user <- users do
        assert %Trial{origin: :at_opening, state: :running, starts_at: @now} =
                 trial = Repo.get!(Trial, user.id)

        assert DateTime.diff(trial.ends_at, trial.starts_at) == 14 * @day
        assert trial.announced_at == @now
        assert trial.announcement_email_state == :pending
        assert Repo.reload!(user).tier == :pro

        assert enqueued_count(DeliverTrialEmail, %{"user_id" => user.id, "kind" => "announcement"}) ==
                 1
      end
    end

    test "an account with billing history gets no trial and keeps its paid tier rule" do
      paid = user_fixture()
      pix_period!(paid, DateTime.add(@now, 3 * @day))
      lapsed = user_fixture()
      pix_period!(lapsed, DateTime.add(@now, -3 * @day))
      plain = user_fixture()

      assert %{trials_granted: 1} = open!()

      assert is_nil(Repo.get(Trial, paid.id))
      assert is_nil(Repo.get(Trial, lapsed.id))
      assert %Trial{} = Repo.get(Trial, plain.id)

      assert Repo.reload!(paid).tier == :pro
      assert Repo.reload!(lapsed).tier == :free
      assert Repo.reload!(plain).tier == :pro
    end

    test "a second run changes nothing: no start date, no email" do
      users = for _ <- 1..2, do: user_fixture()
      open!()
      before = Repo.all(from t in Trial, order_by: t.user_id)

      assert {:already_open, %{since: @now, trials_granted: 0, announcements_enqueued: 0}} =
               Launch.open(Keyword.put(@statements, :now, DateTime.add(@now, 3600)))

      assert Repo.all(from t in Trial, order_by: t.user_id) == before
      assert length(openings()) == 1
      assert enqueued_count(DeliverTrialEmail) == length(users)
    end

    test "two overlapping runs produce one opening" do
      for _ <- 1..3, do: user_fixture()
      owner = self()

      results =
        for _ <- 1..2 do
          Task.async(fn ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, owner, self())
            Launch.open(@statements)
          end)
        end
        |> Task.await_many(10_000)

      assert [:already_open, :opened] = results |> Enum.map(&elem(&1, 0)) |> Enum.sort()
      assert length(openings()) == 1
      assert Repo.aggregate(Trial, :count) == 3
      assert enqueued_count(DeliverTrialEmail) == 3
    end

    test "a run interrupted after the commit and run again completes the announcements only" do
      users = for _ <- 1..3, do: user_fixture()
      open!()

      # The run died between the commit and the queueing of two announcements.
      [a, b | _] = users

      Repo.update_all(from(t in Trial, where: t.user_id in ^[a.id, b.id]),
        set: [announced_at: nil, announcement_email_state: nil]
      )

      Repo.delete_all(
        from j in Oban.Job, where: fragment("?->>'user_id' = ANY(?)", j.args, ^[a.id, b.id])
      )

      assert {:already_open, %{trials_granted: 0, announcements_enqueued: 2}} =
               Launch.open(@statements)

      assert enqueued_count(DeliverTrialEmail) == 3
      assert enqueued_count(DeliverTrialEmail, %{"user_id" => a.id}) == 1

      assert {:already_open, %{announcements_enqueued: 0}} = Launch.open(@statements)
      assert enqueued_count(DeliverTrialEmail) == 3
    end

    test "an account created after an interrupted run and before the re-run still gets its trial" do
      open!()
      late = user_fixture()
      Repo.delete_all(from t in Trial, where: t.user_id == ^late.id)

      assert {:already_open, %{trials_granted: 1}} = Launch.open(@statements)
      assert %Trial{} = Repo.get(Trial, late.id)
    end

    test "an account deleted before the queueing gets no email" do
      [gone, stays] = for _ <- 1..2, do: user_fixture()
      open!(now: @now)
      Repo.update_all(from(t in Trial), set: [announced_at: nil, announcement_email_state: nil])
      Repo.delete_all(Oban.Job)
      Repo.delete!(Repo.get!(User, gone.id))

      assert {:already_open, %{announcements_enqueued: 1}} = Launch.open(@statements)
      assert enqueued_count(DeliverTrialEmail, %{"user_id" => stays.id}) == 1
      assert enqueued_count(DeliverTrialEmail, %{"user_id" => gone.id}) == 0
    end

    test "an email that cannot be delivered is recorded as failed and the trial stays" do
      user = user_fixture()
      assert %{trials_granted: 1} = open!()

      mailer = Application.fetch_env!(:fretmonk, Fretmonk.Reminders.Mailer)
      Application.put_env(:fretmonk, Fretmonk.Reminders.Mailer, adapter: __MODULE__.Failing)
      on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Reminders.Mailer, mailer) end)

      first = DateTime.to_iso8601(DateTime.add(DateTime.utc_now(), -25 * 3600))
      args = %{"user_id" => user.id, "kind" => "announcement", "first_attempt_at" => first}

      assert {:cancel, :window_passed} = perform_job(DeliverTrialEmail, args)

      assert %Trial{state: :running, announcement_email_state: :failed} =
               Repo.get!(Trial, user.id)

      assert Repo.reload!(user).tier == :pro
    end

    @tag timeout: 120_000
    test "1,000 accounts, opened twice, in under 5 seconds" do
      now = DateTime.utc_now(:second)

      rows =
        for n <- 1..1000 do
          %{
            id: Ecto.UUID.generate(),
            name: "P#{n}",
            email: "p#{n}@example.com",
            locale: "en-US",
            provider: :google,
            last_access_at: now,
            tier: :pro,
            inserted_at: now,
            updated_at: now
          }
        end

      for chunk <- Enum.chunk_every(rows, 200), do: Repo.insert_all(User, chunk)
      assert Repo.aggregate(User, :count) >= 1000

      {micros, _} =
        :timer.tc(fn ->
          assert {:opened, %{trials_granted: 1000}} =
                   Launch.open(Keyword.put(@statements, :now, now))

          assert {:already_open, %{trials_granted: 0, announcements_enqueued: 0}} =
                   Launch.open(@statements)
        end)

      assert micros < 5_000_000
    end
  end

  describe "closing and reopening" do
    test "pauses running trials with their days left, makes everyone Pro, and resumes them" do
      user = user_fixture()
      open!()

      trial_fixture(user,
        state: :running,
        starts_at: @now,
        origin: :at_opening,
        announced_at: @now,
        announcement_email_state: :sent
      )

      close_at = DateTime.add(@now, 5 * @day)

      assert {:closed, %{at: ^close_at, trials_paused: 1}} =
               Launch.close(by: "Ana", now: close_at)

      refute Sales.open?()

      trial = Repo.get!(Trial, user.id)
      assert trial.state == :paused
      assert trial.remaining_seconds == 9 * @day
      assert Repo.reload!(user).tier == :pro

      assert [
               %SalesOpening{kind: :open},
               %SalesOpening{
                 kind: :close,
                 trials_paused: 1,
                 trials_granted: 0,
                 terms_published_statement: false,
                 test_purchase_statement: false
               }
             ] = openings()

      assert {:already_closed, %{}} = Launch.close(by: "Ana", now: close_at)

      reopen_at = DateTime.add(@now, 40 * @day)

      assert {:opened,
              %{kind: :reopen, trials_resumed: 1, trials_granted: 0, announcements_enqueued: 0}} =
               Launch.open(Keyword.put(@statements, :now, reopen_at))

      trial = Repo.get!(Trial, user.id)
      assert trial.state == :running
      assert trial.ends_at == DateTime.add(reopen_at, 9 * @day)
      assert is_nil(trial.remaining_seconds)
      assert state().first_opened_at == @now
    end

    test "a reopening gives a trial to accounts made while closed, and announces only them" do
      first = user_fixture()
      open!()
      Launch.close(by: "Ana", now: DateTime.add(@now, @day))
      newcomer = user_fixture()

      assert {:opened, %{kind: :reopen, trials_granted: 1, announcements_enqueued: 1}} =
               Launch.open(Keyword.put(@statements, :now, DateTime.add(@now, 2 * @day)))

      assert enqueued_count(DeliverTrialEmail, %{"user_id" => first.id}) == 1
      assert enqueued_count(DeliverTrialEmail, %{"user_id" => newcomer.id}) == 1
    end
  end

  describe "one trial per account (US5)" do
    test "an ended trial stays Free and trial-less through reopening, re-running and re-signing in" do
      user = user_fixture()
      open!()
      started = DateTime.add(@now, -20 * @day)
      ended = trial_fixture(user, state: :ended, starts_at: started, origin: :at_opening)
      user |> Ecto.Changeset.change(tier: :free) |> Repo.update!()

      assert {:already_open, _} = Launch.open(@statements)

      assert {:closed, %{trials_paused: 0}} =
               Launch.close(by: "Ana", now: DateTime.add(@now, @day))

      assert {:opened, %{kind: :reopen, trials_granted: 0, trials_resumed: 0}} =
               Launch.open(Keyword.put(@statements, :now, DateTime.add(@now, 2 * @day)))

      assert {:already_open, _} = Launch.open(@statements)

      # A new sign-in of the same account is not a sign-up: nothing is granted.
      assert :exists =
               Fretmonk.Billing.Trials.grant_at_sign_up!(user, DateTime.add(@now, 3 * @day))

      assert 0 = Fretmonk.Billing.Trials.grant_missing(now: DateTime.add(@now, 3 * @day))

      assert %Trial{state: :ended, starts_at: starts_at, ends_at: ends_at} =
               Repo.get!(Trial, user.id)

      assert starts_at == ended.starts_at
      assert ends_at == ended.ends_at
      assert Repo.reload!(user).tier == :free
    end

    test "an account with past subscriptions, entitlements or applied payments gets none" do
      import Fretmonk.SubscriptionFixtures

      lapsed_pix = user_fixture()
      pix_period!(lapsed_pix, DateTime.add(@now, -3 * @day))
      canceled = Fretmonk.BillingFixtures.free!(user_fixture())
      card_account!(canceled)
      Fretmonk.BillingFixtures.free!(canceled)
      plain = user_fixture()

      assert %{trials_granted: 1} = open!()
      assert Repo.get(Trial, lapsed_pix.id) == nil
      assert Repo.get(Trial, canceled.id) == nil
      assert %Trial{} = Repo.get(Trial, plain.id)

      # Later at-sign-up and bulk grants never reach them either.
      assert Fretmonk.Billing.Trials.grant_missing(now: @now) == 0
      assert Repo.get(Trial, lapsed_pix.id) == nil
      assert Repo.get(Trial, canceled.id) == nil
    end

    test "trials.user_id is structurally unique" do
      user = user_fixture()
      trial_fixture(user, state: :running)

      assert_raise Ecto.ConstraintError, fn ->
        Repo.insert!(%Trial{
          user_id: user.id,
          origin: :at_sign_up,
          state: :running,
          starts_at: @now,
          ends_at: DateTime.add(@now, 14 * @day)
        })
      end
    end

    test "a re-signup while open gets exactly one new trial, while closed none until the next opening" do
      open!()
      gone = user_fixture()
      assert %Trial{} = Repo.get(Trial, gone.id)

      assert {:ok, _} =
               Fretmonk.Accounts.delete_own_account(
                 Fretmonk.ExercisesFixtures.scope_fixture(gone)
               )

      assert Repo.get(Trial, gone.id) == nil

      again = user_fixture(%{email: gone.email})
      assert again.id != gone.id
      assert Repo.aggregate(from(t in Trial, where: t.user_id == ^again.id), :count) == 1

      Launch.close(by: "Ana", now: DateTime.add(@now, @day))

      assert {:ok, _} =
               Fretmonk.Accounts.delete_own_account(
                 Fretmonk.ExercisesFixtures.scope_fixture(again)
               )

      closed_signup = user_fixture(%{email: gone.email})
      assert Repo.get(Trial, closed_signup.id) == nil

      assert {:opened, %{kind: :reopen, trials_granted: 1}} =
               Launch.open(Keyword.put(@statements, :now, DateTime.add(@now, 2 * @day)))

      assert %Trial{origin: :at_opening} = Repo.get(Trial, closed_signup.id)
    end
  end

  describe "status/0" do
    test "reports the state and the trials and emails per state" do
      user_fixture()
      assert %{open: false, first_opened_at: nil, trials: %{}} = Launch.status()

      open!()

      assert %{
               open: true,
               first_opened_at: @now,
               trials: %{running: 1},
               announcement_emails: %{pending: 1}
             } =
               Launch.status()
    end
  end

  test "Launch is not reachable from any product route" do
    refute Enum.any?(FretmonkWeb.Router.__routes__(), fn route ->
             route.plug == Fretmonk.Billing.Launch
           end)
  end

  defmodule Failing do
    use Swoosh.Adapter

    @impl true
    def deliver(_email, _config), do: {:error, :down}
  end
end
