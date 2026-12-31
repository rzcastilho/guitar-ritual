defmodule Fretmonk.Accounts.SignInMethodsMigrationTest do
  # Spec 067, data-model.md § 2 and quickstart "Migration check". DDL is transactional, so running
  # `down` and `up` inside the sandbox leaves the database untouched.
  use Fretmonk.DataCase, async: false

  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.SignInMethod

  @migration "priv/repo/migrations/20261231043948_add_linked_sign_in_methods.exs"
  @version 20_261_231_043_948

  setup_all do
    [{module, _}] = Code.compile_file(@migration)
    {:ok, migration: module}
  end

  defp run(module, direction) do
    Ecto.Migration.Runner.run(
      Repo,
      Repo.config(),
      @version,
      module,
      :forward,
      direction,
      direction,
      log: false
    )
  end

  defp uuid, do: Ecto.UUID.dump!(Ecto.UUID.generate())

  defp insert_old_user(provider, uid, email, at) do
    id = uuid()

    Repo.query!(
      "INSERT INTO users (id, provider, provider_uid, email, last_access_at, inserted_at, updated_at) " <>
        "VALUES ($1, $2, $3, $4, $5, $5, $5)",
      [id, provider, uid, email, at]
    )

    Ecto.UUID.cast!(id)
  end

  describe "up" do
    test "gives each existing user one method of the kind of users.provider", %{migration: module} do
      run(module, :down)

      at = ~U[2026-03-04 10:11:12Z]
      google_id = insert_old_user("google", "sub-1", "g@example.com", at)
      email_id = insert_old_user("email", "e@example.com", "e@example.com", at)

      run(module, :up)

      assert [%{kind: :google, identifier: "sub-1", email: "g@example.com"} = google] =
               Repo.all(from m in SignInMethod, where: m.user_id == ^google_id)

      assert [%{kind: :email, identifier: "e@example.com", email: "e@example.com"} = email] =
               Repo.all(from m in SignInMethod, where: m.user_id == ^email_id)

      assert google.inserted_at == at
      assert email.inserted_at == at

      refute column?("users", "provider_uid")
    end
  end

  describe "constraints after up" do
    test "(kind, identifier) is unique across accounts" do
      a = user_with_methods(:google, sub: "same-sub")
      b = user_with_methods(:email)

      assert_raise Postgrex.Error, ~r/user_sign_in_methods_kind_identifier_index/, fn ->
        Repo.query!(
          "INSERT INTO user_sign_in_methods (id, user_id, kind, identifier, email, inserted_at, updated_at) " <>
            "VALUES (gen_random_uuid(), $1, 'google', 'same-sub', 'x@example.com', now(), now())",
          [Ecto.UUID.dump!(b.id)]
        )
      end

      assert method_of(a, :google)
    end

    test "an account has at most one method of each kind" do
      user = user_with_methods(:google)

      assert_raise Postgrex.Error, ~r/user_sign_in_methods_user_id_kind_index/, fn ->
        Repo.query!(
          "INSERT INTO user_sign_in_methods (id, user_id, kind, identifier, email, inserted_at, updated_at) " <>
            "VALUES (gen_random_uuid(), $1, 'google', 'other-sub', 'x@example.com', now(), now())",
          [Ecto.UUID.dump!(user.id)]
        )
      end
    end

    test "kind accepts only google and email" do
      user = user_with_methods(:google)

      assert_raise Postgrex.Error, ~r/user_sign_in_methods_kind_allowed/, fn ->
        Repo.query!(
          "INSERT INTO user_sign_in_methods (id, user_id, kind, identifier, email, inserted_at, updated_at) " <>
            "VALUES (gen_random_uuid(), $1, 'github', 'x', 'x@example.com', now(), now())",
          [Ecto.UUID.dump!(user.id)]
        )
      end
    end

    test "methods go with the user" do
      user = user_with_methods(:both)
      Repo.delete_all(from u in Fretmonk.Accounts.User, where: u.id == ^user.id)

      assert Repo.aggregate(from(m in SignInMethod, where: m.user_id == ^user.id), :count) == 0
    end

    test "an add link needs its account, a sign-in link needs its device" do
      assert_raise Postgrex.Error, ~r/email_sign_in_links_purpose_fields/, fn ->
        Repo.query!(
          "INSERT INTO email_sign_in_links (id, email, purpose, locale, inserted_at, expires_at) " <>
            "VALUES (gen_random_uuid(), 'a@example.com', 'add_method', 'en-US', now(), now())"
        )
      end

      assert_raise Postgrex.Error, ~r/email_sign_in_links_purpose_fields/, fn ->
        Repo.query!(
          "INSERT INTO email_sign_in_links (id, email, locale, inserted_at, expires_at) " <>
            "VALUES (gen_random_uuid(), 'a@example.com', 'en-US', now(), now())"
        )
      end
    end

    test "a proof needs the fields of its kind" do
      user = user_with_methods(:google)

      assert_raise Postgrex.Error, ~r/sign_in_method_proofs_kind_fields/, fn ->
        Repo.query!(
          "INSERT INTO sign_in_method_proofs (id, kind, token_hash, user_id, expires_at, inserted_at) " <>
            "VALUES (gen_random_uuid(), 'add_google', 'hash', $1, now(), now())",
          [Ecto.UUID.dump!(user.id)]
        )
      end
    end
  end

  describe "down" do
    test "restores users.provider_uid and the two dropped indexes", %{migration: module} do
      google = user_fixture()
      email = email_user_fixture("ana@example.com")
      sub = method_of(google, :google).identifier

      run(module, :down)

      assert %{rows: rows} = Repo.query!("SELECT id, provider_uid FROM users")
      uids = Map.new(rows, fn [id, uid] -> {Ecto.UUID.cast!(id), uid} end)
      assert uids[google.id] == sub
      assert uids[email.id] == "ana@example.com"

      refute table?("user_sign_in_methods")
      refute table?("sign_in_method_proofs")
      refute table?("sign_in_method_notices")
      refute column?("email_sign_in_links", "purpose")
      refute column?("email_sign_in_links", "user_id")

      assert index?("users_provider_provider_uid_index")
      assert index?("users_google_email_lower_index")
    end

    test "drops the add links, which the old shape cannot hold", %{migration: module} do
      user = user_fixture()

      Repo.query!(
        "INSERT INTO email_sign_in_links (id, email, purpose, user_id, locale, inserted_at, expires_at) " <>
          "VALUES (gen_random_uuid(), 'a@example.com', 'add_method', $1, 'en-US', now(), now())",
        [Ecto.UUID.dump!(user.id)]
      )

      run(module, :down)

      assert %{rows: [[0]]} = Repo.query!("SELECT count(*) FROM email_sign_in_links")
    end

    test "up after down keeps the method the account was created with; the old shape has room for one",
         %{migration: module} do
      user = user_with_methods(:both, created_with: :email)
      [email, _google] = list_methods(user)

      run(module, :down)
      run(module, :up)

      assert list_methods(user) == [email]
    end
  end

  defp list_methods(user) do
    Repo.all(
      from m in SignInMethod,
        where: m.user_id == ^user.id,
        order_by: m.kind,
        select: {m.kind, m.identifier, m.email, m.inserted_at}
    )
  end

  defp column?(table, column) do
    %{rows: [[count]]} =
      Repo.query!(
        "SELECT count(*) FROM information_schema.columns WHERE table_name = $1 AND column_name = $2",
        [table, column]
      )

    count > 0
  end

  defp table?(table) do
    %{rows: [[count]]} =
      Repo.query!("SELECT count(*) FROM information_schema.tables WHERE table_name = $1", [table])

    count > 0
  end

  defp index?(name) do
    %{rows: [[count]]} =
      Repo.query!("SELECT count(*) FROM pg_indexes WHERE indexname = $1", [name])

    count > 0
  end
end
