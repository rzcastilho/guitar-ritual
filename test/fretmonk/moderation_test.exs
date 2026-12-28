defmodule Fretmonk.ModerationTest do
  use Fretmonk.DataCase, async: true

  import Ecto.Query
  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.ModerationFixtures
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplatesFixtures, only: [template_fixture: 1]

  alias Ecto.Adapters.SQL.Sandbox
  alias Fretmonk.Moderation
  alias Fretmonk.Moderation.Record
  alias Fretmonk.Plans
  alias Fretmonk.Publications
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Repo

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    {identity, _token} = team_identity_fixture(%{label: "Ana (moderation)"})
    scope = scope_fixture(user_fixture())
    %{identity: identity, scope: scope, publication: publication_fixture(scope)}
  end

  defp records, do: Repo.all(from(r in Record, order_by: r.id))
  defp status(publication), do: Repo.get!(Publication, publication.id).status

  describe "withdraw/3" do
    test "published becomes withdrawn_by_team with one record", %{
      identity: identity,
      publication: publication
    } do
      assert {:ok, result} = Moderation.withdraw(identity, publication.id, %{})

      assert %{
               publication: %{id: id, state: :withdrawn_by_team},
               outcome: :changed,
               prior_state: :published,
               record_id: record_id
             } = result

      assert id == publication.id

      reloaded = Repo.get!(Publication, publication.id)
      assert reloaded.status == :withdrawn_by_team
      assert reloaded.team_prior_status == :published
      assert reloaded.withdrawn_at
      assert reloaded.content == publication.content
      assert reloaded.published_at == publication.published_at

      assert [record] = records()

      assert %{
               id: ^record_id,
               action: :withdraw,
               outcome: :changed,
               team_identity_id: identity_id,
               identity_label: "Ana (moderation)",
               publication_id: ^id,
               prior_state: :published,
               resulting_state: :withdrawn_by_team,
               refusal: nil
             } = record

      assert identity_id == identity.id
    end

    test "withdrawn_by_author keeps its prior state and withdrawn_at", %{
      identity: identity,
      scope: scope,
      publication: publication
    } do
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)
      before = Repo.get!(Publication, publication.id)
      assert before.status == :withdrawn_by_author

      assert {:ok, %{outcome: :changed, prior_state: :withdrawn_by_author}} =
               Moderation.withdraw(identity, publication.id, %{})

      reloaded = Repo.get!(Publication, publication.id)
      assert reloaded.status == :withdrawn_by_team
      assert reloaded.team_prior_status == :withdrawn_by_author
      assert reloaded.withdrawn_at == before.withdrawn_at
    end

    test "a repeat is no_change and still writes one record per call", %{
      identity: identity,
      publication: publication
    } do
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      before = Repo.get!(Publication, publication.id)

      assert {:ok, %{outcome: :no_change, prior_state: :withdrawn_by_team} = result} =
               Moderation.withdraw(identity, publication.id, %{})

      assert result.publication.state == :withdrawn_by_team
      assert Repo.get!(Publication, publication.id) == before
      assert [%{outcome: :changed}, %{outcome: :no_change, id: id}] = records()
      assert id == result.record_id
    end

    test "the reason is trimmed and stored; blank means none", %{
      identity: identity,
      publication: publication
    } do
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{"reason" => "  copyright  "})
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{"reason" => "   "})

      assert [%{reason: "copyright"}, %{reason: nil}] = records()
    end

    test "an overlong or non-string reason is refused with a record and no transition", %{
      identity: identity,
      publication: publication
    } do
      assert {:error, {:invalid_input, [%{field: "reason", code: "reason_too_long"}]}} =
               Moderation.withdraw(identity, publication.id, %{
                 "reason" => String.duplicate("a", 501)
               })

      assert {:error, {:invalid_input, [%{field: "reason", code: "reason_invalid"} = error]}} =
               Moderation.withdraw(identity, publication.id, %{"reason" => 42})

      refute error.message =~ "42"
      assert status(publication) == :published

      assert [
               %{
                 outcome: :refused,
                 refusal: :invalid_input,
                 reason: nil,
                 prior_state: :published
               },
               %{outcome: :refused, refusal: :invalid_input, reason: nil}
             ] = records()

      assert {:ok, _} =
               Moderation.withdraw(identity, publication.id, %{
                 "reason" => String.duplicate("é", 500)
               })
    end

    test "unknown, non-UUID and ready-made plan keys are not found and recorded", %{
      identity: identity
    } do
      unknown = Ecto.UUID.generate()

      assert {:error, :publication_not_found} = Moderation.withdraw(identity, unknown, %{})
      assert {:error, :publication_not_found} = Moderation.withdraw(identity, "nope", %{})

      assert {:error, :publication_not_found} =
               Moderation.withdraw(identity, "chromatic-plan", %{"reason" => "x"})

      assert [
               %{refusal: :publication_not_found, publication_id: ^unknown, reason: nil},
               %{refusal: :publication_not_found, publication_id: nil},
               %{refusal: :publication_not_found, publication_id: nil}
             ] = records()

      assert Enum.all?(
               records(),
               &(&1.outcome == :refused and &1.team_identity_id == identity.id)
             )
    end

    test "copies already made are untouched (FR-016)", %{
      identity: identity,
      publication: publication
    } do
      reader = scope_fixture(user_fixture())
      {:ok, %{plan: copy}} = Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id)

      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})

      assert %{name: "Week of scales", source_key: source_key} =
               Repo.get!(Fretmonk.Plans.Plan, copy.id)

      assert source_key == copy.source_key
      assert Repo.get!(Fretmonk.Plans.Plan, copy.id).updated_at == copy.updated_at
      assert [_] = Plans.list_plans(reader)
    end
  end

  describe "reach" do
    defp reach_of(publication) do
      row = Repo.get!(Publication, publication.id)
      {row.reach, row.made_public_at}
    end

    test "team withdraw and restore leave reach and made_public_at unchanged",
         %{identity: identity, publication: publication} do
      before = reach_of(publication)
      assert {:public, %DateTime{}} = before

      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      assert reach_of(publication) == before

      {:ok, _} = Moderation.restore(identity, publication.id, %{})
      assert reach_of(publication) == before
    end

    test "a signed-in row stays signed-in through team withdraw and restore",
         %{identity: identity, publication: publication} do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )

      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      assert reach_of(publication) == {:signed_in, nil}

      {:ok, _} = Moderation.restore(identity, publication.id, %{})
      assert reach_of(publication) == {:signed_in, nil}
    end
  end

  describe "restore/3" do
    setup %{identity: identity, publication: publication} do
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      :ok
    end

    test "prior published returns the publication exactly as it was", ctx do
      %{identity: identity, publication: publication} = ctx
      before = Repo.get!(Publication, publication.id)

      assert {:ok,
              %{
                publication: %{state: :published},
                outcome: :changed,
                prior_state: :withdrawn_by_team,
                record_id: record_id
              }} = Moderation.restore(identity, publication.id, %{"reason" => "mistake"})

      after_restore = Repo.get!(Publication, publication.id)
      assert after_restore.status == :published
      assert is_nil(after_restore.withdrawn_at)
      assert is_nil(after_restore.team_prior_status)

      for field <- [
            :id,
            :title,
            :description,
            :level,
            :topics,
            :content,
            :published_at,
            :source_plan_id,
            :user_id
          ] do
        assert Map.fetch!(after_restore, field) == Map.fetch!(before, field), "#{field} changed"
      end

      assert [_withdraw, restore] = records()

      assert %{
               id: ^record_id,
               action: :restore,
               outcome: :changed,
               prior_state: :withdrawn_by_team,
               resulting_state: :published,
               reason: "mistake"
             } = restore
    end

    test "prior withdrawn_by_author returns to withdrawn_by_author" do
      scope = scope_fixture(user_fixture())
      {identity, _} = team_identity_fixture()
      publication = publication_fixture(scope)
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      withdrawn_at = Repo.get!(Publication, publication.id).withdrawn_at

      assert {:ok, %{publication: %{state: :withdrawn_by_author}, outcome: :changed}} =
               Moderation.restore(identity, publication.id, %{})

      reloaded = Repo.get!(Publication, publication.id)
      assert reloaded.status == :withdrawn_by_author
      assert reloaded.withdrawn_at == withdrawn_at
      assert is_nil(reloaded.team_prior_status)

      assert %{prior_state: :withdrawn_by_team, resulting_state: :withdrawn_by_author} =
               List.last(records())
    end

    test "a deleted source plan restores to withdrawn_by_author keeping the content", ctx do
      %{identity: identity, scope: scope, publication: publication} = ctx
      before = Repo.get!(Publication, publication.id)

      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), publication.source_plan_id)

      assert {:ok, %{publication: %{state: :withdrawn_by_author}, outcome: :changed}} =
               Moderation.restore(identity, publication.id, %{})

      reloaded = Repo.get!(Publication, publication.id)
      assert reloaded.status == :withdrawn_by_author
      assert reloaded.content == before.content
      assert reloaded.title == before.title

      assert %{prior_state: :withdrawn_by_team, resulting_state: :withdrawn_by_author} =
               List.last(records())
    end

    test "any other state is no_change with one record", ctx do
      %{identity: identity, publication: publication} = ctx
      {:ok, _} = Moderation.restore(identity, publication.id, %{})
      count = length(records())

      assert {:ok,
              %{outcome: :no_change, prior_state: :published, publication: %{state: :published}}} =
               Moderation.restore(identity, publication.id, %{})

      assert length(records()) == count + 1

      assert %{outcome: :no_change, prior_state: :published, resulting_state: :published} =
               List.last(records())
    end

    test "withdrawn_by_author is no_change", %{identity: identity} do
      scope = scope_fixture(user_fixture())
      publication = publication_fixture(scope)
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)

      assert {:ok, %{outcome: :no_change, publication: %{state: :withdrawn_by_author}}} =
               Moderation.restore(identity, publication.id, %{})

      assert status(publication) == :withdrawn_by_author
    end

    test "is not subject to the publication limit and emits no usage event", ctx do
      %{identity: identity, publication: publication} = ctx
      usage_before = Repo.aggregate(Fretmonk.Metrics.UsageEvent, :count)

      assert {:ok, %{outcome: :changed}} = Moderation.restore(identity, publication.id, %{})
      assert Repo.aggregate(Fretmonk.Metrics.UsageEvent, :count) == usage_before
    end

    test "an unknown id is refused and recorded", %{identity: identity} do
      assert {:error, :publication_not_found} =
               Moderation.restore(identity, Ecto.UUID.generate(), %{})

      assert %{refusal: :publication_not_found, action: :restore, outcome: :refused} =
               List.last(records())
    end

    test "an over-long reason is refused and changes nothing", ctx do
      %{identity: identity, publication: publication} = ctx

      assert {:error, {:invalid_input, [%{code: "reason_too_long"}]}} =
               Moderation.restore(identity, publication.id, %{
                 "reason" => String.duplicate("a", 501)
               })

      assert status(publication) == :withdrawn_by_team
      assert %{refusal: :invalid_input, outcome: :refused} = List.last(records())
    end
  end

  describe "read_reports/2" do
    test "writes one no_change record in every publication state", ctx do
      %{identity: identity, scope: scope, publication: publication} = ctx

      assert {:ok, %{reports: [], record_id: first}} =
               Moderation.read_reports(identity, publication.id)

      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      assert {:ok, %{record_id: second}} = Moderation.read_reports(identity, publication.id)
      {:ok, _} = Moderation.restore(identity, publication.id, %{})
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)
      assert {:ok, %{record_id: third}} = Moderation.read_reports(identity, publication.id)

      reads = Enum.filter(records(), &(&1.action == :read_reports))
      assert Enum.map(reads, & &1.id) == [first, second, third]

      assert Enum.all?(
               reads,
               &(&1.outcome == :no_change and &1.prior_state == &1.resulting_state)
             )

      assert Enum.map(reads, & &1.resulting_state) ==
               [:published, :withdrawn_by_team, :withdrawn_by_author]
    end

    test "an unknown publication is recorded as publication_not_found", %{identity: identity} do
      id = Ecto.UUID.generate()
      assert {:error, :publication_not_found} = Moderation.read_reports(identity, id)

      assert [
               %{
                 action: :read_reports,
                 outcome: :refused,
                 refusal: :publication_not_found,
                 publication_id: ^id
               }
             ] =
               records()
    end
  end

  describe "list_records/2" do
    test "newest first with a cursor over pages of 100", %{identity: identity} do
      for _ <- 1..105, do: Moderation.withdraw(identity, Ecto.UUID.generate(), %{})

      assert {:ok, %{records: first, next_cursor: cursor}} =
               Moderation.list_records(identity, %{})

      assert length(first) == 100
      assert Enum.map(first, & &1.id) == first |> Enum.map(& &1.id) |> Enum.sort(:desc)
      assert is_binary(cursor)

      assert {:ok, %{records: second, next_cursor: nil}} =
               Moderation.list_records(identity, %{"cursor" => cursor})

      assert length(second) == 5
      assert hd(second).id < List.last(first).id
      assert Enum.uniq(Enum.map(first ++ second, & &1.id)) |> length() == 105
    end

    test "filters by publication and keeps records of revoked identities", %{
      identity: identity,
      publication: publication
    } do
      {:ok, _} = Moderation.withdraw(identity, publication.id, %{})
      other_publication = publication_fixture(scope_fixture(user_fixture()))
      {:ok, _} = Moderation.withdraw(identity, other_publication.id, %{})
      :ok = Fretmonk.Templates.revoke_identity(identity.id)
      {other, _} = team_identity_fixture()

      pid = publication.id

      assert {:ok, %{records: [%{publication_id: ^pid, identity_label: "Ana (moderation)"}]}} =
               Moderation.list_records(other, %{"publication_id" => pid})

      assert {:ok, %{records: all}} = Moderation.list_records(other, %{})
      assert length(all) == 2
    end

    test "invalid cursor and publication id are refused and recorded", %{identity: identity} do
      assert {:error, {:invalid_input, [%{code: "cursor_invalid", field: "cursor"}]}} =
               Moderation.list_records(identity, %{"cursor" => "!!"})

      assert {:error, {:invalid_input, [%{code: "publication_id_invalid"}]}} =
               Moderation.list_records(identity, %{"publication_id" => "nope"})

      assert {:error, {:invalid_input, [_, _]}} =
               Moderation.list_records(identity, %{"publication_id" => 1, "cursor" => "x"})

      assert [
               %{action: :read_records, outcome: :refused, refusal: :invalid_input},
               %{action: :read_records, outcome: :refused},
               %{action: :read_records, outcome: :refused}
             ] = records()
    end

    test "a successful read writes no record and the database refuses to store one", %{
      identity: identity
    } do
      assert {:ok, %{records: [], next_cursor: nil}} = Moderation.list_records(identity, %{})
      assert records() == []

      assert_raise Ecto.ConstraintError, ~r/moderation_records_read_records_unrecorded/, fn ->
        Repo.insert!(%Record{
          occurred_at: DateTime.utc_now(),
          team_identity_id: identity.id,
          identity_label: identity.label,
          action: :read_records,
          outcome: :no_change
        })
      end
    end
  end

  describe "immutability" do
    setup %{identity: identity, publication: publication} do
      {:ok, %{record_id: id}} =
        Moderation.withdraw(identity, publication.id, %{"reason" => "because"})

      %{record_id: id}
    end

    test "records cannot be deleted", %{record_id: id} do
      assert_raise Postgrex.Error, ~r/permanent/, fn ->
        Repo.delete_all(from(r in Record, where: r.id == ^id))
      end

      assert_raise Postgrex.Error, ~r/permanent/, fn ->
        Repo.delete_all(Record)
      end
    end

    test "only the reason can be cleared", %{record_id: id} do
      query = from(r in Record, where: r.id == ^id)

      assert_raise Postgrex.Error, fn ->
        Repo.update_all(query, set: [outcome: :no_change])
      end
    end

    test "clearing the reason succeeds; setting another reason does not", %{record_id: id} do
      query = from(r in Record, where: r.id == ^id)

      assert_raise Postgrex.Error, fn -> Repo.update_all(query, set: [reason: "other"]) end

      assert {1, _} = Repo.update_all(query, set: [reason: nil])
      assert %{reason: nil} = Repo.get!(Record, id)
    end

    test "a record holds no credential, body or user content columns" do
      columns = Record.__schema__(:fields) |> Enum.map(&Atom.to_string/1)

      assert Enum.sort(columns) ==
               Enum.sort(~w(id occurred_at team_identity_id identity_label action outcome
                            refusal publication_id prior_state resulting_state reason))
    end
  end

  describe "concurrency (FR-018)" do
    # Sandbox.allow shares the test's connection, so these check ordering and outcomes of the
    # interleaved operations, not lock timing.
    defp in_task(fun) do
      parent = self()

      Task.async(fn ->
        Sandbox.allow(Repo, parent, self())
        fun.()
      end)
    end

    defp assert_team_withdrawn(publication, identity_id) do
      assert status(publication) == :withdrawn_by_team
      team_records = Enum.filter(records(), &(&1.team_identity_id == identity_id))
      assert [%{action: :withdraw, outcome: :changed}] = team_records
      assert records() == Enum.sort_by(records(), & &1.id)
    end

    test "against an author withdraw", %{
      identity: identity,
      scope: scope,
      publication: publication
    } do
      tasks = [
        in_task(fn -> Moderation.withdraw(identity, publication.id, %{}) end),
        in_task(fn ->
          Publications.withdraw(scope, Ecto.UUID.generate(), publication.source_plan_id)
        end)
      ]

      [{:ok, %{outcome: :changed}}, _] = Task.await_many(tasks)
      assert_team_withdrawn(publication, identity.id)
    end

    test "against an author update", %{identity: identity, scope: scope, publication: publication} do
      params = publish_params()
      {:ok, preview} = Publications.preview_update(scope, publication.source_plan_id, params)

      tasks = [
        in_task(fn -> Moderation.withdraw(identity, publication.id, %{}) end),
        in_task(fn ->
          Publications.update_publication(
            scope,
            Ecto.UUID.generate(),
            publication.source_plan_id,
            %{
              form: params,
              digest: preview.digest
            }
          )
        end)
      ]

      [{:ok, %{outcome: :changed}}, _] = Task.await_many(tasks)
      assert_team_withdrawn(publication, identity.id)
    end

    test "against an author publish", %{
      identity: identity,
      scope: scope,
      publication: publication
    } do
      params = publish_params()

      tasks = [
        in_task(fn -> Moderation.withdraw(identity, publication.id, %{}) end),
        in_task(fn ->
          Publications.publish(scope, Ecto.UUID.generate(), publication.source_plan_id, %{
            form: params,
            digest: "stale"
          })
        end)
      ]

      [{:ok, %{outcome: :changed}}, _] = Task.await_many(tasks)
      assert_team_withdrawn(publication, identity.id)
    end

    test "against a plan delete", %{identity: identity, scope: scope, publication: publication} do
      tasks = [
        in_task(fn -> Moderation.withdraw(identity, publication.id, %{}) end),
        in_task(fn ->
          Plans.delete_plan(scope, Ecto.UUID.generate(), publication.source_plan_id)
        end)
      ]

      [{:ok, %{outcome: :changed}}, _] = Task.await_many(tasks)
      assert_team_withdrawn(publication, identity.id)
    end

    test "against a gallery copy", %{identity: identity, publication: publication} do
      reader = scope_fixture(user_fixture())

      tasks = [
        in_task(fn -> Moderation.withdraw(identity, publication.id, %{}) end),
        in_task(fn -> Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id) end)
      ]

      [{:ok, %{outcome: :changed}}, copy] = Task.await_many(tasks)
      assert match?({:ok, _}, copy) or copy == {:error, :not_found}
      assert_team_withdrawn(publication, identity.id)
    end
  end
end
