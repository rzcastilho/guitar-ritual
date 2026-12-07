defmodule GuitarRitual.AccountsTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Accounts
  alias GuitarRitual.Accounts.User

  import GuitarRitual.AccountsFixtures

  describe "sign_in_with_identity/1" do
    test "first sign-in creates one account with only the identity fields" do
      identity = valid_identity(name: "  Ana Souza  ")

      assert {:ok, %User{} = user} = Accounts.sign_in_with_identity(identity)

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
end
