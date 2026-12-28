defmodule Fretmonk.PublicationsTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Publications
  alias Fretmonk.Publications.Publication

  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]
  import Fretmonk.PublicationsFixtures

  setup do
    scope = scope_fixture()
    {:ok, scope: scope, plan: publishable_plan_fixture(scope)}
  end

  defp preview!(scope, plan, params \\ publish_params()) do
    {:ok, preview} = Publications.preview(scope, plan.id, params)
    preview
  end

  defp publish(scope, plan, params \\ publish_params(), opts \\ []) do
    request_id = Keyword.get_lazy(opts, :request_id, &Ecto.UUID.generate/0)
    digest = Keyword.get_lazy(opts, :digest, fn -> preview!(scope, plan, params).digest end)
    Publications.publish(scope, request_id, plan.id, %{form: params, digest: digest})
  end

  defp count_publications, do: Repo.aggregate(Publication, :count)

  describe "publish_state/2" do
    test "counts blocks and reports the live publication", %{scope: scope, plan: plan} do
      assert {:ok, %{block_count: 2, publication_id: nil}} =
               Publications.publish_state(scope, plan.id)

      publication = publication_fixture(scope, plan)

      assert {:ok, %{publication_id: id}} = Publications.publish_state(scope, plan.id)
      assert id == publication.id
    end

    test "an empty plan has no blocks", %{scope: scope} do
      empty = plan_fixture(scope, name: "Empty")
      assert {:ok, %{block_count: 0}} = Publications.publish_state(scope, empty.id)
    end

    test "foreign, missing and malformed ids are not found", %{plan: plan} do
      other = scope_fixture()
      assert Publications.publish_state(other, plan.id) == :not_found
      assert Publications.publish_state(other, Ecto.UUID.generate()) == :not_found
      assert Publications.publish_state(other, "nope") == :not_found
    end
  end

  describe "publish_state/2 changed?" do
    alias Fretmonk.Plans.Block

    defp unpublished_changes?(scope, plan) do
      {:ok, %{changed?: changed?}} = Publications.publish_state(scope, plan.id)
      changed?
    end

    defp touch_blocks(plan, set),
      do: Repo.update_all(from(b in Block, where: b.plan_id == ^plan.id), set: set)

    setup %{scope: scope, plan: plan}, do: %{publication: publication_fixture(scope, plan)}

    test "is false right after publishing", %{scope: scope, plan: plan} do
      assert {:ok, %{status: :published}} = Publications.publish_state(scope, plan.id)
      refute unpublished_changes?(scope, plan)
    end

    test "is true after a block, exercise or week change", %{scope: scope, plan: plan} do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      assert unpublished_changes?(scope, plan)
    end

    test "is true when a block's week content changes", %{scope: scope, plan: plan} do
      touch_blocks(plan, duration_minutes: 30)
      assert unpublished_changes?(scope, plan)
    end

    test "is true when a used exercise changes", %{scope: scope, plan: plan} do
      Repo.update_all(Fretmonk.Exercises.Exercise,
        set: [instructions: "Changed instructions"]
      )

      assert unpublished_changes?(scope, plan)
    end

    test "is not triggered by notes, plan name or active flag", %{scope: scope, plan: plan} do
      touch_blocks(plan, notes: "private note")

      Repo.update_all(from(p in Plan, where: p.id == ^plan.id),
        set: [name: "Renamed", active: true]
      )

      refute unpublished_changes?(scope, plan)
    end

    test "a build error counts as changed", %{scope: scope, plan: plan} do
      Repo.delete_all(from(b in Block, where: b.plan_id == ^plan.id))
      assert unpublished_changes?(scope, plan)
    end

    test "is false when not published", %{scope: scope, plan: plan, publication: publication} do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [status: :withdrawn_by_author, withdrawn_at: DateTime.utc_now()]
      )

      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:ok, %{status: :withdrawn_by_author, changed?: false}} =
               Publications.publish_state(scope, plan.id)
    end

    test "a foreign plan is not found", %{plan: plan} do
      assert Publications.publish_state(scope_fixture(), plan.id) == :not_found
    end
  end

  describe "marks/1" do
    test "reports every plan with a publication, in any state", %{scope: scope, plan: plan} do
      second = publishable_plan_fixture(scope)
      publication_fixture(scope, plan)
      withdrawn = publication_fixture(scope, second)

      Repo.update_all(from(p in Publication, where: p.id == ^withdrawn.id),
        set: [status: :withdrawn_by_author, withdrawn_at: DateTime.utc_now()]
      )

      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      plain = publishable_plan_fixture(scope)

      marks = Publications.marks(scope)
      assert marks[plan.id] == %{status: :published, changed?: true}
      assert marks[second.id] == %{status: :withdrawn_by_author, changed?: false}
      refute Map.has_key?(marks, plain.id)
    end

    test "ignores other users' publications", %{plan: plan} do
      other = scope_fixture()
      publication_fixture(other)
      assert Publications.marks(scope_fixture()) == %{}
      assert plan.id
    end

    test "uses a fixed number of queries", %{scope: scope} do
      count = fn ->
        ref = make_ref()
        me = self()

        handler = fn _, _, _, _ -> if self() == me, do: send(me, {ref, :query}) end
        :telemetry.attach(inspect(ref), [:fretmonk, :repo, :query], handler, nil)
        Publications.marks(scope)
        :telemetry.detach(inspect(ref))
        drain(ref, 0)
      end

      for _ <- 1..2, do: publication_fixture(scope)
      three = count.()
      for _ <- 1..2, do: publication_fixture(scope)
      assert count.() == three
    end

    defp drain(ref, n) do
      receive do
        {^ref, :query} -> drain(ref, n + 1)
      after
        0 -> n
      end
    end
  end

  describe "change_form/3" do
    test "prefills the title with the plan name", %{scope: scope, plan: plan} do
      assert {:ok, changeset} = Publications.change_form(scope, plan.id)
      assert get_field(changeset, :title) == plan.name
    end

    test "validates given params", %{scope: scope, plan: plan} do
      assert {:ok, changeset} =
               Publications.change_form(scope, plan.id, %{"title" => "", "level" => "x"})

      refute changeset.valid?
      assert Keyword.has_key?(changeset.errors, :title)
      assert Keyword.has_key?(changeset.errors, :level)
    end

    test "a foreign plan is not found", %{plan: plan} do
      assert Publications.change_form(scope_fixture(), plan.id) == :not_found
    end
  end

  describe "preview/3" do
    test "returns the detail, author and digest and writes nothing", %{scope: scope, plan: plan} do
      assert {:ok, %{form: form, detail: detail, digest: digest, author_name: author}} =
               Publications.preview(scope, plan.id, publish_params())

      assert form.title == "Week of scales"
      assert detail.study_days == 2
      assert detail.weekly_minutes > 0
      assert length(detail.blocks) == 2
      assert is_binary(author) and author != ""
      assert {:ok, _} = Base.decode64(digest)
      assert count_publications() == 0
    end

    test "invalid form values", %{scope: scope, plan: plan} do
      assert {:invalid, changeset} =
               Publications.preview(scope, plan.id, publish_params(%{"topics" => []}))

      assert Keyword.has_key?(changeset.errors, :topics)
    end

    test "an empty plan", %{scope: scope} do
      empty = plan_fixture(scope, name: "Empty")
      assert {:error, :no_blocks} = Publications.preview(scope, empty.id, publish_params())
    end

    test "invalid media names the exercise", %{scope: scope} do
      plan = plan_fixture(scope, name: "Media")
      exercise = exercise_fixture(scope, %{name: "Bad link"})
      block_fixture(scope, plan, exercise, %{day: 1})

      Repo.insert_all(Fretmonk.Exercises.AudioItem, [
        %{
          id: Ecto.UUID.generate(),
          exercise_id: exercise.id,
          position: 0,
          url: "https://bad_host.example/a.mp3",
          kind: :backing,
          loop: false,
          name: "x",
          inserted_at: DateTime.utc_now(),
          updated_at: DateTime.utc_now()
        }
      ])

      assert {:error, {:invalid_media, "Bad link"}} =
               Publications.preview(scope, plan.id, publish_params())
    end

    test "a foreign plan is not found", %{plan: plan} do
      assert {:error, :not_found} = Publications.preview(scope_fixture(), plan.id, %{})
    end

    test "an already published plan", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      id = publication.id

      assert {:error, {:already_published, ^id}} =
               Publications.preview(scope, plan.id, publish_params())
    end
  end

  describe "publish/4" do
    test "creates the publication with only the previewed content", %{scope: scope, plan: plan} do
      assert {:ok, %{publication: publication, duplicate: false}} = publish(scope, plan)

      assert publication.user_id == scope.user.id
      assert publication.source_plan_id == plan.id
      assert publication.title == "Week of scales"
      assert publication.study_days == 2
      assert publication.topics == ["scales"]
      assert count_publications() == 1
      assert %Plans.Change{action: "publish"} = Repo.get(Plans.Change, publication_request(scope))
    end

    test "a repeated request id returns the same publication", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      params = publish_params()
      digest = preview!(scope, plan).digest

      assert {:ok, %{publication: %{id: id}, duplicate: false}} =
               publish(scope, plan, params, request_id: request_id, digest: digest)

      assert {:ok, %{publication: %{id: ^id}, duplicate: true}} =
               publish(scope, plan, params, request_id: request_id, digest: digest)

      assert count_publications() == 1
    end

    test "a second confirmation with another request id is already published",
         %{scope: scope, plan: plan} do
      params = publish_params()
      digest = preview!(scope, plan).digest

      assert {:ok, %{publication: %{id: id}}} = publish(scope, plan, params, digest: digest)

      assert {:already_published, ^id} = publish(scope, plan, params, digest: digest)
      assert count_publications() == 1
    end

    test "a plan edited after the preview returns a fresh preview", %{scope: scope, plan: plan} do
      params = publish_params()
      stale = preview!(scope, plan).digest
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:changed, %{digest: fresh, detail: %{study_days: 3}}} =
               publish(scope, plan, params, digest: stale)

      assert fresh != stale
      assert count_publications() == 0
      assert {:ok, %{duplicate: false}} = publish(scope, plan, params, digest: fresh)
    end

    test "an exercise edited after the preview returns a fresh preview",
         %{scope: scope, plan: plan} do
      params = publish_params()
      stale = preview!(scope, plan).digest

      [exercise | _] =
        Repo.all(from(e in Fretmonk.Exercises.Exercise, where: e.user_id == ^scope.user.id))

      exercise
      |> Ecto.Changeset.change(instructions: "Changed")
      |> Repo.update!()

      assert {:changed, _} = publish(scope, plan, params, digest: stale)
      assert count_publications() == 0
    end

    test "form values differing from the preview are a change", %{scope: scope, plan: plan} do
      digest = preview!(scope, plan).digest

      assert {:changed, _} =
               publish(scope, plan, publish_params(%{"title" => "Other"}), digest: digest)
    end

    test "tampered level and topics are invalid", %{scope: scope, plan: plan} do
      digest = preview!(scope, plan).digest

      assert {:invalid, cs} =
               publish(scope, plan, publish_params(%{"level" => "guru"}), digest: digest)

      assert Keyword.has_key?(cs.errors, :level)

      assert {:invalid, cs} =
               publish(scope, plan, publish_params(%{"topics" => ["nope"]}), digest: digest)

      assert Keyword.has_key?(cs.errors, :topics)
      assert count_publications() == 0
    end

    test "an empty plan at confirm time", %{scope: scope} do
      empty = plan_fixture(scope, name: "Empty")

      assert {:error, :no_blocks} =
               publish(scope, empty, publish_params(), digest: Base.encode64("x"))

      assert count_publications() == 0
    end

    test "a foreign plan is not found and writes nothing", %{plan: plan} do
      other = scope_fixture()

      assert :not_found =
               Publications.publish(other, Ecto.UUID.generate(), plan.id, %{
                 form: publish_params(),
                 digest: "x"
               })

      assert count_publications() == 0
      refute Repo.exists?(from(c in Plans.Change, where: c.action == "publish"))
    end

    test "a request id used by another user is gone", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      assert {:ok, _} = publish(scope, plan, publish_params(), request_id: request_id)

      other = scope_fixture()
      other_plan = publishable_plan_fixture(other)
      digest = preview!(other, other_plan).digest

      assert :gone =
               Publications.publish(other, request_id, other_plan.id, %{
                 form: publish_params(),
                 digest: digest
               })
    end

    test "a malformed request id is invalid", %{scope: scope, plan: plan} do
      assert {:invalid, %{request_id: _}} =
               publish(scope, plan, publish_params(), request_id: "nope")
    end

    test "the snapshot survives edits and deletion of the plan", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      before = publication.content

      block_fixture(scope, plan, exercise_fixture(scope), %{day: 5})
      assert Repo.get!(Publication, publication.id).content == before

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)
      kept = Repo.get!(Publication, publication.id)
      assert kept.content == before
      assert kept.status == :withdrawn_by_author
      assert kept.source_plan_id == nil
    end

    test "a publication keeps the tablatures as published after the exercise is edited",
         %{scope: scope} do
      {:ok, exercise, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            [
              tablatures: [
                %{"label" => "Position 5", "tempo_hint" => 90, "notes" => [[1, 5, 7, nil]]},
                %{"label" => "Legato"},
                %{"label" => "Alternate", "notes" => [[2, 1, 3, "h"]]}
              ]
            ],
            %{name: "Variations"}
          )
        )

      plan = plan_fixture(scope, name: "With variations")
      block_fixture(scope, plan, exercise, %{day: 1})
      publication = publication_fixture(scope, plan)

      assert [
               %{"label" => "Position 5", "tempo_hint" => 90, "notes" => [_]},
               %{"label" => "Legato", "tempo_hint" => nil, "notes" => []},
               %{"label" => "Alternate", "notes" => [%{"technique" => "h"}]}
             ] = hd(publication.content["exercises"])["tablatures"]

      before = publication.content

      assert {:ok, _, _} =
               Fretmonk.Exercises.update_exercise(
                 scope,
                 exercise.id,
                 exercise.lock_version,
                 exercise_attrs_with_tablature([tablatures: [%{"label" => "Only edited"}]], %{
                   name: "Variations"
                 })
               )

      assert Repo.get!(Publication, publication.id).content == before
    end

    test "never copies notes, ids or the email", %{scope: scope} do
      plan = plan_fixture(scope, name: "Private")
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 1, notes: "my secret notes"})
      publication = publication_fixture(scope, plan)

      encoded = Jason.encode!(publication.content)
      refute encoded =~ "my secret notes"
      refute encoded =~ scope.user.email
      refute encoded =~ scope.user.id
      refute encoded =~ plan.id
    end
  end

  describe "publish/4 rate limit" do
    defp age_ledger(scope, seconds) do
      Repo.update_all(
        from(c in Plans.Change, where: c.user_id == ^scope.user.id and c.action == "publish"),
        set: [inserted_at: DateTime.add(DateTime.utc_now(), -seconds, :second)]
      )
    end

    test "five succeed and the sixth is refused with the wait in hours", %{
      scope: scope,
      plan: plan
    } do
      for _ <- 1..5, do: publication_fixture(scope)
      age_ledger(scope, 3600)

      assert {:rate_limited, {:hours, 23}} = publish(scope, plan)
      assert count_publications() == 5
    end

    test "the wait is in minutes under an hour and rounds up", %{scope: scope, plan: plan} do
      for _ <- 1..5, do: publication_fixture(scope)
      age_ledger(scope, 86_400 - 90)

      assert {:rate_limited, {:minutes, 2}} = publish(scope, plan)
    end

    test "refused attempts do not count and nothing is written", %{scope: scope, plan: plan} do
      for _ <- 1..5, do: publication_fixture(scope)
      ledger = Repo.aggregate(Plans.Change, :count)

      assert {:rate_limited, _} = publish(scope, plan)
      assert {:rate_limited, _} = publish(scope, plan)
      assert Repo.aggregate(Plans.Change, :count) == ledger
      assert count_publications() == 5

      age_ledger(scope, 86_400 + 60)
      assert {:ok, %{duplicate: false}} = publish(scope, plan)
    end

    test "other users are not limited", %{scope: scope} do
      for _ <- 1..5, do: publication_fixture(scope)
      other = scope_fixture()
      assert {:ok, _} = publish(other, publishable_plan_fixture(other))
    end

    test "a repeated request id of a successful publish is not rate limited", %{scope: scope} do
      request_id = Ecto.UUID.generate()
      first = publishable_plan_fixture(scope)
      params = publish_params()
      digest = preview!(scope, first).digest

      assert {:ok, %{duplicate: false}} =
               publish(scope, first, params, request_id: request_id, digest: digest)

      for _ <- 1..4, do: publication_fixture(scope)

      assert {:ok, %{duplicate: true}} =
               publish(scope, first, params, request_id: request_id, digest: digest)
    end
  end

  describe "preview_update/3 and update_publication/4" do
    setup %{scope: scope, plan: plan}, do: %{publication: publication_fixture(scope, plan)}

    defp update_params(overrides \\ %{}),
      do: publish_params(Map.merge(%{"title" => "Updated week"}, overrides))

    defp update_pub(scope, plan, params \\ update_params(), opts \\ []) do
      request_id = Keyword.get_lazy(opts, :request_id, &Ecto.UUID.generate/0)

      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, params)
      digest = Keyword.get(opts, :digest, digest)
      Publications.update_publication(scope, request_id, plan.id, %{form: params, digest: digest})
    end

    defp withdraw_row(publication, status \\ :withdrawn_by_author) do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: status,
          withdrawn_at: DateTime.utc_now(),
          team_prior_status: if(status == :withdrawn_by_team, do: :published)
        ]
      )
    end

    test "preview_update writes nothing and matches the publish preview shape",
         %{scope: scope, plan: plan, publication: publication} do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:ok, %{form: %{title: "Updated week"}, detail: %{study_days: 3}, digest: digest}} =
               Publications.preview_update(scope, plan.id, update_params())

      assert is_binary(digest)
      assert Repo.get!(Publication, publication.id).study_days == 2
    end

    test "replaces content and form values and keeps published_at",
         %{scope: scope, plan: plan, publication: publication} do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:ok, %{publication: updated, unchanged?: false, duplicate: false}} =
               update_pub(
                 scope,
                 plan,
                 update_params(%{"level" => "advanced", "topics" => ["scales"]})
               )

      assert updated.id == publication.id
      assert updated.title == "Updated week"
      assert updated.level == "advanced"
      assert updated.study_days == 3
      assert updated.published_at == publication.published_at
      assert DateTime.compare(updated.updated_at, publication.updated_at) in [:gt, :eq]
      assert Repo.get!(Publication, publication.id).content == updated.content
      assert unpublished_changes?(scope, plan) == false
      assert count_publications() == 1

      assert %Plans.Change{action: "update_publication"} =
               Repo.one!(
                 from(c in Plans.Change,
                   where: c.user_id == ^scope.user.id and c.action == "update_publication"
                 )
               )
    end

    test "an update with nothing new is flagged unchanged and not written",
         %{scope: scope, plan: plan, publication: publication} do
      assert {:ok, %{unchanged?: true, publication: same}} =
               update_pub(scope, plan, publish_params())

      assert same.updated_at == publication.updated_at
      assert Repo.get!(Publication, publication.id).updated_at == publication.updated_at
    end

    test "is not counted toward the publish limit", %{scope: scope, plan: plan} do
      for _ <- 1..3, do: publication_fixture(scope)

      for n <- 1..3,
          do: assert({:ok, _} = update_pub(scope, plan, update_params(%{"title" => "T#{n}"})))

      assert {:ok, _} = publish(scope, publishable_plan_fixture(scope))
    end

    test "a plan edited after the preview returns a fresh preview", %{scope: scope, plan: plan} do
      params = update_params()
      {:ok, %{digest: stale}} = Publications.preview_update(scope, plan.id, params)
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:changed, %{digest: fresh, detail: %{study_days: 3}}} =
               update_pub(scope, plan, params, digest: stale)

      assert fresh != stale

      assert {:ok, %{publication: %{study_days: 3}}} =
               update_pub(scope, plan, params, digest: fresh)
    end

    test "invalid form values are refused with the changeset", %{scope: scope, plan: plan} do
      assert {:invalid, changeset} =
               Publications.preview_update(scope, plan.id, update_params(%{"title" => ""}))

      assert Keyword.has_key?(changeset.errors, :title)

      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, update_params())

      assert {:invalid, changeset} =
               Publications.update_publication(scope, Ecto.UUID.generate(), plan.id, %{
                 form: update_params(%{"topics" => []}),
                 digest: digest
               })

      assert Keyword.has_key?(changeset.errors, :topics)
    end

    test "a plan emptied of blocks is refused", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, update_params())
      Repo.delete_all(from(b in Plans.Block, where: b.plan_id == ^plan.id))

      assert {:error, :no_blocks} = Publications.preview_update(scope, plan.id, update_params())

      assert {:error, :no_blocks} =
               Publications.update_publication(scope, Ecto.UUID.generate(), plan.id, %{
                 form: update_params(),
                 digest: digest
               })

      assert Repo.get!(Publication, publication.id).study_days == 2
    end

    test "an exercise with invalid media names the exercise", %{scope: scope, plan: plan} do
      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, update_params())
      exercise = exercise_fixture(scope, %{name: "Bad link"})
      block_fixture(scope, plan, exercise, %{day: 4})

      Repo.insert_all(Fretmonk.Exercises.AudioItem, [
        %{
          id: Ecto.UUID.generate(),
          exercise_id: exercise.id,
          position: 0,
          url: "https://bad_host.example/a.mp3",
          kind: :backing,
          loop: false,
          name: "x",
          inserted_at: DateTime.utc_now(),
          updated_at: DateTime.utc_now()
        }
      ])

      assert {:error, {:invalid_media, "Bad link"}} =
               Publications.preview_update(scope, plan.id, update_params())

      assert {:error, {:invalid_media, "Bad link"}} =
               Publications.update_publication(scope, Ecto.UUID.generate(), plan.id, %{
                 form: update_params(),
                 digest: digest
               })
    end

    test "withdrawn states are not published", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, update_params())
      withdraw_row(publication)

      assert {:error, {:not_published, :withdrawn_by_author}} =
               Publications.preview_update(scope, plan.id, update_params())

      assert {:not_published, :withdrawn_by_author} =
               Publications.update_publication(scope, Ecto.UUID.generate(), plan.id, %{
                 form: update_params(),
                 digest: digest
               })

      withdraw_row(publication, :withdrawn_by_team)

      assert {:error, {:not_published, :withdrawn_by_team}} =
               Publications.preview_update(scope, plan.id, update_params())

      assert Repo.get!(Publication, publication.id).title == publication.title
    end

    test "a plan without a publication and foreign plans are not found", %{
      scope: scope,
      plan: plan
    } do
      other_plan = publishable_plan_fixture(scope)

      assert {:error, :not_found} =
               Publications.preview_update(scope, other_plan.id, update_params())

      stranger = scope_fixture()

      assert {:error, :not_found} =
               Publications.preview_update(stranger, plan.id, update_params())

      assert :not_found =
               Publications.update_publication(stranger, Ecto.UUID.generate(), plan.id, %{
                 form: update_params(),
                 digest: ""
               })

      assert :not_found =
               Publications.update_publication(scope, Ecto.UUID.generate(), "nope", %{
                 form: update_params(),
                 digest: ""
               })
    end

    test "a replayed request id updates once", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      request_id = Ecto.UUID.generate()
      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, update_params())

      assert {:ok, %{duplicate: false, publication: %{id: id}}} =
               update_pub(scope, plan, update_params(), request_id: request_id, digest: digest)

      assert id == publication.id

      assert {:ok, %{duplicate: true, publication: %{id: ^id}, unchanged?: false}} =
               update_pub(scope, plan, update_params(), request_id: request_id, digest: digest)

      assert Repo.aggregate(
               from(c in Plans.Change, where: c.action == "update_publication"),
               :count
             ) == 1
    end

    test "concurrent confirmations of one request id update once", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      params = update_params()
      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, params)
      parent = self()

      results =
        for _ <- 1..2 do
          Task.async(fn ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())

            Publications.update_publication(scope, request_id, plan.id, %{
              form: params,
              digest: digest
            })
          end)
        end
        |> Task.await_many()

      assert [{:ok, _}, {:ok, _}] = results
      assert Enum.count(results, fn {:ok, r} -> r.duplicate end) == 1
    end

    test "other users' copies are untouched", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      reader = scope_fixture()

      assert {:ok, %{plan: copy}} =
               Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id, [])

      before = Repo.get!(Plan, copy.id)
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})
      assert {:ok, %{unchanged?: false}} = update_pub(scope, plan)

      assert Repo.get!(Plan, copy.id).updated_at == before.updated_at
      assert Repo.aggregate(from(b in Plans.Block, where: b.plan_id == ^copy.id), :count) == 2
    end
  end

  describe "change_form/3 prefill" do
    test "uses the publication's values once the plan has one", %{scope: scope, plan: plan} do
      publication_fixture(scope, plan, %{"title" => "Mine", "level" => "advanced"})

      assert {:ok, changeset} = Publications.change_form(scope, plan.id)
      assert get_field(changeset, :title) == "Mine"
      assert get_field(changeset, :description) == "Four days of scale work."
      assert get_field(changeset, :level) == "advanced"
      assert get_field(changeset, :topics) == ["scales"]
    end
  end

  defp publication_request(scope) do
    Repo.one!(
      from(c in Plans.Change,
        where: c.user_id == ^scope.user.id and c.action == "publish",
        select: c.id
      )
    )
  end

  describe "erase_for_user!/1" do
    test "removes only the user's publications", %{scope: scope, plan: plan} do
      mine = publication_fixture(scope, plan)
      other = publication_fixture(scope_fixture())

      assert Publications.erase_for_user!(scope.user.id) == 1
      refute Repo.get(Publication, mine.id)
      assert Repo.get(Publication, other.id)
      assert Publications.erase_for_user!(scope.user.id) == 0
    end
  end

  describe "withdraw/3" do
    setup %{scope: scope, plan: plan}, do: %{publication: publication_fixture(scope, plan)}

    defp withdraw(scope, plan, request_id \\ Ecto.UUID.generate()),
      do: Publications.withdraw(scope, request_id, plan.id)

    test "withdraws, keeps the content and stamps withdrawn_at", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      assert {:ok, %{publication_id: id, already_withdrawn?: false, duplicate: false}} =
               withdraw(scope, plan)

      assert id == publication.id
      row = Repo.get!(Publication, id)
      assert row.status == :withdrawn_by_author
      assert row.withdrawn_at
      assert row.content == publication.content
      assert row.title == publication.title
    end

    test "withdrawing again is harmless and writes nothing", %{scope: scope, plan: plan} do
      {:ok, _} = withdraw(scope, plan)
      before = Repo.one(Publication)

      assert {:ok, %{already_withdrawn?: true, duplicate: false}} = withdraw(scope, plan)
      assert Repo.one(Publication) == before
    end

    test "withdrawn by the team, no publication and foreign plans are not found", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      assert withdraw(scope_fixture(), plan) == :not_found
      assert Publications.withdraw(scope, Ecto.UUID.generate(), "nope") == :not_found

      unpublished = publishable_plan_fixture(scope)
      assert withdraw(scope, unpublished) == :not_found

      withdraw_row(publication, :withdrawn_by_team)
      assert withdraw(scope, plan) == :not_found
      assert Repo.get!(Publication, publication.id).status == :withdrawn_by_team
    end

    test "a replayed request id answers with the first outcome", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      assert {:ok, %{duplicate: false}} = withdraw(scope, plan, request_id)

      assert {:ok, %{duplicate: true, already_withdrawn?: false}} =
               withdraw(scope, plan, request_id)

      assert Repo.aggregate(
               from(c in Plans.Change, where: c.action == "withdraw_publication"),
               :count
             ) == 1
    end

    test "a request id of another action is gone", %{scope: scope, plan: plan} do
      {:ok, _} =
        Publications.update_publication(scope, request = Ecto.UUID.generate(), plan.id, %{
          form: publish_params(),
          digest: elem(Publications.preview_update(scope, plan.id, publish_params()), 1).digest
        })

      assert withdraw(scope, plan, request) == :gone
    end

    test "copies other people made are untouched", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      reader = scope_fixture()

      assert {:ok, %{plan: copy}} =
               Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id, [])

      before = Repo.get!(Plan, copy.id)
      {:ok, _} = withdraw(scope, plan)

      assert Repo.get!(Plan, copy.id) == before
      assert Repo.aggregate(from(b in Plans.Block, where: b.plan_id == ^copy.id), :count) == 2
    end

    test "concurrent withdrawals of one request id withdraw once", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      parent = self()

      results =
        for _ <- 1..2 do
          Task.async(fn ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
            Publications.withdraw(scope, request_id, plan.id)
          end)
        end
        |> Task.await_many()

      assert [{:ok, _}, {:ok, _}] = results
      assert Enum.count(results, fn {:ok, r} -> r.duplicate end) == 1
    end

    test "withdraw against a concurrent copy leaves the copy complete", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      reader = scope_fixture()
      parent = self()

      tasks = [
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
          Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id, [])
        end),
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
          Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
        end)
      ]

      [copy_result, withdraw_result] = Task.await_many(tasks)
      assert {:ok, _} = withdraw_result

      case copy_result do
        {:ok, %{plan: copy}} ->
          assert Repo.aggregate(from(b in Plans.Block, where: b.plan_id == ^copy.id), :count) == 2

        {:error, :not_found} ->
          assert Repo.aggregate(from(p in Plan, where: p.user_id == ^reader.user.id), :count) == 0
      end
    end

    test "update against a concurrent withdraw ends in one consistent state", %{
      scope: scope,
      plan: plan
    } do
      params = update_params()
      {:ok, %{digest: digest}} = Publications.preview_update(scope, plan.id, params)
      parent = self()

      tasks = [
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())

          Publications.update_publication(scope, Ecto.UUID.generate(), plan.id, %{
            form: params,
            digest: digest
          })
        end),
        Task.async(fn ->
          Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
          Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
        end)
      ]

      [update_result, withdraw_result] = Task.await_many(tasks)
      assert {:ok, _} = withdraw_result
      assert match?({:ok, _}, update_result) or match?({:not_published, _}, update_result)
      assert Repo.one(Publication).status == :withdrawn_by_author
    end
  end

  describe "republishing a withdrawn publication" do
    setup %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
      %{publication: publication}
    end

    test "returns the same row to published with a new published_at", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      params = publish_params(%{"title" => "Back again"})

      assert {:ok, %{publication: %{id: id}, duplicate: false}} = publish(scope, plan, params)

      assert id == publication.id
      assert count_publications() == 1
      row = Repo.get!(Publication, id)
      assert row.status == :published
      assert row.withdrawn_at == nil
      assert row.title == "Back again"
      assert DateTime.compare(row.published_at, publication.published_at) == :gt
    end

    test "a replayed request id answers with the same publication", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      digest = preview!(scope, plan).digest

      assert {:ok, %{publication: %{id: id}, duplicate: false}} =
               publish(scope, plan, publish_params(), request_id: request_id, digest: digest)

      assert {:ok, %{publication: %{id: ^id}, duplicate: true}} =
               publish(scope, plan, publish_params(), request_id: request_id, digest: digest)
    end

    test "counts toward the limit of five per 24 hours", %{scope: scope, plan: plan} do
      for _ <- 1..3, do: publication_fixture(scope)
      assert {:ok, _} = publish(scope, plan)

      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
      assert {:rate_limited, _} = publish(scope, plan)
      assert Repo.get_by!(Publication, source_plan_id: plan.id).status == :withdrawn_by_author
    end

    test "preview is allowed and prefilled", %{scope: scope, plan: plan} do
      assert {:ok, %{form: %{title: "Week of scales"}}} =
               Publications.preview(scope, plan.id, publish_params())

      assert {:ok, changeset} = Publications.change_form(scope, plan.id)
      assert Ecto.Changeset.get_field(changeset, :title) == "Week of scales"
    end

    test "invalid form values are refused and nothing changes", %{scope: scope, plan: plan} do
      digest = preview!(scope, plan).digest

      assert {:invalid, _} =
               Publications.publish(scope, Ecto.UUID.generate(), plan.id, %{
                 form: publish_params(%{"title" => ""}),
                 digest: digest
               })

      assert Repo.one(Publication).status == :withdrawn_by_author
    end

    test "a stale digest is answered with the refreshed preview", %{scope: scope, plan: plan} do
      digest = preview!(scope, plan).digest
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:changed, %{digest: fresh}} = publish(scope, plan, publish_params(), digest: digest)
      assert fresh != digest
      assert Repo.one(Publication).status == :withdrawn_by_author
    end

    test "withdrawn by the team cannot be published again", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      withdraw_row(publication, :withdrawn_by_team)

      assert {:error, :withdrawn_by_team} = Publications.preview(scope, plan.id, publish_params())

      assert {:error, :withdrawn_by_team} =
               Publications.publish(scope, Ecto.UUID.generate(), plan.id, %{
                 form: publish_params(),
                 digest: "x"
               })

      assert Repo.one(Publication).status == :withdrawn_by_team
    end
  end

  describe "a publication withdrawn by the team" do
    alias Fretmonk.Plans.Block

    setup %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)

      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [
          status: :withdrawn_by_team,
          team_prior_status: :published,
          withdrawn_at: DateTime.utc_now()
        ]
      )

      %{publication: publication}
    end

    defp team_row(publication), do: Repo.get!(Publication, publication.id)

    defp change_block(scope, plan),
      do: block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

    test "is blocked while the content equals the snapshot", %{scope: scope, plan: plan} do
      assert {:ok, %{status: :withdrawn_by_team, changed?: false}} =
               Publications.publish_state(scope, plan.id)

      assert %{status: :withdrawn_by_team, changed?: false} = Publications.marks(scope)[plan.id]
    end

    test "note, plan name, active-plan and tempo changes do not lift the block", %{
      scope: scope,
      plan: plan
    } do
      Repo.update_all(from(b in Block, where: b.plan_id == ^plan.id), set: [notes: "private"])

      Repo.update_all(from(p in Plan, where: p.id == ^plan.id),
        set: [name: "Renamed", active: true]
      )

      assert {:ok, %{changed?: false}} = Publications.publish_state(scope, plan.id)
    end

    test "a block change lifts the block", %{scope: scope, plan: plan} do
      change_block(scope, plan)
      assert {:ok, %{changed?: true}} = Publications.publish_state(scope, plan.id)
      assert %{changed?: true} = Publications.marks(scope)[plan.id]
    end

    test "a change to a used exercise lifts the block", %{scope: scope, plan: plan} do
      Repo.update_all(Fretmonk.Exercises.Exercise, set: [instructions: "Changed instructions"])
      assert {:ok, %{changed?: true}} = Publications.publish_state(scope, plan.id)
    end

    test "preview and publish refuse and write nothing on equal content", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      before = team_row(publication)

      assert {:error, :withdrawn_by_team} = Publications.preview(scope, plan.id, publish_params())

      assert {:error, :withdrawn_by_team} =
               Publications.publish(scope, Ecto.UUID.generate(), plan.id, %{
                 form: publish_params(),
                 digest: "x"
               })

      assert team_row(publication) == before
    end

    test "reverting between preview and confirm is refused under lock", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      block = change_block(scope, plan)
      digest = preview!(scope, plan).digest
      Repo.delete_all(from(b in Block, where: b.id == ^block.id))
      before = team_row(publication)

      assert {:error, :withdrawn_by_team} =
               Publications.publish(scope, Ecto.UUID.generate(), plan.id, %{
                 form: publish_params(),
                 digest: digest
               })

      assert team_row(publication) == before
    end

    test "update and withdraw find no publication", %{scope: scope, plan: plan} do
      change_block(scope, plan)

      assert {:not_published, :withdrawn_by_team} =
               Publications.update_publication(scope, Ecto.UUID.generate(), plan.id, %{
                 form: publish_params(),
                 digest: "x"
               })

      assert :not_found = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
    end

    test "publishing after a change keeps the id and clears the withdrawal", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      change_block(scope, plan)

      assert {:ok, %{publication: published}} = publish(scope, plan)
      assert published.id == publication.id

      row = team_row(publication)
      assert row.status == :published
      assert row.withdrawn_at == nil
      assert row.team_prior_status == nil
      assert DateTime.compare(row.published_at, publication.published_at) == :gt
      assert count_publications() == 1
    end

    test "the rate limit applies to the republish", %{scope: scope, plan: plan} do
      change_block(scope, plan)

      for _ <- 1..4, do: publication_fixture(scope)

      assert {:rate_limited, _} = publish(scope, plan)
    end

    test "deleting the plan keeps the withdrawal and nulls the source", %{
      scope: scope,
      plan: plan,
      publication: publication
    } do
      Repo.delete!(plan)
      row = team_row(publication)
      assert row.status == :withdrawn_by_team
      assert row.source_plan_id == nil
      _ = scope
    end
  end

  describe "reach" do
    defp narrow_to_signed_in(publication) do
      Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
        set: [reach: :signed_in, made_public_at: nil]
      )
    end

    test "a new publication is public with made_public_at set", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      row = Repo.get!(Publication, publication.id)

      assert row.reach == :public
      assert %DateTime{} = row.made_public_at
      assert {:ok, %{reach: :public}} = Publications.publish_state(scope, plan.id)
    end

    test "publish_state reports no reach before publishing", %{scope: scope, plan: plan} do
      assert {:ok, %{reach: nil}} = Publications.publish_state(scope, plan.id)
    end

    test "republishing a withdrawn signed-in row makes it public", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
      assert %{reach: :signed_in, made_public_at: nil} = Repo.get!(Publication, publication.id)
      assert {:ok, %{reach: :signed_in}} = Publications.publish_state(scope, plan.id)

      assert {:ok, _} = publish(scope, plan)

      row = Repo.get!(Publication, publication.id)
      assert row.reach == :public
      assert %DateTime{} = row.made_public_at
    end

    test "republishing a public row keeps its made_public_at", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      before = Repo.get!(Publication, publication.id)
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)

      assert {:ok, _} = publish(scope, plan)

      row = Repo.get!(Publication, publication.id)
      assert row.reach == :public
      assert row.made_public_at == before.made_public_at
    end

    test "updating a signed-in row makes it public in the same transaction",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)

      assert {:ok, %{publication: %{reach: :public}}} =
               update_pub(scope, plan, update_params(%{"level" => "advanced"}))

      row = Repo.get!(Publication, publication.id)
      assert row.reach == :public
      assert row.title == "Updated week"
      assert %DateTime{} = row.made_public_at
    end

    test "an update that changes nothing in the snapshot still makes a signed-in row public",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)
      params = publish_params()

      assert {:ok, %{unchanged?: true}} = update_pub(scope, plan, params)
      assert %{reach: :public} = Repo.get!(Publication, publication.id)
    end

    test "a refused update changes neither the content nor the reach",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)
      before = Repo.get!(Publication, publication.id)

      assert {:changed, _preview} = update_pub(scope, plan, update_params(), digest: "AAAA")

      row = Repo.get!(Publication, publication.id)
      assert row.reach == :signed_in
      assert row.made_public_at == nil
      assert row.title == before.title
    end

    test "updating a public row keeps its made_public_at", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      before = Repo.get!(Publication, publication.id)

      assert {:ok, _} = update_pub(scope, plan, update_params())

      row = Repo.get!(Publication, publication.id)
      assert row.reach == :public
      assert row.made_public_at == before.made_public_at
    end

    test "author withdraw leaves reach and made_public_at unchanged", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      before = Repo.get!(Publication, publication.id)

      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)

      row = Repo.get!(Publication, publication.id)
      assert {row.reach, row.made_public_at} == {before.reach, before.made_public_at}
    end

    test "a signed-in row stays signed-in through withdraw", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)

      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)

      assert %{reach: :signed_in, made_public_at: nil} = Repo.get!(Publication, publication.id)
    end

    test "the database rejects an incoherent reach and made_public_at pair",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)

      assert_raise Postgrex.Error, ~r/publications_reach_agreement_coherent/, fn ->
        Repo.update_all(from(p in Publication, where: p.id == ^publication.id),
          set: [made_public_at: nil]
        )
      end
    end

    test "the database rejects an unknown reach", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)

      assert_raise Postgrex.Error, ~r/publications_reach_valid/, fn ->
        Repo.query!(
          "UPDATE publications SET reach = 'everyone', made_public_at = NULL WHERE id = $1",
          [
            Ecto.UUID.dump!(publication.id)
          ]
        )
      end
    end

    test "a pre-migration row reads signed-in with no made_public_at", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)

      assert %{reach: :signed_in, made_public_at: nil} = Repo.get!(Publication, publication.id)
    end

    test "make_public/3 widens a signed-in publication and stamps made_public_at",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)

      assert {:ok, %{publication_id: id, already_public?: false, duplicate: false}} =
               Publications.make_public(scope, Ecto.UUID.generate(), plan.id)

      assert id == publication.id
      row = Repo.get!(Publication, id)
      assert row.reach == :public
      assert %DateTime{} = row.made_public_at
      assert row.status == :published
      assert {:ok, %{reach: :public}} = Publications.publish_state(scope, plan.id)
    end

    test "make_public/3 on a public publication writes nothing", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      before = Repo.get!(Publication, publication.id)

      assert {:ok, %{already_public?: true, duplicate: false}} =
               Publications.make_public(scope, Ecto.UUID.generate(), plan.id)

      assert Repo.get!(Publication, publication.id) == before
    end

    test "make_public/3 is not found for foreign, unpublished, withdrawn and team-withdrawn",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)

      assert Publications.make_public(scope_fixture(), Ecto.UUID.generate(), plan.id) ==
               :not_found

      assert Publications.make_public(scope, Ecto.UUID.generate(), "nope") == :not_found

      unpublished = publishable_plan_fixture(scope)
      assert Publications.make_public(scope, Ecto.UUID.generate(), unpublished.id) == :not_found

      withdraw_row(publication, :withdrawn_by_team)
      assert Publications.make_public(scope, Ecto.UUID.generate(), plan.id) == :not_found

      withdraw_row(publication, :withdrawn_by_author)

      assert Publications.make_public(scope, Ecto.UUID.generate(), plan.id) == :not_found
      assert %{reach: :signed_in, made_public_at: nil} = Repo.get!(Publication, publication.id)
    end

    test "make_public/3 replays idempotently for the same request id",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)
      narrow_to_signed_in(publication)
      request_id = Ecto.UUID.generate()

      assert {:ok, %{duplicate: false, already_public?: false}} =
               Publications.make_public(scope, request_id, plan.id)

      stamped = Repo.get!(Publication, publication.id).made_public_at

      assert {:ok, %{duplicate: true, already_public?: false, publication_id: id}} =
               Publications.make_public(scope, request_id, plan.id)

      assert id == publication.id
      assert Repo.get!(Publication, publication.id).made_public_at == stamped
    end

    test "preview_update/3 reports makes_public? only for signed-in rows",
         %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)

      assert {:ok, %{makes_public?: false}} =
               Publications.preview_update(scope, plan.id, update_params())

      narrow_to_signed_in(publication)

      assert {:ok, %{makes_public?: true}} =
               Publications.preview_update(scope, plan.id, update_params())
    end

    test "no function narrows a public publication", %{scope: scope, plan: plan} do
      publication = publication_fixture(scope, plan)

      refute function_exported?(Publications, :make_signed_in, 3)
      refute function_exported?(Publication, :narrow_changeset, 2)
      assert {:ok, _} = update_pub(scope, plan, update_params())
      {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
      assert %{reach: :public} = Repo.get!(Publication, publication.id)
    end
  end

  describe "chords in the snapshot" do
    test "the key is emitted only when non-empty and the copy keeps the chords", %{
      scope: scope,
      plan: plan
    } do
      assert {:ok, %{publication: first}} = publish(scope, plan)
      refute Enum.any?(first.content["exercises"], &Map.has_key?(&1, "chords"))

      chorded = chorded_plan(scope)
      assert {:ok, %{publication: second}} = publish(scope, chorded)
      assert [%{"name" => "Am"}] = hd(second.content["exercises"])["chords"]

      reader = scope_fixture()
      {:ok, %{plan: _copy}} = Plans.copy_publication(reader, Ecto.UUID.generate(), second.id)

      copies =
        Repo.all(from e in Fretmonk.Exercises.Exercise, where: e.user_id == ^reader.user.id)

      assert Enum.any?(copies, &match?([%{"name" => "Am"}], &1.chords))
      assert Enum.any?(copies, &(&1.chords == []))
    end

    test "the mode is written only for intervals; root, variation, T and mode survive the copy",
         %{scope: scope} do
      plan = chorded_plan(scope)
      block = plan |> Repo.preload(blocks: :exercise) |> Map.fetch!(:blocks) |> hd()

      chord =
        chord_fixture(%{
          "root" => "A",
          "variation" => "m7",
          "strings" => List.update_at(chord_fixture()["strings"], 2, &Map.put(&1, "finger", "T"))
        })

      assert {:ok, %{publication: notes_pub}} = publish(scope, plan)
      refute Enum.any?(notes_pub.content["exercises"], &Map.has_key?(&1, "chord_label_mode"))

      block.exercise
      |> Ecto.Changeset.change(
        chords: Fretmonk.Exercises.Chords.normalize([chord]),
        chord_label_mode: :intervals
      )
      |> Repo.update!()

      assert {:ok, %{changed?: true}} = Publications.publish_state(scope, plan.id)
      plan2 = publishable_plan_fixture(scope)
      block2 = plan2 |> Repo.preload(blocks: :exercise) |> Map.fetch!(:blocks) |> hd()

      block2.exercise
      |> Ecto.Changeset.change(
        chords: Fretmonk.Exercises.Chords.normalize([chord]),
        chord_label_mode: :intervals
      )
      |> Repo.update!()

      assert {:ok, %{publication: pub}} = publish(scope, plan2)
      doc = Enum.find(pub.content["exercises"], &(&1["chords"] != nil))
      assert doc["chord_label_mode"] == "intervals"
      assert [%{"root" => "A", "variation" => "m7"}] = doc["chords"]

      reader = scope_fixture()
      {:ok, %{plan: _}} = Plans.copy_publication(reader, Ecto.UUID.generate(), pub.id)

      copy =
        Repo.one!(
          from e in Fretmonk.Exercises.Exercise,
            where:
              e.user_id == ^reader.user.id and fragment("jsonb_array_length(?) > 0", e.chords)
        )

      assert copy.chord_label_mode == :intervals
      assert [%{"root" => "A", "variation" => "m7", "strings" => strings}] = copy.chords
      assert Enum.any?(strings, &(&1["finger"] == "T"))
    end

    test "an unchanged chorded plan is not an unpublished change", %{scope: scope} do
      chorded = chorded_plan(scope)
      assert {:ok, _} = publish(scope, chorded)
      assert {:ok, %{changed?: false}} = Publications.publish_state(scope, chorded.id)
    end

    defp chorded_plan(scope) do
      plan = publishable_plan_fixture(scope)
      block = plan |> Repo.preload(blocks: :exercise) |> Map.fetch!(:blocks) |> hd()

      block.exercise
      |> Ecto.Changeset.change(chords: Fretmonk.Exercises.Chords.normalize([chord_fixture()]))
      |> Repo.update!()

      plan
    end
  end

  describe "legacy fretboard_scales tool" do
    setup %{scope: scope} do
      plan = legacy_fretboard_plan_fixture(scope)
      %{legacy_plan: plan, publication: publication_fixture(scope, plan)}
    end

    test "a new snapshot never carries it", %{publication: publication} do
      tools = Enum.flat_map(publication.content["blocks"], & &1["tools"])
      assert tools == ["metronome"]
    end

    test "a stored snapshot that carries it is not an unpublished change", %{
      scope: scope,
      legacy_plan: plan,
      publication: publication
    } do
      blocks =
        Enum.map(
          publication.content["blocks"],
          &Map.put(&1, "tools", ["fretboard_scales", "metronome"])
        )

      publication
      |> Ecto.Changeset.change(content: %{publication.content | "blocks" => blocks})
      |> Repo.update!()

      assert {:ok, %{changed?: false}} = Publications.publish_state(scope, plan.id)
    end
  end
end
