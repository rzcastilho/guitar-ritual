defmodule GuitarRitual.Templates.IdentitiesTest do
  use GuitarRitual.DataCase, async: true

  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Templates
  alias GuitarRitual.Templates.TeamIdentity

  describe "grant_identity/2" do
    test "returns the plaintext token once and stores only its SHA-256" do
      assert {:ok, identity, token} = Templates.grant_identity("Ana Souza")
      assert token =~ ~r/\Agrt_[A-Za-z0-9_-]{43}\z/
      assert identity.token_hash == :crypto.hash(:sha256, token)
      refute Repo.get!(TeamIdentity, identity.id).token_hash == token
    end

    test "expires in 180 days by default" do
      {:ok, identity, _} = Templates.grant_identity("Ana")
      assert_in_delta DateTime.diff(identity.expires_at, DateTime.utc_now(), :day), 180, 1
    end

    test "accepts 1 to 365 days only" do
      assert {:ok, _, _} = Templates.grant_identity("A", 1)
      assert {:ok, _, _} = Templates.grant_identity("B", 365)
      assert {:error, changeset} = Templates.grant_identity("C", 0)
      assert %{expires_at: _} = errors_on(changeset)
      assert {:error, _} = Templates.grant_identity("D", 366)
    end

    test "label is 1 to 100 characters" do
      assert {:error, changeset} = Templates.grant_identity("   ")
      assert %{label: _} = errors_on(changeset)
      assert {:ok, _, _} = Templates.grant_identity(String.duplicate("a", 100))
      assert {:error, _} = Templates.grant_identity(String.duplicate("a", 101))
    end
  end

  describe "authenticate/1" do
    test "accepts a granted token" do
      {:ok, identity, token} = Templates.grant_identity("Ana")
      assert {:ok, found} = Templates.authenticate(token)
      assert found.id == identity.id
    end

    test "rejects unknown, malformed, revoked and expired tokens" do
      {:ok, identity, token} = Templates.grant_identity("Ana")

      expired =
        team_identity_fixture(token: "grt_expired", expires_at: ~U[2020-01-01 00:00:00.000000Z])

      assert :error = Templates.authenticate("grt_unknown")
      assert :error = Templates.authenticate("")
      assert :error = Templates.authenticate(nil)
      assert :error = Templates.authenticate(123)
      assert :error = Templates.authenticate(String.duplicate("x", 5_000))
      assert :error = Templates.authenticate("grt_expired")
      assert expired.id

      :ok = Templates.revoke_identity(identity.id)
      assert :error = Templates.authenticate(token)
    end
  end

  describe "revoke_identity/1" do
    test "is idempotent and isolated to one identity" do
      {:ok, one, token_one} = Templates.grant_identity("One")
      {:ok, _two, token_two} = Templates.grant_identity("Two")

      assert :ok = Templates.revoke_identity(one.id)
      first = Repo.get!(TeamIdentity, one.id).revoked_at
      assert first
      assert :ok = Templates.revoke_identity(one.id)
      assert Repo.get!(TeamIdentity, one.id).revoked_at == first

      assert :error = Templates.authenticate(token_one)
      assert {:ok, _} = Templates.authenticate(token_two)
    end

    test "unknown or malformed ids are not found" do
      assert {:error, :not_found} = Templates.revoke_identity(Ecto.UUID.generate())
      assert {:error, :not_found} = Templates.revoke_identity("nope")
    end
  end

  describe "list_identities/0" do
    test "never exposes the hash" do
      {:ok, identity, _} = Templates.grant_identity("Ana")
      assert [listed | _] = Templates.list_identities()
      assert Enum.any?(Templates.list_identities(), &(&1.id == identity.id))
      assert Enum.all?(Templates.list_identities(), &is_nil(&1.token_hash))
      assert listed.label
    end
  end

  describe "list_changes/1" do
    test "newest first, survives revocation" do
      {:ok, identity, _} = Templates.grant_identity("Ana Souza")
      item = template_attrs(%{"key" => "chg-1"})
      {:ok, _} = Templates.apply_batch(identity, %{"templates" => [item]})
      changed = put_in(item, ["texts", "pt", "instructions"], "Outra")
      {:ok, _} = Templates.apply_batch(identity, %{"templates" => [changed]})
      :ok = Templates.revoke_identity(identity.id)

      assert {:ok, [newest, oldest]} = Templates.list_changes("chg-1")
      assert newest.action == "update"
      assert oldest.action == "load"
      assert newest.identity_label == "Ana Souza"
    end

    test "is capped at 500" do
      identity = team_identity_fixture()
      now = DateTime.utc_now()

      rows =
        for _ <- 1..510 do
          %{
            id: Ecto.UUID.generate(),
            team_identity_id: identity.id,
            identity_label: "x",
            action: "update",
            template_key: "many",
            inserted_at: now
          }
        end

      Repo.insert_all(GuitarRitual.Templates.TemplateChange, rows)
      assert {:ok, changes} = Templates.list_changes("many")
      assert length(changes) == 500
    end

    test "an invalid key is refused" do
      assert {:error, :key_invalid} = Templates.list_changes("Bad Key")
      assert {:error, :key_invalid} = Templates.list_changes(nil)
      assert {:ok, []} = Templates.list_changes("never-loaded")
    end
  end
end
