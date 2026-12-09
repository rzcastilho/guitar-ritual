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

  @doc "Creates a user. Accepts a `:theme` option (default `:system`) alongside identity attrs."
  def user_fixture(attrs \\ %{}) do
    {theme, attrs} = attrs |> Enum.into(%{}) |> Map.pop(:theme, :system)
    {:ok, user} = attrs |> valid_identity() |> Accounts.sign_in_with_identity()

    case theme do
      :system -> user
      theme -> user |> Ecto.Changeset.change(theme: theme) |> GuitarRitual.Repo.update!()
    end
  end

  @doc "Creates a session for `user`; returns the raw cookie token."
  def session_token_fixture(user) do
    {:ok, token, _session} = Accounts.create_session(user)
    token
  end
end
