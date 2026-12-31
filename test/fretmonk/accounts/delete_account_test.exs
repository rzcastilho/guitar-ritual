defmodule Fretmonk.Accounts.DeleteAccountTest do
  use Fretmonk.DataCase, async: false

  import Ecto.Query

  alias Fretmonk.Accounts
  alias Fretmonk.AccountsFixtures
  alias Fretmonk.DataExportFixtures
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.ExercisesFixtures
  alias Fretmonk.Plans.{Block, Plan}
  alias Fretmonk.Practice
  alias Fretmonk.Practice.{CompletedSession, DayState, TempoEntry}
  alias Fretmonk.PracticeFixtures
  alias Fretmonk.Exercises.Exercise

  setup do
    user = AccountsFixtures.user_fixture()
    scope = ExercisesFixtures.scope_fixture(user)
    AccountsFixtures.session_token_fixture(user)
    data = DataExportFixtures.full_account_fixture(scope)

    # A day state of the user (written by the practice screen).
    %{plan: plan} = %{plan: hd(data.plans)}

    Repo.insert!(%DayState{
      user_id: user.id,
      plan_id: plan.id,
      date: Date.utc_today(),
      weekday: 1,
      saved_at: DateTime.utc_now()
    })

    {:ok, user: user, scope: scope, data: data}
  end

  defp usage_rows(account_id) do
    %{rows: [[count]]} =
      Repo.query!(
        "SELECT count(*) FROM usage_events WHERE account_id = $1",
        [Ecto.UUID.dump!(account_id)]
      )

    count
  end

  defp owned_counts(user_id) do
    %{
      users: Repo.aggregate(from(u in Accounts.User, where: u.id == ^user_id), :count),
      sessions:
        Repo.aggregate(from(s in Accounts.UserSession, where: s.user_id == ^user_id), :count),
      exercises: Repo.aggregate(from(e in Exercise, where: e.user_id == ^user_id), :count),
      plans: Repo.aggregate(from(p in Plan, where: p.user_id == ^user_id), :count),
      tempo: Repo.aggregate(from(t in TempoEntry, where: t.user_id == ^user_id), :count),
      practice: Repo.aggregate(from(s in CompletedSession, where: s.user_id == ^user_id), :count),
      day_states: Repo.aggregate(from(d in DayState, where: d.user_id == ^user_id), :count)
    }
  end

  test "erases the user and everything it owns", %{user: user, scope: scope, data: data} do
    plan_ids = Enum.map(data.plans, & &1.id)
    assert Repo.aggregate(from(b in Block, where: b.plan_id in ^plan_ids), :count) > 0
    assert Enum.all?(owned_counts(user.id), fn {_, count} -> count > 0 end)

    assert {:ok, %{locale: "pt-BR", socket_ids: [_ | _] = ids}} =
             Accounts.delete_own_account(scope)

    assert Enum.all?(ids, &String.starts_with?(&1, "user_sessions:"))
    assert Enum.all?(owned_counts(user.id), fn {_, count} -> count == 0 end)
    assert Repo.aggregate(from(b in Block, where: b.plan_id in ^plan_ids), :count) == 0
  end

  test "usage events survive, re-keyed to one new id", %{user: user, scope: scope} do
    Repo.query!(
      "INSERT INTO usage_events (id, account_id, type, date) VALUES (gen_random_uuid(), $1, 'tempo_logged', current_date), (gen_random_uuid(), $1, 'plan_copied', current_date)",
      [Ecto.UUID.dump!(user.id)]
    )

    assert usage_rows(user.id) >= 2
    before = Repo.aggregate("usage_events", :count)

    assert {:ok, _} = Accounts.delete_own_account(scope)

    assert usage_rows(user.id) == 0
    assert Repo.aggregate("usage_events", :count) == before

    %{rows: groups} =
      Repo.query!(
        "SELECT account_id, count(*) FROM usage_events GROUP BY account_id HAVING count(*) >= 2"
      )

    assert groups != []
  end

  test "a second call is not_found and writes nothing", %{user: user, scope: scope} do
    assert {:ok, _} = Accounts.delete_own_account(scope)
    before = Repo.aggregate("usage_events", :count)

    assert {:error, :not_found} = Accounts.delete_own_account(scope)
    assert Repo.aggregate("usage_events", :count) == before
    assert owned_counts(user.id).users == 0
  end

  test "a stale scope writes nothing through the practice facts", %{
    user: user,
    scope: scope,
    data: data
  } do
    assert {:ok, _} = Accounts.delete_own_account(scope)

    fact = PracticeFixtures.tempo_fact("tempo_logged", hd(data.plans).id)

    try do
      Practice.record_fact(scope, fact)
    rescue
      Postgrex.Error -> :rejected
    end

    assert owned_counts(user.id).tempo == 0
  end

  test "signing in again with the same identity creates a new empty user", %{
    user: user,
    scope: scope
  } do
    assert {:ok, _} = Accounts.delete_own_account(scope)

    assert {:ok, again} =
             Accounts.sign_in_with_identity(
               %{sub: user.provider_uid, email: user.email, name: "Again", picture: nil},
               "en-US"
             )

    refute again.id == user.id
    counts = owned_counts(again.id)
    assert %{exercises: 0, plans: 0, tempo: 0, practice: 0, day_states: 0} = counts
  end

  test "a failure after the delete rolls everything back, and a retry succeeds", %{
    user: user,
    scope: scope
  } do
    Repo.query!(
      "INSERT INTO usage_events (id, account_id, type, date) VALUES (gen_random_uuid(), $1, 'tempo_logged', current_date)",
      [Ecto.UUID.dump!(user.id)]
    )

    before_counts = owned_counts(user.id)
    before_usage = usage_rows(user.id)
    before_total = Repo.aggregate("usage_events", :count)
    assert before_usage >= 1

    FaultInjection.fail_next!(:account_delete, user.id)
    assert {:error, :failed} = Accounts.delete_own_account(scope)

    assert owned_counts(user.id) == before_counts
    assert usage_rows(user.id) == before_usage
    assert Repo.aggregate("usage_events", :count) == before_total

    assert {:ok, %{socket_ids: [_ | _]}} = Accounts.delete_own_account(scope)
    assert Enum.all?(owned_counts(user.id), fn {_, count} -> count == 0 end)
    assert usage_rows(user.id) == 0
  end

  describe "other users and Team content" do
    # Every row of `table` as JSON text, in a stable order.
    defp table_rows(table) do
      %{rows: rows} =
        Repo.query!("SELECT to_jsonb(t)::text FROM #{table} t ORDER BY to_jsonb(t)::text")

      rows
    end

    defp rows_of(table, column, id) do
      %{rows: rows} =
        Repo.query!(
          "SELECT to_jsonb(t)::text FROM #{table} t WHERE #{column} = $1 ORDER BY to_jsonb(t)::text",
          [Ecto.UUID.dump!(id)]
        )

      rows
    end

    defp user_snapshot(user_id) do
      for table <-
            ~w(exercises plans practice_tempo_entries practice_sessions practice_day_states),
          into: %{} do
        {table, rows_of(table, "user_id", user_id)}
      end
      |> Map.put(
        "plan_blocks",
        Repo.query!(
          "SELECT to_jsonb(b)::text FROM plan_blocks b JOIN plans p ON p.id = b.plan_id WHERE p.user_id = $1 ORDER BY 1",
          [Ecto.UUID.dump!(user_id)]
        ).rows
      )
    end

    @team_tables ~w(exercise_template_texts gallery_plans gallery_plan_texts gallery_plan_blocks
                    template_changes gallery_plan_changes)

    defp team_snapshot do
      team_exercises =
        Repo.query!(
          "SELECT to_jsonb(e)::text FROM exercises e WHERE e.user_id IS NULL ORDER BY 1"
        ).rows

      Map.new([
        {"team_exercises", team_exercises} | Enum.map(@team_tables, &{&1, table_rows(&1)})
      ])
    end

    test "deleting one account changes nothing of another user or of the Team content", %{
      scope: scope_a
    } do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()

      user_b = AccountsFixtures.user_fixture()
      scope_b = ExercisesFixtures.scope_fixture(user_b)
      AccountsFixtures.session_token_fixture(user_b)
      DataExportFixtures.full_account_fixture(scope_b)

      assert {:ok, %{plan: _}} =
               Fretmonk.Plans.copy_ready_plan(scope_a, Ecto.UUID.generate(), source.key)

      assert {:ok, %{plan: copy_b}} =
               Fretmonk.Plans.copy_ready_plan(scope_b, Ecto.UUID.generate(), source.key)

      before_b = user_snapshot(user_b.id)
      before_team = team_snapshot()

      # The copy keeps its origin fields.
      assert Enum.any?(before_b["plans"], &String.contains?(hd(&1), source.key))
      assert Enum.any?(before_b["exercises"], &String.contains?(hd(&1), source.key))
      assert Repo.get!(Plan, copy_b.id).source_key == source.key

      assert {:ok, _} = Accounts.delete_own_account(scope_a)

      assert user_snapshot(user_b.id) == before_b
      assert team_snapshot() == before_team
      assert owned_counts(user_b.id).users == 1
    end
  end

  describe "publications (037)" do
    alias Fretmonk.Publications.Publication
    import Fretmonk.PublicationsFixtures

    test "deleting the account erases its publications, not others'; copies survive",
         %{user: user, scope: scope} do
      mine = publication_fixture(scope)
      other_scope = ExercisesFixtures.scope_fixture()
      theirs = publication_fixture(other_scope)

      {:ok, %{plan: copy}} = copy_for(other_scope, mine)

      assert {:ok, _} = Accounts.delete_own_account(scope)

      refute Repo.get(Publication, mine.id)
      assert Repo.get(Publication, theirs.id)
      assert {:error, :not_found} = Fretmonk.Gallery.get_publication(other_scope, mine.id)
      assert Repo.get(Plan, copy.id)
      assert Repo.get(Plan, copy.id).source_author == Accounts.display_name(user)
    end

    test "a failed deletion keeps the publications", %{user: user, scope: scope} do
      pub = publication_fixture(scope)

      FaultInjection.fail_next!(:account_delete, user.id)
      assert {:error, :failed} = Accounts.delete_own_account(scope)
      assert Repo.get(Publication, pub.id)
    end

    defp copy_for(scope, publication) do
      case Fretmonk.Plans.copy_publication(scope, Ecto.UUID.generate(), publication.id) do
        {:ok, result} -> {:ok, result}
        other -> other
      end
    end
  end

  describe "an email account" do
    alias Fretmonk.Accounts.{EmailSignIn, EmailSignInLink, EmailSignInRequest}

    @device :crypto.hash(:sha256, "device-nonce")

    defp ask(address, place) do
      EmailSignIn.request_link(address,
        return_to: nil,
        locale: "en-US",
        place: place,
        device_hash: @device
      )
    end

    defp address_rows(address) do
      key = EmailSignIn.key_hash(:address, address)
      Repo.aggregate(from(r in EmailSignInRequest, where: r.key_hash == ^key), :count)
    end

    setup do
      user = AccountsFixtures.email_user_fixture("ana@example.com")
      {:ok, :queued} = ask("ana@example.com", "10.0.0.1")
      {:ok, :queued} = ask("bia@example.com", "10.0.0.2")
      %{email_user: user, scope: ExercisesFixtures.scope_fixture(user)}
    end

    for {name, delete} <- [
          own: &Accounts.delete_own_account/1,
          admin: &Accounts.delete_account/1
        ] do
      test "deleting it (#{name}) erases its link and address records only", ctx do
        assert address_rows("ana@example.com") == 1
        assert address_rows("bia@example.com") == 1

        arg = if unquote(name) == :own, do: ctx.scope, else: ctx.email_user
        assert {:ok, _} = unquote(delete).(arg)

        refute Repo.get_by(EmailSignInLink, email: "ana@example.com")
        assert Repo.get_by(EmailSignInLink, email: "bia@example.com")
        assert address_rows("ana@example.com") == 0
        assert address_rows("bia@example.com") == 1
      end
    end

    test "an unused link then shows the expired page and a new link starts a new account", ctx do
      token = EmailSignIn.new_token()

      Repo.update_all(from(l in EmailSignInLink, where: l.email == "ana@example.com"),
        set: [token_hash: EmailSignIn.hash_token(token)]
      )

      assert {:ok, _} = Accounts.delete_own_account(ctx.scope)
      assert :expired = EmailSignIn.consume(token, "en-US")

      AccountsFixtures.age_sign_in_requests(61)
      assert {:ok, :queued} = ask("ana@example.com", "10.0.0.1")

      token = EmailSignIn.new_token()

      Repo.update_all(from(l in EmailSignInLink, where: l.email == "ana@example.com"),
        set: [token_hash: EmailSignIn.hash_token(token)]
      )

      assert {:created, again, _} = EmailSignIn.consume(token, "en-US")
      refute again.id == ctx.email_user.id
      assert Accounts.display_name_pending?(again)
    end
  end
end
