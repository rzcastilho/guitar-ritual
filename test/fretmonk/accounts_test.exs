defmodule Fretmonk.AccountsTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Exercises.FaultInjection

  import Ecto.Query
  import Fretmonk.AccountsFixtures
  import Fretmonk.PlansFixtures, only: []

  describe "display name step" do
    test "only an email account without a name is pending" do
      assert Accounts.display_name_pending?(email_user_fixture(nil, name: nil))
      assert Accounts.display_name_pending?(email_user_fixture(nil, name: "  "))
      refute Accounts.display_name_pending?(email_user_fixture(nil, name: "Ana"))
      refute Accounts.display_name_pending?(user_fixture())
    end

    test "a pending account shows the catalog default, never the address" do
      user = email_user_fixture("ana@example.com", name: nil)
      refute Accounts.display_name(user) =~ "ana@example.com"
      assert Accounts.display_name(user) != ""
    end

    test "save_display_name/2 trims and saves the scope's own user" do
      user = email_user_fixture(nil, name: nil)
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

      assert {:ok, saved} = Accounts.save_display_name(scope, %{"name" => "  Ana Maria  "})
      assert saved.name == "Ana Maria"
      refute Accounts.display_name_pending?(saved)
    end

    test "save_display_name/2 refuses empty, long and address-shaped names" do
      user = email_user_fixture(nil, name: nil)
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

      for name <- ["", "   ", String.duplicate("a", 61), "a@b.co"] do
        assert {:error, %Ecto.Changeset{valid?: false}} =
                 Accounts.save_display_name(scope, %{"name" => name})
      end

      assert Repo.get!(User, user.id).name == nil
    end

    test "change_display_name/2 validates without writing" do
      user = email_user_fixture(nil, name: nil)
      refute Accounts.change_display_name(user, %{"name" => ""}).valid?
      assert Accounts.change_display_name(user, %{"name" => "Ana"}).valid?
    end
  end

  describe "account deletion and chords" do
    import Fretmonk.ExercisesFixtures

    test "delete_own_account/1 removes the exercises with their chords" do
      scope = scope_fixture(user_fixture())

      {:ok, exercise, _} =
        Fretmonk.Exercises.create_exercise(scope, exercise_attrs_with_chords())

      assert exercise.chords != []
      assert {:ok, _} = Accounts.delete_own_account(scope)
      assert Repo.get(Fretmonk.Exercises.Exercise, exercise.id) == nil
    end
  end

  describe "account deletion and the trial (spec 072, FR-020)" do
    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
    import Fretmonk.TrialFixtures, only: [trial_fixture: 2]

    alias Fretmonk.Billing.Trial

    test "erases the trial and leaves no row that refers to the deleted account" do
      user = user_fixture()
      trial_fixture(user, state: :ended)
      other = user_fixture()
      trial_fixture(other, state: :running)
      before = trace_counts()

      assert {:ok, _} = Accounts.delete_own_account(scope_fixture(user))

      assert Repo.get(Trial, user.id) == nil
      assert %Trial{} = Repo.get(Trial, other.id)
      assert Repo.aggregate(from(t in Trial, where: t.user_id == ^user.id), :count) == 0

      # Only the trial row is gone: no other table gains a row (no tombstone, no ledger).
      after_counts = trace_counts()
      assert after_counts == %{before | trials: before.trials - 1, users: before.users - 1}
    end

    defp trace_counts do
      tables = ~w(users trials sales_state sales_openings subscriptions pro_entitlements payments)

      Map.new(tables, fn table ->
        %{rows: [[count]]} = Repo.query!("SELECT count(*) FROM #{table}")
        {String.to_atom(table), count}
      end)
    end
  end

  describe "account deletion and the subscription" do
    import Fretmonk.BillingFixtures, only: [free!: 1]
    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
    import Fretmonk.SubscriptionFixtures

    alias Fretmonk.Billing.Subscription
    alias Fretmonk.Billing.Workers.CancelDeletedSubscription

    test "delete_own_account/1 ends the subscription and queues its cancellation in one step" do
      user = free!(user_fixture())
      sub = card_account!(user)

      assert {:ok, _} = Accounts.delete_own_account(scope_fixture(user))

      assert Repo.get(User, user.id) == nil

      assert %{state: :ended, ended_reason: :account_deleted, user_id: nil} =
               Repo.get!(Subscription, sub.id)

      assert_enqueued(
        worker: CancelDeletedSubscription,
        args: %{"subscription_ref" => sub.provider_subscription_ref}
      )

      refute_enqueued(worker: Fretmonk.Billing.Workers.DeliverSubscriptionEmail)
    end

    test "a deletion that fails leaves the subscription and the queue untouched" do
      user = free!(user_fixture())
      sub = card_account!(user)

      FaultInjection.fail_next!(:account_delete, user.id)
      assert {:error, :failed} = Accounts.delete_own_account(scope_fixture(user))

      assert Repo.get!(Subscription, sub.id).state == :active
      assert all_enqueued(worker: CancelDeletedSubscription) == []
    end

    test "an account without a subscription deletes as before" do
      user = user_fixture()
      assert {:ok, _} = Accounts.delete_own_account(scope_fixture(user))
      assert all_enqueued(worker: CancelDeletedSubscription) == []
    end
  end

  describe "account deletion and publications" do
    alias Fretmonk.Publications.Publication
    alias Fretmonk.Plans.Plan

    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
    import Fretmonk.PublicationsFixtures

    setup do
      author = scope_fixture(user_fixture())
      published = publication_fixture(author)
      withdrawn_plan = publishable_plan_fixture(author)
      withdrawn = publication_fixture(author, withdrawn_plan)
      {:ok, _} = Fretmonk.Publications.withdraw(author, Ecto.UUID.generate(), withdrawn_plan.id)

      reader = scope_fixture(user_fixture())

      {:ok, %{plan: copy}} =
        Fretmonk.Plans.copy_publication(reader, Ecto.UUID.generate(), published.id)

      %{author: author, ids: [published.id, withdrawn.id], copy: copy}
    end

    test "delete_own_account/1 erases every publication, copies stay", ctx do
      assert {:ok, _} = Accounts.delete_own_account(ctx.author)
      assert Repo.all(from p in Publication, where: p.id in ^ctx.ids) == []
      assert %Plan{origin: :community} = Repo.get!(Plan, ctx.copy.id)
    end

    test "delete_account/1 erases every publication, copies stay", ctx do
      assert {:ok, _} = Accounts.delete_account(ctx.author.user)
      assert Repo.all(from p in Publication, where: p.id in ^ctx.ids) == []
      assert %Plan{origin: :community} = Repo.get!(Plan, ctx.copy.id)
    end
  end

  describe "account deletion and reports (039)" do
    alias Fretmonk.Reports
    alias Fretmonk.Reports.Report

    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
    import Fretmonk.ReportsFixtures

    setup do
      reporter = user_fixture()
      pending = report_fixture(reporter)
      forwarded = report_fixture(reporter, nil, forwarded_at: DateTime.utc_now())
      %{reporter: reporter, pending: pending, forwarded: forwarded}
    end

    defp assert_detached(ctx) do
      for report <- [ctx.pending, ctx.forwarded] do
        reloaded = Repo.get!(Report, report.id)
        assert reloaded.reporter_id == nil
        assert reloaded.reporter_name == nil
      end

      assert Repo.get!(Report, ctx.forwarded.id).forwarded_at
      assert is_nil(Repo.get!(Report, ctx.pending.id).forwarded_at)

      payload = Reports.payload(Reports.get_for_forwarding(ctx.pending.id))
      assert payload["reporter"] == %{"id" => nil, "name" => "deleted account"}
    end

    test "delete_account/1 detaches the reporter", ctx do
      assert {:ok, _} = Accounts.delete_account(ctx.reporter)
      assert_detached(ctx)
    end

    test "delete_own_account/1 detaches the reporter", ctx do
      assert {:ok, _} = Accounts.delete_own_account(scope_fixture(ctx.reporter))
      assert_detached(ctx)
    end

    test "deleting the author erases reports about their publications" do
      publication = reportable_publication_fixture()
      report = report_fixture(user_fixture(), publication)

      assert {:ok, _} = Accounts.delete_account(%User{id: publication.user_id})
      assert Repo.get(Report, report.id) == nil
    end
  end

  describe "account deletion and moderation records (040, FR-021)" do
    alias Fretmonk.Moderation
    alias Fretmonk.Moderation.Record
    alias Fretmonk.Publications.Publication

    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
    import Fretmonk.ModerationFixtures
    import Fretmonk.PublicationsFixtures
    import Fretmonk.ReportsFixtures

    setup do
      Fretmonk.TemplatesFixtures.template_fixture(%{key: "chromatic-1-2-3-4"})
      {identity, _token} = team_identity_fixture(%{label: "Ana (moderation)"})
      author = scope_fixture(user_fixture())
      publication = publication_fixture(author)
      report = report_fixture(user_fixture(), publication)
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{"reason" => "private reason"})

      other = publication_fixture(scope_fixture(user_fixture()))
      {:ok, _} = Moderation.withdraw(identity, other.id, %{"reason" => "other reason"})

      %{author: author, publication: publication, report: report, other: other}
    end

    defp author_records(publication_id),
      do: Repo.all(from r in Record, where: r.publication_id == ^publication_id)

    defp assert_cleared(ctx) do
      assert [record] = author_records(ctx.publication.id)

      assert %{
               action: :withdraw,
               outcome: :changed,
               reason: nil,
               identity_label: "Ana (moderation)",
               prior_state: :published,
               resulting_state: :withdrawn_by_team,
               publication_id: id
             } = record

      assert id == ctx.publication.id
      assert %DateTime{} = record.occurred_at

      assert Repo.get(Publication, ctx.publication.id) == nil
      assert Repo.get(Fretmonk.Reports.Report, ctx.report.id) == nil
      assert [%{reason: "other reason"}] = author_records(ctx.other.id)
    end

    test "delete_account/1 clears reasons and keeps the rest", ctx do
      assert {:ok, _} = Accounts.delete_account(ctx.author.user)
      assert_cleared(ctx)
    end

    test "delete_own_account/1 clears reasons and keeps the rest", ctx do
      assert {:ok, _} = Accounts.delete_own_account(ctx.author)
      assert_cleared(ctx)
    end
  end

  describe "sign_in_with_identity/2 language" do
    test "a new account gets the detected language" do
      assert {:ok, %User{locale: "en-US"}} =
               Accounts.sign_in_with_identity(valid_identity(), "en-US")

      assert {:ok, %User{locale: "pt-BR"}} =
               Accounts.sign_in_with_identity(valid_identity(), "pt-BR")
    end

    test "an unsupported or missing language falls back to the default" do
      default = Fretmonk.Languages.default()

      assert {:ok, %User{locale: ^default}} =
               Accounts.sign_in_with_identity(valid_identity(), "xx")

      assert {:ok, %User{locale: ^default}} = Accounts.sign_in_with_identity(valid_identity())
    end

    test "an existing account keeps its language on a later sign-in" do
      identity = valid_identity()
      {:ok, first} = Accounts.sign_in_with_identity(identity, "pt-BR")

      assert {:ok, again} = Accounts.sign_in_with_identity(identity, "en-US")
      assert again.id == first.id
      assert again.locale == "pt-BR"
      assert Repo.get!(User, first.id).locale == "pt-BR"
    end

    test "locale_changeset rejects an unsupported language and accepts a supported one" do
      user = %User{locale: "pt-BR"}
      refute User.locale_changeset(user, %{locale: "xx-YY"}).valid?
      refute User.locale_changeset(user, %{locale: nil}).valid?
      assert User.locale_changeset(user, %{locale: "en-US"}).valid?
    end

    test "identity_changeset ignores a locale in the attributes" do
      cs = User.identity_changeset(%User{locale: "pt-BR"}, %{email: "a@b.co", locale: "en-US"})
      refute Map.has_key?(cs.changes, :locale)
    end
  end

  describe "update_locale/2" do
    defp scope_for(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

    test "stores a supported language for the scope's own user only" do
      user = user_fixture()
      other = user_fixture()

      assert {:ok, %User{locale: "en-US"}} = Accounts.update_locale(scope_for(user), "en-US")
      assert Repo.get!(User, user.id).locale == "en-US"
      assert Repo.get!(User, other.id).locale == "pt-BR"
    end

    test "an unsupported or non-string language returns :invalid and does not write" do
      user = user_fixture()

      for bad <- ["xx-YY", "", nil, 1, "EN-us"] do
        assert {:error, :invalid} = Accounts.update_locale(scope_for(user), bad)
      end

      assert Repo.get!(User, user.id).locale == "pt-BR"
    end

    test "an injected :locale_save fault returns :db_error once and writes nothing" do
      user = user_fixture()
      FaultInjection.fail_next!(:locale_save, user.id)

      assert {:error, :db_error} = Accounts.update_locale(scope_for(user), "en-US")
      assert Repo.get!(User, user.id).locale == "pt-BR"
      assert {:ok, %User{locale: "en-US"}} = Accounts.update_locale(scope_for(user), "en-US")
    end
  end

  describe "sign_in_with_identity/1" do
    test "first sign-in creates one account with only the identity fields" do
      identity = valid_identity(name: "  Ana Souza  ")

      assert {:ok, %User{} = user} = Accounts.sign_in_with_identity(identity, "pt-BR")

      assert user.provider == :google
      assert method_of(user, :google).identifier == identity.sub
      assert method_of(user, :google).email == identity.email
      assert user.name == "Ana Souza"
      assert user.email == identity.email
      assert user.photo_url == identity.picture
      assert user.locale == "pt-BR"
      assert user.last_access_at
      assert Repo.aggregate(User, :count) == 1
    end

    test "signing in again matches by provider and uid and refreshes values" do
      identity = valid_identity()
      {:ok, first} = Accounts.sign_in_with_identity(identity)

      changed = %{identity | name: "New Name", picture: "https://example.com/new.jpg"}
      assert {:ok, second} = Accounts.sign_in_with_identity(changed)

      assert second.id == first.id
      assert second.name == "New Name"
      assert second.photo_url == "https://example.com/new.jpg"
      assert Repo.aggregate(User, :count) == 1
      assert Repo.get!(User, first.id).inserted_at == first.inserted_at
    end

    test "a changed email does not create a second account" do
      identity = valid_identity()
      {:ok, first} = Accounts.sign_in_with_identity(identity)

      assert {:ok, second} =
               Accounts.sign_in_with_identity(%{identity | email: "other@example.com"})

      assert second.id == first.id
      assert second.email == "other@example.com"
      assert Repo.aggregate(User, :count) == 1
    end

    test "two identities sharing an email are two accounts" do
      a = valid_identity(email: "same@example.com")
      b = valid_identity(email: "same@example.com")

      {:ok, user_a} = Accounts.sign_in_with_identity(a)
      {:ok, user_b} = Accounts.sign_in_with_identity(b)

      refute user_a.id == user_b.id
    end

    test "20 parallel first sign-ins converge on one row" do
      identity = valid_identity()
      parent = self()

      results =
        1..20
        |> Task.async_stream(
          fn _ ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
            Accounts.sign_in_with_identity(identity)
          end,
          max_concurrency: 20,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.all?(results, &match?({:ok, %User{}}, &1))
      assert results |> Enum.map(fn {:ok, u} -> u.id end) |> Enum.uniq() |> length() == 1
      assert Repo.aggregate(User, :count) == 1
    end

    test "photo that is http, malformed or missing is stored as nil" do
      for picture <- ["http://example.com/p.jpg", "not a url", "javascript:x", "", nil] do
        {:ok, user} = Accounts.sign_in_with_identity(valid_identity(picture: picture))
        assert user.photo_url == nil
      end
    end

    test "photo longer than 2048 bytes is dropped" do
      long = "https://example.com/" <> String.duplicate("a", 2048)
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity(picture: long))
      assert user.photo_url == nil
    end

    test "missing or blank name is stored as nil and the default name is shown" do
      for name <- [nil, "", "   "] do
        {:ok, user} = Accounts.sign_in_with_identity(valid_identity(name: name))
        assert user.name == nil
        assert Accounts.display_name(user) == "Pessoa"
        refute Accounts.display_name(user) == user.email
      end
    end

    test "a long name is truncated to 200 characters" do
      {:ok, user} =
        Accounts.sign_in_with_identity(valid_identity(name: String.duplicate("a", 300)))

      assert String.length(user.name) == 200
    end

    test "missing email or sub is an account error and writes nothing" do
      for attrs <- [%{email: nil}, %{email: "  "}, %{sub: nil}, %{sub: ""}] do
        assert {:error, :account_error} =
                 attrs |> valid_identity() |> Accounts.sign_in_with_identity()
      end

      assert {:error, :account_error} =
               valid_identity(email: String.duplicate("a", 320) <> "@example.com")
               |> Accounts.sign_in_with_identity()

      assert Repo.aggregate(User, :count) == 0
    end
  end

  describe "display_name/1" do
    test "returns the provider name when present" do
      assert Accounts.display_name(%User{name: "Ana", email: "ana@example.com"}) == "Ana"
    end
  end

  describe "first-sign-in welcome and session-end preference (026)" do
    test "a new account has not been welcomed and animates the session end" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())

      assert user.welcomed_at == nil
      assert user.animate_session_end == true
    end

    test "mark_welcomed/1 records the first time only" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())
      scope = %Fretmonk.Accounts.Scope{user: user}

      assert :ok = Accounts.mark_welcomed(scope)
      first = Repo.reload!(user).welcomed_at
      assert first

      Repo.update_all(User, set: [welcomed_at: ~U[2026-01-01 00:00:00Z]])
      assert :ok = Accounts.mark_welcomed(scope)
      assert Repo.reload!(user).welcomed_at == ~U[2026-01-01 00:00:00Z]
    end

    test "signing in again keeps welcomed_at" do
      identity = valid_identity()
      {:ok, user} = Accounts.sign_in_with_identity(identity)
      :ok = Accounts.mark_welcomed(%Fretmonk.Accounts.Scope{user: user})

      {:ok, again} = Accounts.sign_in_with_identity(identity)
      assert again.welcomed_at
    end

    test "update_session_end_animation/2 stores booleans and refuses anything else" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())
      scope = %Fretmonk.Accounts.Scope{user: user}

      assert {:ok, %User{animate_session_end: false}} =
               Accounts.update_session_end_animation(scope, false)

      assert {:error, :invalid} = Accounts.update_session_end_animation(scope, "true")
      assert Repo.reload!(user).animate_session_end == false
    end
  end

  describe "Google sign-in through the methods table (067)" do
    defp google_identity(user, attrs \\ %{}) do
      method = method_of(user, :google)

      Enum.into(attrs, %{
        sub: method.identifier,
        email: method.email,
        name: "Name From Google",
        picture: "https://example.com/new.jpg"
      })
    end

    test "an email-created account keeps its name and its own address on Google sign-in" do
      user = user_with_methods(:both, created_with: :email, name: "Ana")
      own = method_of(user, :email).email

      assert {:ok, signed_in} =
               Accounts.sign_in_with_identity(
                 google_identity(user, %{email: "new@gmail.example"})
               )

      assert signed_in.id == user.id
      assert signed_in.name == "Ana"
      assert signed_in.email == own
      assert signed_in.photo_url == "https://example.com/new.jpg"
      assert Repo.get!(User, user.id).name == "Ana"
      assert method_of(user, :google).email == "new@gmail.example"
      assert Repo.aggregate(User, :count) == 1
    end

    test "a Google-created account still has its name refreshed" do
      user = user_with_methods(:both, created_with: :google, name: "Old Name")

      assert {:ok, signed_in} = Accounts.sign_in_with_identity(google_identity(user))
      assert signed_in.id == user.id
      assert signed_in.name == "Name From Google"
    end

    test "a Google-created account's own address follows the Google email" do
      user = user_with_methods(:both, created_with: :google)

      assert {:ok, signed_in} =
               Accounts.sign_in_with_identity(
                 google_identity(user, %{email: "moved@gmail.example"})
               )

      assert signed_in.email == "moved@gmail.example"
      assert Repo.get!(User, user.id).email == "moved@gmail.example"
    end

    test "a sub whose method is gone creates a new account" do
      user = user_with_methods(:both)
      identity = google_identity(user)
      Repo.delete!(method_of(user, :google))

      assert {:ok, again} = Accounts.sign_in_with_identity(identity)
      refute again.id == user.id
      assert again.provider == :google
      assert method_of(again, :google).identifier == identity.sub
      assert method_of(user, :email)
    end

    test "an account created with email keeps its language on Google sign-in" do
      user = user_with_methods(:both, created_with: :email, locale: "pt-BR")

      assert {:ok, signed_in} = Accounts.sign_in_with_identity(google_identity(user), "en-US")
      assert signed_in.locale == "pt-BR"
    end

    test "the two methods of an account are never two accounts" do
      user = user_with_methods(:both)
      assert {:ok, signed_in} = Accounts.sign_in_with_identity(google_identity(user))

      assert signed_in.id == user.id
      assert Repo.aggregate(Fretmonk.Accounts.SignInMethod, :count) == 2
    end

    test "concurrent first sign-ins of one sub give one account and one method" do
      identity = valid_identity()

      results =
        1..6
        |> Task.async_stream(fn _ -> Accounts.sign_in_with_identity(identity) end,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.all?(results, &match?({:ok, %User{}}, &1))
      assert results |> Enum.map(fn {:ok, u} -> u.id end) |> Enum.uniq() |> length() == 1
      assert Repo.aggregate(User, :count) == 1
      assert Repo.aggregate(Fretmonk.Accounts.SignInMethod, :count) == 1
    end

    test "the account is counted once at creation" do
      identity = valid_identity()
      {:ok, user} = Accounts.sign_in_with_identity(identity)
      {:ok, _} = Accounts.sign_in_with_identity(identity)

      assert [job] = all_enqueued(worker: Fretmonk.Metrics.Workers.RecordEvent)
      assert job.args["account_id"] == user.id
      assert job.args["type"] == "account_created"
    end

    test "an invalid identity writes nothing" do
      assert {:error, :account_error} =
               Accounts.sign_in_with_identity(%{sub: "s", email: String.duplicate("a", 330)})

      assert {:error, :account_error} = Accounts.sign_in_with_identity(%{sub: "s", email: " "})
      assert Repo.aggregate(User, :count) == 0
      assert Repo.aggregate(Fretmonk.Accounts.SignInMethod, :count) == 0
    end
  end

  describe "the stored tier (057)" do
    test "a user created at sign-in is Pro" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())
      assert user.tier == :pro
      assert Repo.reload!(user).tier == :pro
    end

    test "a row inserted without the column reads Pro" do
      id = Ecto.UUID.bingenerate()

      Repo.query!(
        "INSERT INTO users (id, provider, email, last_access_at, inserted_at, updated_at) " <>
          "VALUES ($1, 'google', $2, now(), now(), now())",
        [id, "plain#{System.unique_integer([:positive])}@example.com"]
      )

      assert %User{tier: :pro} = Repo.get!(User, Ecto.UUID.cast!(id))
    end

    test "the database refuses an unknown tier and a NULL tier" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())

      assert_raise Postgrex.Error, ~r/users_tier_check/, fn ->
        Repo.query!("UPDATE users SET tier = 'gold' WHERE id = $1", [Ecto.UUID.dump!(user.id)])
      end
    end

    test "the database refuses NULL" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())

      assert_raise Postgrex.Error, ~r/not_null_violation|null value/, fn ->
        Repo.query!("UPDATE users SET tier = NULL WHERE id = $1", [Ecto.UUID.dump!(user.id)])
      end
    end
  end

  describe "the stored tier ignores every request (057, FR-012)" do
    defp set_free!(user) do
      Repo.update_all(from(u in User, where: u.id == ^user.id), set: [tier: :free])
      Repo.reload!(user)
    end

    test "the identity, locale, theme and animation changesets never cast :tier" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())
      user = set_free!(user)

      for attrs <- [%{"tier" => "pro"}, %{tier: :pro}, %{"tier" => "pro", "name" => "Ana"}] do
        for cs <- [
              User.identity_changeset(user, attrs),
              User.locale_changeset(user, attrs),
              User.theme_changeset(user, attrs),
              User.session_end_animation_changeset(user, attrs)
            ] do
          refute Map.has_key?(cs.changes, :tier)
        end
      end
    end

    test "preference updates carrying a tier leave the stored tier unchanged" do
      {:ok, user} = Accounts.sign_in_with_identity(valid_identity())
      user = set_free!(user)
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

      assert {:ok, _} = Accounts.update_theme(scope, :dark)
      assert {:ok, _} = Accounts.update_locale(scope, "pt-BR")
      assert {:ok, _} = Accounts.update_session_end_animation(scope, false)

      # forged fields reach the changesets only as attrs; the stored value must survive them
      for attrs <- [%{"tier" => "pro", "theme" => "light"}, %{tier: :pro, theme: :light}] do
        assert {:ok, _} = user |> User.theme_changeset(attrs) |> Repo.update()
      end

      assert Repo.reload!(user).tier == :free
    end

    test "a returning sign-in keeps the stored tier, a forged tier in the identity is ignored" do
      identity = valid_identity()
      {:ok, user} = Accounts.sign_in_with_identity(identity)
      assert user.tier == :pro
      set_free!(user)

      assert {:ok, again} = Accounts.sign_in_with_identity(identity)
      assert again.id == user.id
      assert again.tier == :free
      assert Repo.reload!(user).tier == :free

      forged = Map.merge(identity, %{"tier" => "pro", tier: :pro, name: "Renamed"})
      assert {:ok, third} = Accounts.sign_in_with_identity(forged)
      assert third.tier == :free
      assert Repo.reload!(user).tier == :free
    end

    test "a new account is Pro even when the identity claims a tier" do
      identity = Map.merge(valid_identity(), %{"tier" => "free", tier: :free})
      assert {:ok, user} = Accounts.sign_in_with_identity(identity)
      assert user.tier == :pro
      assert Repo.reload!(user).tier == :pro
    end
  end
end
