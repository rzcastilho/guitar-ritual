defmodule GuitarRitual.AccountsFixtures do
  @moduledoc "Test helpers for creating accounts and sessions."

  alias GuitarRitual.Accounts

  def unique_provider_uid, do: "sub-#{System.unique_integer([:positive])}"

  def valid_identity(attrs \\ %{}) do
    Enum.into(attrs, %{
      sub: unique_provider_uid(),
      email: "person#{System.unique_integer([:positive])}@example.com",
      name: "Test Person",
      picture: "https://example.com/photo.jpg"
    })
  end

  def user_fixture(attrs \\ %{}) do
    {:ok, user} = attrs |> valid_identity() |> Accounts.sign_in_with_identity()
    user
  end

  @doc "Creates a session for `user`; returns the raw cookie token."
  def session_token_fixture(user) do
    {:ok, token, _session} = Accounts.create_session(user)
    token
  end
end
