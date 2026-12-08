defmodule GuitarRitual.Accounts.ThemeTest do
  # The :theme_save fault seam is global (persistent_term), so this file is not async.
  use GuitarRitual.DataCase, async: false

  alias GuitarRitual.Accounts
  alias GuitarRitual.Accounts.{Scope, User}
  alias GuitarRitual.Exercises.FaultInjection
  alias GuitarRitual.Repo

  import GuitarRitual.AccountsFixtures

  defp scope_for(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  test "new users default to :system" do
    assert user_fixture().theme == :system
  end

  test "pre-existing rows read :system" do
    user = user_fixture()
    Repo.query!("UPDATE users SET theme = DEFAULT WHERE id = $1", [Ecto.UUID.dump!(user.id)])
    assert Repo.get!(User, user.id).theme == :system
  end

  test "the database constraint rejects other values" do
    user = user_fixture()

    assert_raise Postgrex.Error, ~r/users_theme_allowed/, fn ->
      Repo.query!("UPDATE users SET theme = 'purple' WHERE id = $1", [Ecto.UUID.dump!(user.id)])
    end
  end

  describe "update_theme/2" do
    test "stores the value for the scope's own user only" do
      user = user_fixture()
      other = user_fixture()

      assert {:ok, %User{theme: :dark}} = Accounts.update_theme(scope_for(user), "dark")
      assert Repo.get!(User, user.id).theme == :dark
      assert Repo.get!(User, other.id).theme == :system
    end

    test "accepts atoms and is idempotent" do
      scope = scope_for(user_fixture())
      assert {:ok, %User{theme: :light}} = Accounts.update_theme(scope, :light)

      assert {:ok, %User{theme: :light}} =
               Accounts.update_theme(%{scope | user: Repo.get!(User, scope.user.id)}, "light")
    end

    test "invalid values return :invalid and do not write" do
      user = user_fixture(theme: :dark)

      for bad <- ["purple", "", nil, 1, "DARK"] do
        assert {:error, :invalid} = Accounts.update_theme(scope_for(user), bad)
      end

      assert Repo.get!(User, user.id).theme == :dark
    end

    test "an injected :theme_save fault returns :db_error once" do
      user = user_fixture()
      FaultInjection.fail_next!(:theme_save)

      assert {:error, :db_error} = Accounts.update_theme(scope_for(user), "light")
      assert Repo.get!(User, user.id).theme == :system
      assert {:ok, %User{theme: :light}} = Accounts.update_theme(scope_for(user), "light")
    end
  end

  test "theme/1 maps nil and unknown values to :system" do
    assert Accounts.theme(%User{theme: nil}) == :system
    assert Accounts.theme(%User{theme: :bogus}) == :system
    assert Accounts.theme(%User{theme: :dark}) == :dark
    assert Accounts.theme(%User{theme: :light}) == :light
  end

  test "parse_theme/1 accepts only the three strings" do
    assert Accounts.parse_theme("system") == {:ok, :system}
    assert Accounts.parse_theme("dark") == {:ok, :dark}
    assert Accounts.parse_theme("light") == {:ok, :light}

    for bad <- ["Dark", "", "auto", nil, :dark, 1] do
      assert Accounts.parse_theme(bad) == :error
    end
  end

  test "sign-in upsert preserves a stored theme" do
    identity = valid_identity()
    {:ok, user} = Accounts.sign_in_with_identity(identity)
    {:ok, _} = Accounts.update_theme(scope_for(user), "dark")

    {:ok, again} = Accounts.sign_in_with_identity(%{identity | name: "Renamed"})
    assert again.id == user.id
    assert again.theme == :dark
    assert Repo.get!(User, user.id).theme == :dark
  end
end
