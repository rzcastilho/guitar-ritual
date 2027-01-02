defmodule Fretmonk.Accounts.TrialGrantTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use Fretmonk.DataCase, async: false

  import Ecto.Query
  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.{EmailSignIn, EmailSignInLink, SignInMethods}
  alias Fretmonk.Billing.{Sales, Trial, Trials}

  @device :crypto.hash(:sha256, "device-nonce")

  defp trials_of(user), do: Repo.all(from t in Trial, where: t.user_id == ^user.id)

  defp email_sign_in!(address) do
    {:ok, :queued} =
      EmailSignIn.request_link(address,
        return_to: nil,
        locale: "en-US",
        place: "127.0.0.1",
        device_hash: @device
      )

    token = EmailSignIn.new_token()

    Repo.update_all(from(l in EmailSignInLink, where: l.email == ^address),
      set: [token_hash: EmailSignIn.hash_token(token)]
    )

    {:created, user, _} = EmailSignIn.consume(token, "en-US")
    user
  end

  describe "with sales open" do
    setup do
      Sales.put(true, "test")
      :ok
    end

    test "a Google sign-up creates the account with one running trial" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity(), "en-US")

      assert [%Trial{origin: :at_sign_up, state: :running} = trial] = trials_of(user)
      assert DateTime.diff(trial.ends_at, trial.starts_at) == 14 * 86_400
    end

    test "an email sign-up creates the account with one running trial" do
      user = email_sign_in!("ana@example.com")
      assert [%Trial{origin: :at_sign_up, state: :running}] = trials_of(user)
    end

    test "a returning sign-in does not give another trial" do
      identity = valid_identity()
      {:ok, user} = Accounts.sign_in_with_identity(identity, "en-US")
      Repo.delete_all(Trial)

      {:ok, _} = Accounts.sign_in_with_identity(identity, "en-US")
      assert trials_of(user) == []
    end

    test "linking a sign-in method to an account without a trial does not give one" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity(), "en-US")
      Repo.delete_all(Trial)

      assert {:ok, _} = SignInMethods.add_email(user.id, "linked@example.com")
      assert trials_of(user) == []
    end
  end

  describe "with sales closed" do
    test "a new account has no trial" do
      Sales.put(false, "test")
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity(), "en-US")
      assert trials_of(user) == []
    end
  end

  describe "a sign-up beside the opening grant" do
    test "every account ends with exactly one trial, whichever came first" do
      Sales.put(false, "test")
      before_open = for _ <- 1..3, do: user_fixture()

      Sales.put(true, "test")
      assert 3 <= Trials.grant_missing(origin: :at_opening)
      after_open = for _ <- 1..3, do: user_fixture()
      assert 0 == Trials.grant_missing(origin: :at_opening)

      for user <- before_open ++ after_open do
        assert [%Trial{}] = trials_of(user)
      end
    end
  end
end
