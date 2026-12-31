defmodule Fretmonk.Accounts.UserEmailTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Accounts.{SignInMethod, User}
  alias Fretmonk.Repo

  @now ~U[2026-12-31 10:00:00Z]

  defp attrs(address \\ "ana@example.com"),
    do: %{address: address, locale: "en-US", now: @now}

  describe "email_account_changeset/2" do
    test "sets the identity on the struct and casts nothing" do
      changeset = User.email_account_changeset(%User{}, attrs())

      assert changeset.valid?
      assert changeset.changes.provider == :email
      refute Map.has_key?(changeset.changes, :provider_uid)
      assert changeset.changes.email == "ana@example.com"
      assert changeset.changes.locale == "en-US"
      assert changeset.changes.last_access_at == @now
      refute Map.has_key?(changeset.changes, :name)
      refute Map.has_key?(changeset.changes, :tier)
    end

    test "inserts an account with no name and the default tier" do
      user = %User{} |> User.email_account_changeset(attrs()) |> Repo.insert!()

      assert user.provider == :email
      assert is_nil(user.name)
      assert is_nil(user.photo_url)
      assert user.tier == %User{}.tier
    end

    test "refuses a second account for the same (kind, identifier) of a method" do
      first = %User{} |> User.email_account_changeset(attrs()) |> Repo.insert!()
      second = %User{} |> User.email_account_changeset(attrs()) |> Repo.insert!()

      method = fn user ->
        %SignInMethod{
          user_id: user.id,
          kind: :email,
          identifier: "ana@example.com",
          email: "ana@example.com",
          inserted_at: @now,
          updated_at: @now
        }
      end

      assert {:ok, _} = first |> method.() |> SignInMethod.changeset() |> Repo.insert()

      assert {:error, changeset} =
               second |> method.() |> SignInMethod.changeset() |> Repo.insert()

      assert SignInMethod.error_reason(changeset) == :taken
    end

    test "refuses a second method of the same kind for one account" do
      user = %User{} |> User.email_account_changeset(attrs()) |> Repo.insert!()

      insert = fn identifier ->
        %SignInMethod{
          user_id: user.id,
          kind: :email,
          identifier: identifier,
          email: identifier,
          inserted_at: @now,
          updated_at: @now
        }
        |> SignInMethod.changeset()
        |> Repo.insert()
      end

      assert {:ok, _} = insert.("a@example.com")
      assert {:error, changeset} = insert.("b@example.com")
      assert SignInMethod.error_reason(changeset) == :already_connected
    end

    test "an email and a Google account may share an address" do
      %User{provider: :google, last_access_at: @now}
      |> User.identity_changeset(%{email: "ana@example.com"})
      |> Repo.insert!()

      assert {:ok, _} = %User{} |> User.email_account_changeset(attrs()) |> Repo.insert()
    end

    test "refuses an unknown locale" do
      changeset = User.email_account_changeset(%User{}, %{attrs() | locale: "xx"})

      refute changeset.valid?
      assert %{locale: [_]} = errors_on(changeset)
    end
  end

  describe "display_name_changeset/2" do
    defp name_changeset(name), do: User.display_name_changeset(%User{}, %{"name" => name})

    test "accepts 1 and 60 graphemes" do
      assert name_changeset("A").valid?
      assert name_changeset(String.duplicate("a", 60)).valid?
    end

    test "trims" do
      changeset = name_changeset("  Ana Silva \n")

      assert changeset.valid?
      assert Ecto.Changeset.get_change(changeset, :name) == "Ana Silva"
    end

    test "refuses empty and blank" do
      refute name_changeset("").valid?
      refute name_changeset("   ").valid?
      assert %{name: [_]} = errors_on(name_changeset(""))
    end

    test "refuses 61 graphemes" do
      changeset = name_changeset(String.duplicate("a", 61))

      refute changeset.valid?
      assert %{name: [_]} = errors_on(changeset)
    end

    test "refuses values shaped like an email address" do
      refute name_changeset("a@b.co").valid?
      refute name_changeset("x@y.z").valid?
      refute name_changeset("Ana ana@example.com").valid?
    end

    test "accepts a name with @ and no dot after it" do
      assert name_changeset("ana@home").valid?
      assert name_changeset("@ana").valid?
      assert name_changeset("a.b@c").valid?
    end

    test "counts graphemes, not bytes" do
      # 60 accented graphemes are 120 bytes; the family emoji is one grapheme of five code points.
      assert name_changeset(String.duplicate("é", 60)).valid?
      assert name_changeset(String.duplicate("👨‍👩‍👧", 30)).valid?
      refute name_changeset(String.duplicate("é", 61)).valid?
    end

    test "refuses a name that would overflow the 200 code point column" do
      # 60 graphemes of 5 code points each: within the grapheme limit, beyond the column.
      refute name_changeset(String.duplicate("👨‍👩‍👧", 60)).valid?
    end

    test "casts only the name" do
      changeset =
        User.display_name_changeset(%User{}, %{
          "name" => "Ana",
          "email" => "x@y.co",
          "tier" => "free"
        })

      assert Map.keys(changeset.changes) == [:name]
    end
  end
end
