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

      Repo.delete!(Repo.get!(Plan, plan.id))
      kept = Repo.get!(Publication, publication.id)
      assert kept.content == before
      assert kept.source_plan_id == nil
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
end
