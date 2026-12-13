defmodule Fretmonk.AccountsTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Exercises.FaultInjection

  import Ecto.Query
  import Fretmonk.AccountsFixtures
  import Fretmonk.PlansFixtures, only: []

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
      assert user.provider_uid == identity.sub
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
end
