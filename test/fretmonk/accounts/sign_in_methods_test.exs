defmodule Fretmonk.Accounts.SignInMethodsTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.{
    Scope,
    SignInMethod,
    SignInMethodNotice,
    SignInMethodProof,
    SignInMethods,
    User
  }

  alias Fretmonk.Accounts.Workers.DeliverMethodNotice
  alias Fretmonk.Clock

  defp method(kind, email, inserted_at, id \\ nil) do
    %SignInMethod{
      id: id || Ecto.UUID.generate(),
      kind: kind,
      identifier: email,
      email: email,
      inserted_at: inserted_at
    }
  end

  defp scope(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  describe "own_address/1" do
    test "is the email of the oldest method" do
      old = method(:google, "old@example.com", ~U[2026-01-01 00:00:00Z])
      new = method(:email, "new@example.com", ~U[2026-02-01 00:00:00Z])

      assert SignInMethods.own_address([new, old]) == "old@example.com"
      assert SignInMethods.own_address([old, new]) == "old@example.com"
    end

    test "breaks a tie on the date by the id" do
      at = ~U[2026-01-01 00:00:00Z]
      a = method(:google, "a@example.com", at, "00000000-0000-0000-0000-000000000001")
      b = method(:email, "b@example.com", at, "00000000-0000-0000-0000-000000000002")

      assert SignInMethods.own_address([b, a]) == "a@example.com"
    end

    test "a single method gives its email" do
      assert SignInMethods.own_address([method(:email, "x@example.com", Clock.utc_now())]) ==
               "x@example.com"
    end
  end

  describe "notice_recipients/2 (contracts/email.md § 4)" do
    @t1 ~U[2026-01-01 00:00:00Z]
    @t2 ~U[2026-02-01 00:00:00Z]

    test "Google g adds email e: g is told" do
      assert SignInMethods.notice_recipients(
               [method(:google, "g@example.com", @t1)],
               "e@example.com"
             ) ==
               ["g@example.com"]
    end

    test "Google g adds email g, its own Google address: nobody is told" do
      assert SignInMethods.notice_recipients(
               [method(:google, "g@example.com", @t1)],
               "g@example.com"
             ) ==
               []
    end

    test "the added address is compared without case or surrounding spaces" do
      assert SignInMethods.notice_recipients(
               [method(:google, "G@Example.com", @t1)],
               "  g@example.COM "
             ) == []
    end

    test "email e adds Google with email g: e is told" do
      assert SignInMethods.notice_recipients(
               [method(:email, "e@example.com", @t1)],
               "g@example.com"
             ) ==
               ["e@example.com"]
    end

    test "removing email e from {g, e}: both are told" do
      before = [method(:google, "g@example.com", @t1), method(:email, "e@example.com", @t2)]
      assert SignInMethods.notice_recipients(before, nil) == ["g@example.com", "e@example.com"]
    end

    test "removing Google from {g, g'} where the two differ only in case: told once" do
      before = [method(:google, "Ana@Example.com", @t1), method(:email, " ana@example.com", @t2)]
      assert SignInMethods.notice_recipients(before, nil) == ["ana@example.com"]
    end

    test "connect at sign-in: a Google account with email a connects a, nobody is told" do
      assert SignInMethods.notice_recipients(
               [method(:google, "a@example.com", @t1)],
               "a@example.com"
             ) ==
               []
    end

    test "no methods before gives no recipients" do
      assert SignInMethods.notice_recipients([], nil) == []
    end
  end

  describe "list/1" do
    test "puts Google first, then Email, with the date added" do
      user = user_with_methods(:both, created_with: :email)

      assert [
               %{kind: :google, email: g, added_at: google_at},
               %{kind: :email, email: e, added_at: email_at}
             ] = SignInMethods.list(scope(user))

      assert g == method_of(user, :google).email
      assert e == method_of(user, :email).email
      assert DateTime.compare(email_at, google_at) == :lt
    end

    test "lists only the connected methods" do
      google_only = user_with_methods(:google)
      email_only = user_with_methods(:email)

      assert [%{kind: :google}] = SignInMethods.list(scope(google_only))
      assert [%{kind: :email}] = SignInMethods.list(scope(email_only))
    end

    test "never lists another account's methods" do
      user = user_with_methods(:google)
      _other = user_with_methods(:both)

      assert [%{kind: :google}] = SignInMethods.list(scope(user))
    end
  end

  describe "refresh_own_address!/1" do
    test "rewrites users.email from the oldest method" do
      user = user_with_methods(:both, created_with: :email)
      Repo.update_all(from(u in User, where: u.id == ^user.id), set: [email: "stale@example.com"])

      assert SignInMethods.refresh_own_address!(user.id) == method_of(user, :email).email
      assert Repo.get!(User, user.id).email == method_of(user, :email).email
    end

    test "follows the oldest method when it changes" do
      user = user_with_methods(:both, created_with: :email)
      email_method = method_of(user, :email)
      Repo.delete!(email_method)

      assert SignInMethods.refresh_own_address!(user.id) == method_of(user, :google).email
      assert Repo.get!(User, user.id).email == method_of(user, :google).email
    end
  end

  describe "record_notices/5" do
    test "inserts one notice and one job per recipient, in the account's language" do
      user = user_with_methods(:google, locale: "pt-BR")
      now = Clock.utc_now()

      notices =
        SignInMethods.record_notices(
          user,
          :added,
          %{kind: :email, email: "new@example.com"},
          ["a@example.com", "b@example.com"],
          now
        )

      assert Enum.map(notices, & &1.recipient) == ["a@example.com", "b@example.com"]

      for notice <- notices do
        assert %SignInMethodNotice{
                 user_id: user_id,
                 event: :added,
                 method_kind: :email,
                 method_email: "new@example.com",
                 locale: "pt-BR",
                 occurred_at: ^now
               } = Repo.get!(SignInMethodNotice, notice.id)

        assert user_id == user.id
        assert_enqueued(worker: DeliverMethodNotice, args: %{"notice_id" => notice.id})
      end
    end

    test "writes nothing for an empty set" do
      user = user_with_methods(:google)

      assert [] =
               SignInMethods.record_notices(
                 user,
                 :added,
                 %{kind: :email, email: "x@example.com"},
                 [],
                 Clock.utc_now()
               )

      assert Repo.aggregate(SignInMethodNotice, :count) == 0
      refute_enqueued(worker: DeliverMethodNotice)
    end

    test "job args hold only the notice id" do
      user = user_with_methods(:google)

      [notice] =
        SignInMethods.record_notices(
          user,
          :removed,
          %{kind: :google, email: "g@example.com"},
          ["g@example.com"],
          Clock.utc_now()
        )

      assert [%{args: args}] = all_enqueued(worker: DeliverMethodNotice)
      assert args == %{"notice_id" => notice.id}
    end

    test "a rolled-back change leaves no notice and no job" do
      user = user_with_methods(:google)

      Repo.transaction(fn ->
        SignInMethods.record_notices(
          user,
          :added,
          %{kind: :email, email: "x@example.com"},
          ["g@example.com"],
          Clock.utc_now()
        )

        Repo.rollback(:undone)
      end)

      assert Repo.aggregate(SignInMethodNotice, :count) == 0
      refute_enqueued(worker: DeliverMethodNotice)
    end
  end

  describe "add_email/2" do
    test "adds the method, keeps the own address of the oldest and queues one notice" do
      user = user_with_methods(:google, google_email: "g@example.com")

      assert {:ok,
              %SignInMethod{kind: :email, identifier: "new@example.com", email: "new@example.com"}} =
               SignInMethods.add_email(scope(user), "new@example.com")

      assert [%{kind: :google}, %{kind: :email, email: "new@example.com"}] =
               SignInMethods.list(scope(user))

      assert Repo.reload!(user).email == "g@example.com"

      assert [%SignInMethodNotice{recipient: "g@example.com", event: :added, method_kind: :email}] =
               Repo.all(SignInMethodNotice)

      assert [_job] = all_enqueued(worker: DeliverMethodNotice)
    end

    test "touches nothing else of the account (FR-018)" do
      user = user_with_methods(:google, name: "Keep Me", locale: "pt-BR")
      {_token, other_session} = second_session_fixture(user)
      before = Repo.reload!(user)

      assert {:ok, _method} = SignInMethods.add_email(user.id, "new@example.com")

      after_add = Repo.reload!(user)

      assert {after_add.name, after_add.locale, after_add.tier, after_add.provider} ==
               {before.name, before.locale, before.tier, before.provider}

      assert Repo.get(Fretmonk.Accounts.UserSession, other_session.id)
    end

    test "refuses when the account already has an email method" do
      user = user_with_methods(:both)

      assert {:error, :already_connected} = SignInMethods.add_email(user.id, "new@example.com")
      assert length(SignInMethods.list(scope(user))) == 2
      assert Repo.all(SignInMethodNotice) == []
    end

    test "accepts the account's own Google email, with no notice (FR-017)" do
      user = user_with_methods(:google, google_email: "me@example.com")

      assert {:ok, %SignInMethod{identifier: "me@example.com"}} =
               SignInMethods.add_email(user.id, "me@example.com")

      assert Repo.all(SignInMethodNotice) == []
      assert all_enqueued(worker: DeliverMethodNotice) == []
    end

    test "an address already an email method of another account is :taken" do
      _holder = email_user_fixture("held@example.com")
      user = user_with_methods(:google)

      assert {:error, :taken} = SignInMethods.add_email(user.id, "held@example.com")
      assert is_nil(method_of(user, :email))
      assert Repo.all(SignInMethodNotice) == []
    end

    test "the Google email of another account is :taken_google" do
      _holder = user_with_methods(:google, google_email: "Other@Example.com ")
      user = user_with_methods(:google)

      assert {:error, :taken_google} = SignInMethods.add_email(user.id, "other@example.com")
      assert is_nil(method_of(user, :email))
    end

    test "the new method is the newest, so users.email stays the oldest address" do
      user = user_with_methods(:google, google_email: "g@example.com")
      {:ok, method} = SignInMethods.add_email(user.id, "new@example.com")

      assert DateTime.compare(method.inserted_at, method_of(user, :google).inserted_at) == :gt
      assert Repo.reload!(user).email == "g@example.com"
    end
  end

  describe "create_proof(:add_google, scope)" do
    defp session_scope(user) do
      {:ok, token, session} = Fretmonk.Accounts.create_session(user)
      {token, %Scope{user: user, session_id: session.id}}
    end

    test "stores only the hash, bound to the session, for 15 minutes" do
      user = user_with_methods(:email)
      {_cookie, scope} = session_scope(user)

      assert {:ok, token} = SignInMethods.create_proof(:add_google, scope)
      assert byte_size(token) == 43

      assert [proof] = Repo.all(SignInMethodProof)
      assert proof.kind == :add_google
      assert proof.user_id == user.id
      assert proof.session_id == scope.session_id
      assert proof.token_hash == :crypto.hash(:sha256, token)
      assert proof.email == nil

      ttl = DateTime.diff(proof.expires_at, Clock.utc_now())
      assert ttl in 895..900
    end

    test "deleting the session or the user cascades the proof" do
      user = user_with_methods(:email)
      {cookie, scope} = session_scope(user)
      {:ok, _} = SignInMethods.create_proof(:add_google, scope)

      Fretmonk.Accounts.delete_session(cookie)
      assert Repo.all(SignInMethodProof) == []

      {_cookie, scope} = session_scope(user)
      {:ok, _} = SignInMethods.create_proof(:add_google, scope)
      Repo.delete!(user)
      assert Repo.all(SignInMethodProof) == []
    end

    test "discard_proof/1 removes it and accepts nil" do
      user = user_with_methods(:email)
      {_cookie, scope} = session_scope(user)
      {:ok, token} = SignInMethods.create_proof(:add_google, scope)

      assert :ok = SignInMethods.discard_proof(token)
      assert Repo.all(SignInMethodProof) == []
      assert :ok = SignInMethods.discard_proof(nil)
      assert :ok = SignInMethods.discard_proof("unknown")
    end
  end

  describe "add_google/3" do
    defp google_identity(attrs \\ %{}) do
      Enum.into(attrs, %{
        sub: "g-#{System.unique_integer([:positive])}",
        email: "G.Person@Example.com",
        name: "Google Name",
        picture: "https://example.com/g.png"
      })
    end

    defp proof_for(user) do
      {_cookie, scope} = session_scope(user)
      {:ok, token} = SignInMethods.create_proof(:add_google, scope)
      {token, scope}
    end

    test "adds the method with the Google email, stores the photo, keeps the chosen name" do
      user = user_with_methods(:email, email: "e@example.com", name: "Chosen", locale: "pt-BR")
      {token, scope} = proof_for(user)
      identity = google_identity()

      assert {:ok, %SignInMethod{kind: :google, identifier: sub, email: "G.Person@Example.com"}} =
               SignInMethods.add_google(token, identity, session_id: scope.session_id)

      assert sub == identity.sub

      reloaded = Repo.reload!(user)
      assert reloaded.name == "Chosen"
      assert reloaded.locale == "pt-BR"
      assert reloaded.tier == user.tier
      assert reloaded.photo_url == "https://example.com/g.png"
      assert reloaded.email == "e@example.com"

      assert [%{kind: :google}, %{kind: :email}] = SignInMethods.list(scope)
      assert Repo.all(SignInMethodProof) == []
    end

    test "leaves other sessions alone (FR-010)" do
      user = user_with_methods(:email)
      {_cookie, _other} = session_scope(user)
      {token, scope} = proof_for(user)

      assert {:ok, _} =
               SignInMethods.add_google(token, google_identity(), session_id: scope.session_id)

      assert Repo.aggregate(Fretmonk.Accounts.UserSession, :count) == 2
    end

    test "tells the address of the account, once, when the Google email differs (FR-029)" do
      user = user_with_methods(:email, email: "e@example.com")
      {token, scope} = proof_for(user)

      {:ok, _} =
        SignInMethods.add_google(token, google_identity(%{email: "g@example.com"}),
          session_id: scope.session_id
        )

      assert [
               %SignInMethodNotice{
                 recipient: "e@example.com",
                 event: :added,
                 method_kind: :google
               }
             ] =
               Repo.all(SignInMethodNotice)
    end

    test "no notice when the Google email is the account's only known address" do
      user = user_with_methods(:email, email: "e@example.com")
      {token, scope} = proof_for(user)

      {:ok, _} =
        SignInMethods.add_google(token, google_identity(%{email: "E@Example.com"}),
          session_id: scope.session_id
        )

      assert Repo.all(SignInMethodNotice) == []
    end

    test "a proof is single use" do
      user = user_with_methods(:email)
      {token, scope} = proof_for(user)
      identity = google_identity()

      assert {:ok, _} = SignInMethods.add_google(token, identity, session_id: scope.session_id)

      assert {:error, :invalid_proof} =
               SignInMethods.add_google(token, google_identity(), session_id: scope.session_id)
    end

    test "an expired proof is invalid and adds nothing" do
      user = user_with_methods(:email)
      {token, scope} = proof_for(user)
      Repo.update_all(SignInMethodProof, set: [expires_at: DateTime.add(Clock.utc_now(), -1)])

      assert {:error, :invalid_proof} =
               SignInMethods.add_google(token, google_identity(), session_id: scope.session_id)

      assert [%{kind: :email}] = SignInMethods.list(scope)
    end

    test "a proof of another session is invalid and stays usable by its own" do
      user = user_with_methods(:email)
      {token, scope} = proof_for(user)
      {_cookie, foreign} = session_scope(user)

      assert {:error, :invalid_proof} =
               SignInMethods.add_google(token, google_identity(), session_id: foreign.session_id)

      assert {:ok, _} =
               SignInMethods.add_google(token, google_identity(), session_id: scope.session_id)
    end

    test "an unknown token and a nil token are invalid" do
      assert {:error, :invalid_proof} = SignInMethods.add_google("nope", google_identity())
      assert {:error, :invalid_proof} = SignInMethods.add_google(nil, google_identity())
    end

    test ":already_connected when the account has Google" do
      user = user_with_methods(:both)
      {token, scope} = proof_for(user)

      assert {:error, :already_connected} =
               SignInMethods.add_google(token, google_identity(), session_id: scope.session_id)

      assert length(SignInMethods.list(scope)) == 2
    end

    test ":taken when any account has that Google identity, changing nothing (FR-008)" do
      holder = user_with_methods(:google, sub: "held-sub", google_email: "h@example.com")
      user = user_with_methods(:email, name: "Mine")
      before = Repo.reload!(user)
      {token, scope} = proof_for(user)

      assert {:error, :taken} =
               SignInMethods.add_google(token, google_identity(%{sub: "held-sub"}),
                 session_id: scope.session_id
               )

      assert [%{kind: :email}] = SignInMethods.list(scope)
      assert Repo.reload!(user) == before
      assert [%{kind: :google, email: "h@example.com"}] = SignInMethods.list(scope(holder))
      assert Repo.all(SignInMethodNotice) == []
    end

    test "an identity without a sub or an email is refused and adds nothing" do
      user = user_with_methods(:email)
      {token, scope} = proof_for(user)

      assert {:error, :failed} =
               SignInMethods.add_google(token, google_identity(%{email: " "}),
                 session_id: scope.session_id
               )

      assert [%{kind: :email}] = SignInMethods.list(scope)
    end

    test "never writes users.name, even when the account has none" do
      user = user_with_methods(:email, name: "Chosen")
      {token, scope} = proof_for(user)

      {:ok, _} =
        SignInMethods.add_google(token, google_identity(%{name: "Other"}),
          session_id: scope.session_id
        )

      assert Repo.reload!(user).name == "Chosen"
    end
  end

  describe "remove/2" do
    defp both_user(opts \\ []) do
      user = user_with_methods(:both, opts)
      {cookie, scope} = session_scope(user)
      {user, cookie, scope}
    end

    defp insert_link(address, user_id) do
      Repo.insert!(%Fretmonk.Accounts.EmailSignInLink{
        email: address,
        token_hash: :crypto.strong_rand_bytes(32),
        purpose: :add_method,
        user_id: user_id,
        locale: "en-US",
        inserted_at: Clock.utc_now(),
        expires_at: DateTime.add(Clock.utc_now(), 900, :second)
      })
    end

    test "refuses to remove the only method" do
      user = user_with_methods(:google)
      {_cookie, scope} = session_scope(user)

      assert {:error, :last_method} = SignInMethods.remove(scope, :google)
      assert [%{kind: :google}] = SignInMethods.list(scope)
      assert Repo.all(SignInMethodNotice) == []
    end

    test "a method the account does not have is :not_connected" do
      user = user_with_methods(:google)
      {_cookie, scope} = session_scope(user)
      _other = second_session_fixture(user)

      assert {:error, :not_connected} = SignInMethods.remove(scope, :email)

      assert [_, _] =
               Repo.all(from(s in Fretmonk.Accounts.UserSession, where: s.user_id == ^user.id))
    end

    test "a stale request after the method went is :not_connected" do
      {_user, _cookie, scope} = both_user()

      assert {:ok, _} = SignInMethods.remove(scope, :email)
      assert {:error, :not_connected} = SignInMethods.remove(scope, :email)
    end

    test "deletes the method and every session but the current one, and returns their sockets" do
      {user, cookie, scope} = both_user()
      {other_cookie, other} = second_session_fixture(user)

      assert {:ok, %{socket_ids: ids}} = SignInMethods.remove(scope, :email)

      assert ids == [Fretmonk.Accounts.live_socket_id(other_cookie)]
      assert is_nil(method_of(user, :email))
      assert method_of(user, :google)
      assert is_nil(Repo.get(Fretmonk.Accounts.UserSession, other.id))
      assert Repo.get(Fretmonk.Accounts.UserSession, scope.session_id)
      assert Fretmonk.Accounts.fetch_scope_by_token(cookie)
    end

    test "deletes the links of the removed address and the account's proofs" do
      {user, _cookie, scope} = both_user(email: "mine@example.com")
      {:ok, _} = SignInMethods.create_proof(:add_google, scope)
      insert_link("mine@example.com", user.id)
      insert_link("other@example.com", user.id)

      assert {:ok, _} = SignInMethods.remove(scope, :email)

      assert Repo.all(SignInMethodProof) == []

      assert ["other@example.com"] ==
               Repo.all(from(l in Fretmonk.Accounts.EmailSignInLink, select: l.email))
    end

    test "removing Google erases the photo and users.email becomes the remaining address" do
      {user, _cookie, scope} =
        both_user(created_with: :google, email: "mine@example.com", google_email: "g@example.com")

      user |> Ecto.Changeset.change(photo_url: "https://example.com/p.png") |> Repo.update!()

      assert {:ok, _} = SignInMethods.remove(scope, :google)

      reloaded = Repo.reload!(user)
      assert reloaded.photo_url == nil
      assert reloaded.email == "mine@example.com"
    end

    test "removing email keeps the photo" do
      {user, _cookie, scope} = both_user()
      user |> Ecto.Changeset.change(photo_url: "https://example.com/p.png") |> Repo.update!()

      assert {:ok, _} = SignInMethods.remove(scope, :email)
      assert Repo.reload!(user).photo_url == "https://example.com/p.png"
    end

    test "keeps name, language and tier, and tells every address held before" do
      {user, _cookie, scope} =
        both_user(
          name: "Keep Me",
          locale: "pt-BR",
          email: "e@example.com",
          google_email: "g@example.com"
        )

      before = Repo.reload!(user)

      assert {:ok, _} = SignInMethods.remove(scope, :email)

      after_remove = Repo.reload!(user)

      assert {after_remove.name, after_remove.locale, after_remove.tier} ==
               {before.name, before.locale, before.tier}

      assert ["e@example.com", "g@example.com"] ==
               SignInMethodNotice |> Repo.all() |> Enum.map(& &1.recipient) |> Enum.sort()

      assert Enum.all?(
               Repo.all(SignInMethodNotice),
               &(&1.event == :removed and &1.method_kind == :email)
             )

      assert length(all_enqueued(worker: DeliverMethodNotice)) == 2
    end

    test "two removals at once leave one method and refuse one (SC-003)" do
      {user, _cookie, scope} = both_user()
      {_token, other} = second_session_fixture(user)
      other_scope = %Scope{user: user, session_id: other.id}

      results =
        [{scope, :google}, {other_scope, :email}]
        |> Enum.map(fn {s, kind} -> Task.async(fn -> SignInMethods.remove(s, kind) end) end)
        |> Enum.map(&Task.await/1)

      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &(&1 == {:error, :last_method})) == 1
      assert [_] = SignInMethods.list(scope)
    end

    test "a link asked for the removed address is deleted, so it answers expired" do
      {user, _cookie, scope} = both_user(email: "gone@example.com")

      {:ok, :queued} =
        Fretmonk.Accounts.EmailSignIn.request_link("gone@example.com",
          purpose: :add_method,
          user_id: user.id,
          locale: "en-US",
          place: "127.0.0.1"
        )

      assert {:ok, _} = SignInMethods.remove(scope, :email)
      assert Repo.all(Fretmonk.Accounts.EmailSignInLink) == []
    end

    test "the removed Google identity or address opens a new account on use" do
      {user, _cookie, scope} = both_user(email: "gone@example.com")
      sub = method_of(user, :google).identifier

      assert {:ok, _} = SignInMethods.remove(scope, :google)

      assert {:ok, other} =
               Fretmonk.Accounts.sign_in_with_identity(%{
                 sub: sub,
                 email: "new@example.com",
                 name: "New Person"
               })

      refute other.id == user.id
      assert Repo.get_by(SignInMethod, kind: :google, identifier: sub).user_id == other.id
    end
  end

  describe "a method of another account (Story 4, FR-008, FR-016, FR-034)" do
    # Everything an addition must leave alone in an account: the row, the methods, the sessions.
    defp account_state(user) do
      methods =
        from(m in SignInMethod, where: m.user_id == ^user.id, order_by: m.kind)
        |> Repo.all()
        |> Enum.map(&{&1.kind, &1.identifier, &1.email})

      sessions =
        Repo.aggregate(
          from(s in Fretmonk.Accounts.UserSession, where: s.user_id == ^user.id),
          :count
        )

      {Repo.reload!(user), methods, sessions}
    end

    defp two_accounts(kind_of_a) do
      a = user_with_methods(kind_of_a, email: "a@example.com", name: "Account A")

      b =
        user_with_methods(:both,
          sub: "b-sub",
          google_email: "b.google@example.com",
          email: "b@example.com",
          name: "Account B"
        )

      {:ok, _, _} = Fretmonk.Accounts.create_session(a)
      {:ok, _, _} = Fretmonk.Accounts.create_session(b)
      {a, b}
    end

    test "A adds B's Google identity: :taken, and A and B are exactly as before" do
      {a, b} = two_accounts(:email)
      {token, scope} = proof_for(a)
      before = {account_state(a), account_state(b)}

      assert {:error, :taken} =
               SignInMethods.add_google(token, google_identity(%{sub: "b-sub"}),
                 session_id: scope.session_id
               )

      assert {account_state(a), account_state(b)} == before
      assert Repo.all(SignInMethodNotice) == []
      assert Repo.all(SignInMethodProof) == []
    end

    test "A adds the address of B's email method: :taken, nothing changes" do
      {a, b} = two_accounts(:google)
      before = {account_state(a), account_state(b)}

      assert {:error, :taken} = SignInMethods.add_email(a.id, "b@example.com")
      assert {account_state(a), account_state(b)} == before
      assert Repo.all(SignInMethodNotice) == []
    end

    test "A adds B's Google address: :taken_google, nothing changes" do
      {a, b} = two_accounts(:google)
      before = {account_state(a), account_state(b)}

      assert {:error, :taken_google} = SignInMethods.add_email(a.id, "b.google@example.com")
      assert {account_state(a), account_state(b)} == before
    end

    test "B's removed Google no longer holds its old address" do
      {a, b} = two_accounts(:google)
      {_token, b_session} = second_session_fixture(b)
      b_scope = %Scope{user: b, session_id: b_session.id}
      {:ok, _} = SignInMethods.remove(b_scope, :google)

      assert {:ok, %SignInMethod{identifier: "b.google@example.com"}} =
               SignInMethods.add_email(a.id, "b.google@example.com")
    end

    test "a refused address leaves the account usable in the same transaction" do
      {a, _b} = two_accounts(:google)

      assert {:ok, :refused} =
               Repo.transaction(fn ->
                 {:error, :taken} = SignInMethods.add_email(a.id, "b@example.com")
                 # A failed statement without a savepoint would abort this transaction.
                 assert Repo.aggregate(User, :count) >= 2
                 :refused
               end)
    end

    test "two accounts adding one address at once: exactly one holder (FR-034)" do
      a = user_with_methods(:google)
      b = user_with_methods(:google)

      results =
        [a, b]
        |> Enum.map(fn user ->
          Task.async(fn -> SignInMethods.add_email(user.id, "race@example.com") end)
        end)
        |> Enum.map(&Task.await/1)

      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &(&1 == {:error, :taken})) == 1

      assert Repo.aggregate(
               from(m in SignInMethod,
                 where: m.kind == :email and m.identifier == "race@example.com"
               ),
               :count
             ) == 1
    end

    test "two accounts adding one Google identity at once: exactly one holder (FR-034)" do
      a = user_with_methods(:email)
      b = user_with_methods(:email)

      results =
        [a, b]
        |> Enum.map(fn user ->
          {token, scope} = proof_for(user)

          Task.async(fn ->
            SignInMethods.add_google(token, google_identity(%{sub: "race-sub"}),
              session_id: scope.session_id
            )
          end)
        end)
        |> Enum.map(&Task.await/1)

      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &(&1 == {:error, :taken})) == 1

      assert Repo.aggregate(
               from(m in SignInMethod, where: m.kind == :google and m.identifier == "race-sub"),
               :count
             ) == 1

      assert Repo.all(SignInMethodProof) == []
    end

    test "an email addition and an email account created for the address at once: one holder" do
      user = user_with_methods(:google)
      token = Fretmonk.Accounts.EmailSignIn.new_token()

      Repo.insert!(%Fretmonk.Accounts.EmailSignInLink{
        email: "created@example.com",
        token_hash: Fretmonk.Accounts.EmailSignIn.hash_token(token),
        purpose: :sign_in,
        device_hash: :crypto.hash(:sha256, "device"),
        locale: "en-US",
        inserted_at: Clock.utc_now(),
        expires_at: DateTime.add(Clock.utc_now(), 900, :second)
      })

      results =
        [
          Task.async(fn -> SignInMethods.add_email(user.id, "created@example.com") end),
          Task.async(fn ->
            Fretmonk.Accounts.EmailSignIn.consume(token, "en-US")
          end)
        ]
        |> Enum.map(&Task.await/1)

      assert length(results) == 2

      assert Repo.aggregate(
               from(m in SignInMethod,
                 where: m.kind == :email and m.identifier == "created@example.com"
               ),
               :count
             ) == 1
    end
  end

  describe "connect_email/2 (Story 5, FR-025 to FR-029)" do
    defp holder(opts \\ []) do
      user_with_methods(:google, [google_email: "Ana@Example.com", name: "Holder"] ++ opts)
    end

    defp connect_proof(user, address \\ "ana@example.com") do
      assert {:ok, token} = SignInMethods.create_proof(:connect_email, user.id, address)
      token
    end

    test "create_proof stores only the hash, the address and the holder, with no session" do
      user = holder()
      token = connect_proof(user)

      assert [proof] = Repo.all(SignInMethodProof)
      assert proof.kind == :connect_email
      assert proof.user_id == user.id
      assert proof.email == "ana@example.com"
      assert is_nil(proof.session_id)
      assert proof.token_hash == :crypto.hash(:sha256, token)
      assert DateTime.diff(proof.expires_at, Clock.utc_now()) in 880..900
    end

    test "a new proof replaces the older connect proof of the account" do
      user = holder()
      _old = connect_proof(user)
      token = connect_proof(user)

      assert [proof] = Repo.all(SignInMethodProof)
      assert proof.token_hash == :crypto.hash(:sha256, token)
    end

    test "connects the address to the holder, rewrites nothing else and tells nobody" do
      user = holder()
      before = Repo.reload!(user)
      token = connect_proof(user)

      assert {:ok, %SignInMethod{kind: :email, identifier: "ana@example.com"}} =
               SignInMethods.connect_email(token, user)

      assert Repo.get_by!(SignInMethod, user_id: user.id, kind: :email).email == "ana@example.com"
      assert Repo.aggregate(from(m in SignInMethod, where: m.user_id == ^user.id), :count) == 2

      reloaded = Repo.reload!(user)
      assert reloaded.name == before.name
      assert reloaded.email == before.email
      assert Repo.all(SignInMethodNotice) == []
      assert Repo.all(SignInMethodProof) == []
    end

    test "is single use" do
      user = holder()
      token = connect_proof(user)

      assert {:ok, _} = SignInMethods.connect_email(token, user)
      assert {:error, :expired} = SignInMethods.connect_email(token, user)
    end

    test "an unknown or missing token is :expired" do
      user = holder()
      assert {:error, :expired} = SignInMethods.connect_email("nope", user)
      assert {:error, :expired} = SignInMethods.connect_email(nil, user)
    end

    test "an aged proof is :expired and nothing is added" do
      user = holder()
      token = connect_proof(user)
      Repo.update_all(SignInMethodProof, set: [expires_at: DateTime.add(Clock.utc_now(), -1)])

      assert {:error, :expired} = SignInMethods.connect_email(token, user)
      refute Repo.get_by(SignInMethod, user_id: user.id, kind: :email)
    end

    test "another account signed in is :other_account and the proof is used up" do
      user = holder()
      other = user_with_methods(:google, google_email: "other@example.com")
      token = connect_proof(user)

      assert {:error, :other_account} = SignInMethods.connect_email(token, other)
      refute Repo.get_by(SignInMethod, kind: :email, identifier: "ana@example.com")
      assert Repo.all(SignInMethodProof) == []
    end

    test "a Google email that is no longer the proof's address is :other_account" do
      user = holder()
      token = connect_proof(user, "ana@example.com")

      Repo.update_all(from(m in SignInMethod, where: m.user_id == ^user.id),
        set: [email: "new@example.com"]
      )

      assert {:error, :other_account} = SignInMethods.connect_email(token, user)
    end

    test "an account that has an email method is :has_email" do
      user = user_with_methods(:both, google_email: "ana@example.com", email: "mine@example.com")
      token = connect_proof(user)

      assert {:error, :has_email} = SignInMethods.connect_email(token, user)
      assert Repo.aggregate(from(m in SignInMethod, where: m.user_id == ^user.id), :count) == 2
    end

    test "an address held by another account's email method is :taken" do
      user = holder()
      other = user_with_methods(:email, email: "ana@example.com")
      token = connect_proof(user)

      assert {:error, :taken} = SignInMethods.connect_email(token, user)

      assert Repo.get_by!(SignInMethod, kind: :email, identifier: "ana@example.com").user_id ==
               other.id
    end

    test "deleting the holder account erases the proof" do
      user = holder()
      _token = connect_proof(user)

      Repo.delete!(user)
      assert Repo.all(SignInMethodProof) == []
    end

    test "two connections of one address at once leave one holder" do
      user = holder()
      token = connect_proof(user)

      results =
        1..2
        |> Task.async_stream(fn _ -> SignInMethods.connect_email(token, user) end,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Repo.aggregate(from(m in SignInMethod, where: m.kind == :email), :count) == 1
    end
  end

  describe "who is told, through each change (Story 6, contracts/email.md § 4)" do
    defp recipients,
      do: SignInMethodNotice |> Repo.all() |> Enum.map(& &1.recipient) |> Enum.sort()

    test "add_email: the Google address is told once and the added address is not" do
      user = user_with_methods(:google, google_email: "g@example.com")

      assert {:ok, _} = SignInMethods.add_email(scope(user), "e@example.com")

      assert recipients() == ["g@example.com"]

      assert [%{event: :added, method_kind: :email, method_email: "e@example.com"}] =
               Repo.all(SignInMethodNotice)

      assert length(all_enqueued(worker: DeliverMethodNotice)) == 1
    end

    test "add_email: the account's own Google address, in another letter case, tells nobody" do
      user = user_with_methods(:google, google_email: "g@example.com")

      assert {:ok, _} = SignInMethods.add_email(scope(user), "G@Example.COM")

      assert recipients() == []
      assert all_enqueued(worker: DeliverMethodNotice) == []
    end

    test "add_google: the email address is told once and the Google address is not" do
      user = user_with_methods(:email, email: "e@example.com")
      {token, scope} = proof_for(user)

      assert {:ok, _} =
               SignInMethods.add_google(token, google_identity(%{email: "g@example.com"}),
                 session_id: scope.session_id
               )

      assert recipients() == ["e@example.com"]

      assert [%{event: :added, method_kind: :google, method_email: "g@example.com"}] =
               Repo.all(SignInMethodNotice)
    end

    test "remove: one notice to each distinct address, each naming the removed method" do
      {_user, _cookie, scope} = both_user(email: "e@example.com", google_email: "g@example.com")

      assert {:ok, _} = SignInMethods.remove(scope, :google)

      assert recipients() == ["e@example.com", "g@example.com"]

      assert Enum.all?(
               Repo.all(SignInMethodNotice),
               &(&1.event == :removed and &1.method_kind == :google and
                   &1.method_email == "g@example.com")
             )
    end

    test "remove: two addresses that differ only in letter case are told once" do
      {_user, _cookie, scope} =
        both_user(email: "ana@example.com", google_email: "Ana@Example.com")

      assert {:ok, _} = SignInMethods.remove(scope, :email)

      assert [_one] = Repo.all(SignInMethodNotice)
      assert length(all_enqueued(worker: DeliverMethodNotice)) == 1
    end

    test "connect_email: nobody is told, not even the account's own address" do
      user = user_with_methods(:google, google_email: "Ana@Example.com")
      assert {:ok, token} = SignInMethods.create_proof(:connect_email, user.id, "ana@example.com")

      assert {:ok, _} = SignInMethods.connect_email(token, user)

      assert Repo.all(SignInMethodNotice) == []
      assert all_enqueued(worker: DeliverMethodNotice) == []
    end
  end

  describe "guard/1" do
    test "returns the value of the function" do
      assert SignInMethods.guard(fn -> {:ok, 1} end) == {:ok, 1}
    end

    test "turns a database failure into {:error, :failed}" do
      assert SignInMethods.guard(fn -> Repo.query!("SELECT * FROM no_such_table") end) ==
               {:error, :failed}
    end

    test "does not hide other errors" do
      assert_raise RuntimeError, fn -> SignInMethods.guard(fn -> raise "boom" end) end
    end
  end

  describe "prune/1" do
    test "deletes the proofs past their expiry and the notices older than the notice lifetime" do
      user = user_with_methods(:google)
      session = Fretmonk.Accounts.create_session(user) |> elem(2)
      now = Clock.utc_now()

      proof = fn token, expires_at ->
        Repo.insert!(%Fretmonk.Accounts.SignInMethodProof{
          kind: :add_google,
          token_hash: token,
          user_id: user.id,
          session_id: session.id,
          expires_at: expires_at,
          inserted_at: now
        })
      end

      stale_proof = proof.("a", DateTime.add(now, -1))
      live_proof = proof.("b", DateTime.add(now, 60))

      notice = fn at ->
        Repo.insert!(%SignInMethodNotice{
          user_id: user.id,
          recipient: "g@example.com",
          event: :added,
          method_kind: :email,
          method_email: "e@example.com",
          locale: "en-US",
          occurred_at: at
        })
      end

      old_notice = notice.(DateTime.add(now, -SignInMethods.notice_ttl_seconds() - 1))
      new_notice = notice.(DateTime.add(now, -60))

      assert {1, 1} = SignInMethods.prune(now)

      refute Repo.get(Fretmonk.Accounts.SignInMethodProof, stale_proof.id)
      assert Repo.get(Fretmonk.Accounts.SignInMethodProof, live_proof.id)
      refute Repo.get(SignInMethodNotice, old_notice.id)
      assert Repo.get(SignInMethodNotice, new_notice.id)
    end
  end

  describe "lifetimes" do
    test "default to 15 minutes" do
      assert SignInMethods.proof_ttl_seconds() == 900
      assert SignInMethods.notice_ttl_seconds() == 900
    end
  end
end
