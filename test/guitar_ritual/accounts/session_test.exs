defmodule GuitarRitual.Accounts.SessionTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Accounts
  alias GuitarRitual.Accounts.{Scope, UserSession}

  import GuitarRitual.AccountsFixtures

  setup do
    user = user_fixture()
    token = session_token_fixture(user)
    %{user: user, token: token}
  end

  defp age(token, seconds) do
    hash = :crypto.hash(:sha256, token)
    at = DateTime.utc_now() |> DateTime.add(-seconds) |> DateTime.truncate(:second)

    Repo.update_all(from(s in UserSession, where: s.token_hash == ^hash),
      set: [last_active_at: at]
    )

    at
  end

  defp last_active_at(token) do
    hash = :crypto.hash(:sha256, token)
    Repo.one(from s in UserSession, where: s.token_hash == ^hash, select: s.last_active_at)
  end

  @day 86_400

  test "a fresh token resolves to a scope with the user and session", %{user: user, token: token} do
    assert %Scope{user: found, session_id: session_id} = Accounts.fetch_scope_by_token(token)
    assert found.id == user.id
    assert Repo.get!(UserSession, session_id)
  end

  test "unknown or malformed tokens resolve to nil" do
    assert Accounts.fetch_scope_by_token(:crypto.strong_rand_bytes(32)) == nil
    assert Accounts.fetch_scope_by_token(nil) == nil
    assert Accounts.fetch_scope_by_token(123) == nil
  end

  test "the token is stored only as its SHA-256 hash", %{token: token} do
    [session] = Repo.all(UserSession)

    assert session.token_hash == :crypto.hash(:sha256, token)
    refute session.token_hash == token
    assert byte_size(token) == 32
  end

  test "14 days + 1 minute idle: invalid and the row is deleted", %{token: token} do
    age(token, 14 * @day + 60)

    assert Accounts.fetch_scope_by_token(token) == nil
    assert Repo.aggregate(UserSession, :count) == 0
  end

  test "13 days idle: valid and renewed", %{token: token, user: user} do
    old = age(token, 13 * @day)

    assert %Scope{} = Accounts.fetch_scope_by_token(token)

    assert DateTime.compare(last_active_at(token), old) == :gt
    assert DateTime.diff(DateTime.utc_now(), last_active_at(token)) < 60
    assert DateTime.diff(DateTime.utc_now(), Repo.reload!(user).last_access_at) < 60
  end

  test "a second request within the hour does not write", %{token: token} do
    recent = age(token, 30 * 60)

    assert %Scope{} = Accounts.fetch_scope_by_token(token)
    assert last_active_at(token) == recent

    assert %Scope{} = Accounts.fetch_scope_by_token(token)
    assert last_active_at(token) == recent
  end

  test "renewal happens once, then the next request is a no-op", %{token: token} do
    age(token, 2 * 3_600)

    assert %Scope{} = Accounts.fetch_scope_by_token(token)
    renewed = last_active_at(token)

    assert %Scope{} = Accounts.fetch_scope_by_token(token)
    assert last_active_at(token) == renewed
  end

  test "delete_session/1 revokes only that browser", %{user: user, token: token} do
    other = session_token_fixture(user)

    assert :ok = Accounts.delete_session(token)
    assert :ok = Accounts.delete_session(token)

    assert Accounts.fetch_scope_by_token(token) == nil
    assert %Scope{} = Accounts.fetch_scope_by_token(other)
  end

  test "deleting the user cascades to sessions", %{user: user} do
    Repo.delete!(user)
    assert Repo.aggregate(UserSession, :count) == 0
  end
end
