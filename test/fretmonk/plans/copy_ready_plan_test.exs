defmodule Fretmonk.Plans.CopyReadyPlanTest do
  use Fretmonk.DataCase, async: false

  import Ecto.Query
  import Fretmonk.ExercisesFixtures
  import Fretmonk.FreeTierHelpers
  import Fretmonk.GalleryFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.{Exercise, VideoClip}
  alias Fretmonk.Plans
  alias Fretmonk.Plans.{Block, Plan}
  alias Fretmonk.Repo
  alias Fretmonk.TemplateMaterialFixtures

  defp copy!(scope, key) do
    {:ok, result} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), key)
    result
  end

  defp blocks_of(plan) do
    Repo.all(from(b in Block, where: b.plan_id == ^plan.id, order_by: [b.day, b.position]))
  end

  describe "a copy of a shared-template plan" do
    setup do
      %{scope: scope_fixture(), source: shared_template_plan!()}
    end

    test "creates an inactive plan with its origin and the Portuguese title", %{
      scope: scope,
      source: source
    } do
      %{plan: plan, exercises_count: 2, duplicate: false} = copy!(scope, source.key)

      plan = Repo.get!(Plan, plan.id)
      assert plan.name == source.title
      assert plan.origin == :gallery
      refute plan.active
      assert plan.user_id == scope.user.id

      assert {plan.source_key, plan.source_title, plan.source_author} ==
               {source.key, source.title, "team"}

      assert Plans.snapshot(scope, plan.id).origin ==
               %{key: source.key, title: source.title, author: "team"}
    end

    test "a shared template becomes one exercise; blocks keep values and get dense positions",
         %{scope: scope, source: source} do
      %{plan: plan} = copy!(scope, source.key)

      exercises = Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id))
      assert length(exercises) == 2

      assert Enum.sort(Enum.map(exercises, & &1.name)) ==
               Enum.sort([source.shared_name, source.other_name])

      assert Enum.all?(exercises, fn e ->
               is_nil(e.team_key) and not e.listed and e.source_key == source.key and
                 e.source_title == source.title and e.source_author == "team" and
                 Exercise.from_team?(e)
             end)

      blocks = blocks_of(plan)
      assert Enum.map(blocks, &{&1.day, &1.position}) == [{1, 0}, {1, 1}, {3, 0}]
      assert Enum.all?(blocks, &(&1.notes == "" and &1.duration_minutes == 10))
      assert Enum.all?(blocks, &(&1.start_bpm == 60 and &1.target_bpm == 80))

      [first, _other, third] = blocks
      assert first.exercise_id == third.exercise_id
    end

    test "each copied exercise records the template it came from (#64)", %{
      scope: scope,
      source: source
    } do
      copy!(scope, source.key)

      template_ids =
        Repo.all(from(e in Exercise, where: is_nil(e.user_id), select: e.id)) |> MapSet.new()

      copies = Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id))
      assert Enum.all?(copies, &MapSet.member?(template_ids, &1.template_id))
      assert copies |> Enum.map(& &1.template_id) |> Enum.uniq() |> length() == 2
    end

    test "copies instructions, category, defaults and the Portuguese-only text verbatim",
         %{scope: scope, source: source} do
      %{plan: plan} = copy!(scope, source.key)
      [block | _] = blocks_of(plan)
      copy = Repo.get!(Exercise, block.exercise_id)
      template = Repo.one!(from(e in Exercise, where: e.team_key == ^source.shared_key))

      assert copy.instructions == template.instructions
      assert copy.category == template.category
      assert copy.default_duration_minutes == template.default_duration_minutes
      assert copy.default_start_bpm == template.default_start_bpm
      assert copy.default_target_bpm == template.default_target_bpm
      assert copy.name_key == Fretmonk.Exercises.NameKey.normalize(copy.name)
    end

    test "leaves the gallery plan and the user's other data untouched", %{
      scope: scope,
      source: source
    } do
      other = scope_fixture()
      exercise_fixture(other)
      before = Repo.aggregate(Exercise, :count)
      copy!(scope, source.key)

      assert Repo.aggregate(Exercise, :count) == before + 2
      assert Plans.list_plans(other) == []
      assert Plans.copied_from_gallery?(scope, source.key)
      refute Plans.copied_from_gallery?(other, source.key)
    end

    test "the same request id twice makes one copy", %{scope: scope, source: source} do
      id = Ecto.UUID.generate()
      {:ok, %{plan: plan, duplicate: false}} = Plans.copy_ready_plan(scope, id, source.key)

      assert {:ok, %{plan: %{id: same}, duplicate: true, exercises_count: 2}} =
               Plans.copy_ready_plan(scope, id, source.key)

      assert same == plan.id
      assert length(Plans.list_plans(scope)) == 1
    end
  end

  test "keeps a 10,000-character instruction and a Portuguese-only text" do
    scope = scope_fixture()
    long = String.duplicate("ã", 10_000)

    key = "long-#{System.unique_integer([:positive])}"

    load_plans!([plan_input(%{key: key, template: "long-tpl"})],
      templates: [
        template_attrs(%{
          key: "long-tpl",
          texts: %{
            "pt" => %{"name" => "Só português", "instructions" => long},
            "en" => %{"name" => "Portuguese only", "instructions" => "x"}
          }
        })
      ]
    )

    %{plan: plan} = copy!(scope, key)
    [block] = blocks_of(plan)
    copy = Repo.get!(Exercise, block.exercise_id)
    assert copy.name == "Só português"
    assert String.length(copy.instructions) == 10_000
  end

  describe "name clashes (US3)" do
    use Gettext, backend: FretmonkWeb.Gettext

    defp mark, do: gettext("plan.copy.team_mark")

    defp names_of(scope) do
      Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id, select: e.name))
    end

    test "a clashing copy gets the mark and the user's own exercise is unchanged" do
      scope = scope_fixture()
      source = shared_template_plan!()
      own = exercise_fixture(scope, %{name: source.shared_name})

      %{plan: plan} = copy!(scope, source.key)

      assert Repo.get!(Exercise, own.id).name == source.shared_name
      assert Repo.get!(Exercise, own.id).updated_at == own.updated_at

      marked = source.shared_name <> mark()

      assert Enum.sort(names_of(scope)) ==
               Enum.sort([source.shared_name, marked, source.other_name])

      [first | _] = blocks_of(plan)
      assert Repo.get!(Exercise, first.exercise_id).name == marked
    end

    test "no mark without a clash" do
      scope = scope_fixture()
      source = shared_template_plan!()
      exercise_fixture(scope, %{name: "Something else"})
      copy!(scope, source.key)

      assert source.shared_name in names_of(scope)
      refute Enum.any?(names_of(scope), &String.ends_with?(&1, mark()))
    end

    test "case, accent and whitespace differences still clash" do
      scope = scope_fixture()

      source =
        shared_template_plan!(shared_name: "Escala Pentatônica", other_name: "Ritmo Básico")

      exercise_fixture(scope, %{name: "  escala pentatonica "})
      exercise_fixture(scope, %{name: "RITMO BASICO"})
      copy!(scope, source.key)

      assert ("Escala Pentatônica" <> mark()) in names_of(scope)
      assert ("Ritmo Básico" <> mark()) in names_of(scope)
    end

    test "a second clash is numbered" do
      scope = scope_fixture()
      source = shared_template_plan!()
      exercise_fixture(scope, %{name: source.shared_name})
      exercise_fixture(scope, %{name: source.shared_name <> mark()})
      copy!(scope, source.key)

      assert (source.shared_name <> mark() <> " 2") in names_of(scope)
    end

    test "a 100-character original is shortened to fit the mark" do
      scope = scope_fixture()
      long = String.duplicate("a", 100)
      source = shared_template_plan!(shared_name: long)
      exercise_fixture(scope, %{name: long})
      copy!(scope, source.key)

      marked = Enum.find(names_of(scope), &String.ends_with?(&1, mark()))
      assert String.length(marked) == 100
      assert String.starts_with?(marked, "a")
      assert long in names_of(scope)
    end

    test "templates in the library are not counted as the user's exercises" do
      scope = scope_fixture()
      source = shared_template_plan!()
      # The team template itself carries the same name but belongs to no user.
      assert Repo.exists?(from(e in Exercise, where: e.team_key == ^source.shared_key))
      copy!(scope, source.key)

      assert source.shared_name in names_of(scope)
      refute Enum.any?(names_of(scope), &String.ends_with?(&1, mark()))
    end
  end

  describe "copying again (US4)" do
    use Gettext, backend: FretmonkWeb.Gettext

    setup do
      %{scope: scope_fixture(), source: shared_template_plan!()}
    end

    defp count_plans(scope), do: length(Plans.list_plans(scope))

    test "warns without again and creates nothing", %{scope: scope, source: source} do
      copy!(scope, source.key)

      assert {:already_copied, %{title: title}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert title == source.title
      assert count_plans(scope) == 1
    end

    test "again: true makes a second copy with marked exercise names", %{
      scope: scope,
      source: source
    } do
      copy!(scope, source.key)

      assert {:ok, %{duplicate: false}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      assert count_plans(scope) == 2

      assert Enum.any?(
               names_of_all(scope),
               &String.ends_with?(&1, gettext("plan.copy.team_mark"))
             )
    end

    test "the warning keeps the request id usable for Copy again", %{scope: scope, source: source} do
      copy!(scope, source.key)
      id = Ecto.UUID.generate()
      assert {:already_copied, _} = Plans.copy_ready_plan(scope, id, source.key)
      assert {:ok, _} = Plans.copy_ready_plan(scope, id, source.key, again: true)
      assert count_plans(scope) == 2
    end

    test "still warns after the copy is renamed", %{scope: scope, source: source} do
      %{plan: plan} = copy!(scope, source.key)
      {:ok, _} = Plans.rename_plan(scope, Ecto.UUID.generate(), plan.id, "Mine now")

      assert {:already_copied, _} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)
    end

    test "no warning after the copy is deleted", %{scope: scope, source: source} do
      %{plan: plan} = copy!(scope, source.key)
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      assert {:ok, %{duplicate: false}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)
    end

    test "another user's copy does not warn", %{source: source} do
      copy!(scope_fixture(), source.key)
      assert {:ok, _} = Plans.copy_ready_plan(scope_fixture(), Ecto.UUID.generate(), source.key)
    end

    defp names_of_all(scope) do
      Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id, select: e.name))
    end
  end

  describe "tablature in a copy" do
    alias Fretmonk.Exercises
    alias Fretmonk.Exercises.{TabNote, TabVariation}

    setup do
      source = shared_template_plan!()
      template = Repo.one!(from(e in Exercise, where: e.team_key == ^source.shared_key))
      %{scope: scope_fixture(), source: source, template: template}
    end

    defp copy_of(scope, plan, _template) do
      [block | _] = blocks_of(plan)
      copy = Repo.get!(Exercise, block.exercise_id)
      assert copy.name_key == Fretmonk.Exercises.NameKey.normalize(copy.name)
      assert copy.user_id == scope.user.id
      copy
    end

    test "carries tuning, signature, measures and notes", %{
      scope: scope,
      source: source,
      template: template
    } do
      notes = [
        %TabNote{string: 1, position: 1, fret: 3, muted: false, technique: nil},
        %TabNote{string: 2, position: 1, fret: nil, muted: true, technique: nil}
      ]

      tablatures = [
        %TabVariation{
          label: "Position 5",
          signature: "3/4",
          measures: 3,
          tempo_hint: 90,
          notes: notes
        },
        %TabVariation{label: "Legato", signature: "6/8", measures: 1}
      ]

      template
      |> Ecto.Changeset.change(tuning: :drop_d)
      |> Ecto.Changeset.put_embed(:tablatures, tablatures)
      |> Repo.update!()

      %{plan: plan} = copy!(scope, source.key)
      copy = copy_of(scope, plan, template)

      assert copy.tuning == :drop_d

      assert [
               %{label: "Position 5", signature: "3/4", measures: 3, tempo_hint: 90},
               %{label: "Legato", signature: "6/8", measures: 1, tempo_hint: nil, notes: []}
             ] = copy.tablatures

      assert copy.tablatures
             |> hd()
             |> Map.fetch!(:notes)
             |> Enum.map(&{&1.string, &1.position, &1.fret, &1.muted}) ==
               [{1, 1, 3, false}, {2, 1, nil, true}]
    end

    test "editing the copy's tablatures leaves the template's list unchanged, and vice versa", %{
      scope: scope,
      source: source,
      template: template
    } do
      list = [
        %TabVariation{label: "Up", tempo_hint: 80},
        %TabVariation{label: "Down", notes: [%TabNote{string: 1, position: 1, fret: 3}]}
      ]

      template
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.put_embed(:tablatures, list)
      |> Repo.update!()

      %{plan: plan} = copy!(scope, source.key)
      copy = copy_of(scope, plan, template)
      assert Enum.map(copy.tablatures, & &1.label) == ["Up", "Down"]

      attrs =
        exercise_attrs_with_tablature(
          [tablatures: [%{"label" => "Only mine", "notes" => [[1, 1, 5, nil]]}]],
          %{name: copy.name}
        )

      assert {:ok, _, _} = Exercises.update_exercise(scope, copy.id, copy.lock_version, attrs)

      assert [%{label: "Up", tempo_hint: 80}, %{label: "Down", notes: [_]}] =
               Repo.get!(Exercise, template.id).tablatures

      template
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.put_embed(:tablatures, [%TabVariation{label: "Pushed"}])
      |> Repo.update!()

      assert [%{label: "Only mine"}] = Repo.get!(Exercise, copy.id).tablatures
    end

    test "carries the fretboard configuration, and either side is independent afterwards", %{
      scope: scope,
      source: source,
      template: template
    } do
      config = fretboard_config(%{"mode" => "chord", "extras" => [3], "mirrored" => true})
      template |> Ecto.Changeset.change(fretboard: config) |> Repo.update!()

      %{plan: plan} = copy!(scope, source.key)
      copy = copy_of(scope, plan, template)
      assert copy.fretboard == config

      template
      |> Ecto.Changeset.change(fretboard: fretboard_config(%{"root" => 7}))
      |> Repo.update!()

      assert Repo.get!(Exercise, copy.id).fretboard == config

      copy |> Ecto.Changeset.change(fretboard: nil) |> Repo.update!()
      assert Repo.get!(Exercise, template.id).fretboard["root"] == 7
    end

    test "a template without a diagram copies as Blank", %{
      scope: scope,
      source: source,
      template: template
    } do
      %{plan: plan} = copy!(scope, source.key)
      assert copy_of(scope, plan, template).fretboard == nil
    end

    test "a default template copies to a blank standard 4/4 staff", %{
      scope: scope,
      source: source,
      template: template
    } do
      %{plan: plan} = copy!(scope, source.key)
      copy = copy_of(scope, plan, template)

      assert %{
               tuning: :standard,
               tablatures: [
                 %{label: nil, signature: "4/4", measures: 2, tempo_hint: nil, notes: []}
               ]
             } = copy
    end

    test "editing the copy leaves the template unchanged and vice versa", %{
      scope: scope,
      source: source,
      template: template
    } do
      %{plan: plan} = copy!(scope, source.key)
      copy = copy_of(scope, plan, template)

      attrs =
        exercise_attrs_with_tablature([notes: [[1, 1, 5, nil]], tuning: "half_step_down"], %{
          name: copy.name
        })

      assert {:ok, updated, _} =
               Exercises.update_exercise(scope, copy.id, copy.lock_version, attrs)

      assert updated.tuning == :half_step_down

      untouched = Repo.get!(Exercise, template.id)
      assert {untouched.tuning, Enum.map(untouched.tablatures, & &1.notes)} == {:standard, [[]]}

      template |> Ecto.Changeset.change(tuning: :drop_d) |> Repo.update!()
      assert Repo.get!(Exercise, copy.id).tuning == :half_step_down
    end
  end

  describe "all-or-nothing and safe to retry" do
    alias Fretmonk.Exercises.FaultInjection
    alias Fretmonk.Plans.Change

    setup do
      %{scope: scope_fixture(), source: shared_template_plan!()}
    end

    defp counts(scope) do
      uid = scope.user.id

      for {name, query} <- [
            plans: from(p in Plan, where: p.user_id == ^uid),
            exercises: from(e in Exercise, where: e.user_id == ^uid),
            blocks:
              from(b in Block, join: p in Plan, on: p.id == b.plan_id, where: p.user_id == ^uid),
            changes: from(c in Change, where: c.user_id == ^uid)
          ],
          into: %{},
          do: {name, Repo.aggregate(query, :count)}
    end

    for step <- [:plan_copy_exercises, :plan_copy_plan, :plan_copy_blocks] do
      test "a failure at #{step} leaves nothing and the retry succeeds", %{
        scope: scope,
        source: source
      } do
        before = counts(scope)
        request_id = Ecto.UUID.generate()

        FaultInjection.fail_next!(unquote(step))
        assert :failed = Plans.copy_ready_plan(scope, request_id, source.key)
        assert counts(scope) == before

        assert {:ok, %{duplicate: false}} = Plans.copy_ready_plan(scope, request_id, source.key)
        assert counts(scope).plans == 1
      end
    end

    test "the same request id twice makes one plan", %{scope: scope, source: source} do
      id = Ecto.UUID.generate()
      assert {:ok, %{plan: plan, duplicate: false}} = Plans.copy_ready_plan(scope, id, source.key)

      assert {:ok, %{plan: same, exercises_count: 2, duplicate: true}} =
               Plans.copy_ready_plan(scope, id, source.key)

      assert same.id == plan.id
      assert counts(scope).plans == 1
    end

    test "another user's id, or an id used for another action, is gone", %{
      scope: scope,
      source: source
    } do
      other = scope_fixture()
      id = Ecto.UUID.generate()
      {:ok, _} = Plans.copy_ready_plan(other, id, source.key)

      before = counts(scope)
      assert :gone = Plans.copy_ready_plan(scope, id, source.key)

      other_action = Ecto.UUID.generate()
      {:ok, _} = Plans.create_plan(scope, other_action, "Mine")
      before = Map.merge(before, %{plans: before.plans + 1, changes: before.changes + 1})
      assert :gone = Plans.copy_ready_plan(scope, other_action, source.key)
      assert counts(scope) == before
    end

    test "a malformed request id is invalid", %{scope: scope, source: source} do
      assert {:invalid, %{request_id: "plan.error.change_invalid"}} =
               Plans.copy_ready_plan(scope, "nope", source.key)
    end

    test "at the plan limit the copy is refused and nothing is created", %{
      scope: scope,
      source: source
    } do
      for n <- 1..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: {:ok, _} = Plans.create_plan(scope, Ecto.UUID.generate(), "P #{n}")

      before = counts(scope)

      assert {:limit, %{limit: 100}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert counts(scope) == before
    end

    test "the copy is refused at the stored tier's plan limit", %{scope: scope, source: source} do
      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [tier: :free]
      )

      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :plans)

      for n <- 1..max, do: {:ok, _} = Plans.create_plan(scope, Ecto.UUID.generate(), "P #{n}")

      before = counts(scope)

      assert {:limit, %{limit: ^max}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert counts(scope) == before
    end

    test "unknown, malformed and non-binary keys are not found", %{scope: scope} do
      for key <- ["no-such-plan", "Bad Key!", "", nil, 42] do
        assert {:error, :not_found} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), key)
      end

      assert counts(scope).plans == 0
    end
  end

  describe "independence and fair use (US6)" do
    alias Fretmonk.Exercises.FaultInjection
    alias Fretmonk.Plans.Change
    alias Fretmonk.Practice
    alias Fretmonk.Gallery.ReadyPlan

    setup do
      %{scope: scope_fixture(), source: shared_template_plan!()}
    end

    defp copy_ids(scope) do
      Repo.all(
        from(c in Change, where: c.user_id == ^scope.user.id and c.action == "copy", select: c.id)
      )
    end

    defp age_copies!(scope, minutes) do
      past = DateTime.add(DateTime.utc_now(), -minutes * 60, :second)

      Repo.update_all(
        from(c in Change, where: c.user_id == ^scope.user.id and c.action == "copy"),
        set: [inserted_at: past]
      )
    end

    defp copy_n!(scope, key, n),
      do:
        for(
          _ <- 1..n,
          do: {:ok, _} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), key, again: true)
        )

    test "updating the original leaves the copy unchanged", %{scope: scope, source: source} do
      %{plan: plan} = copy!(scope, source.key)

      before =
        {Repo.get!(Plan, plan.id).name, blocks_of(plan) |> Enum.map(&{&1.day, &1.position})}

      input =
        plan_input(%{
          key: source.key,
          template: source.shared_key,
          level: "advanced",
          texts: %{
            "pt" => %{"title" => "Novo título", "description" => "Nova"},
            "en" => %{"title" => "New title", "description" => "New"}
          }
        })

      load_plans!([input], identity: team_identity_fixture())

      assert Repo.get_by!(ReadyPlan, team_key: source.key).level == "advanced"

      assert {Repo.get!(Plan, plan.id).name, blocks_of(plan) |> Enum.map(&{&1.day, &1.position})} ==
               before
    end

    test "editing, renaming and deleting the copy leaves the gallery plan copyable", %{
      scope: scope,
      source: source
    } do
      %{plan: plan} = copy!(scope, source.key)
      gallery_before = Repo.get_by!(ReadyPlan, team_key: source.key)

      assert {:ok, _} = Plans.rename_plan(scope, Ecto.UUID.generate(), plan.id, "Renamed")
      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      assert Repo.get_by!(ReadyPlan, team_key: source.key) == gallery_before

      assert {:ok, %{plan: again}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      assert again.id != plan.id
    end

    test "10 copies are allowed and the 11th is refused with minutes >= 1", %{
      scope: scope,
      source: source
    } do
      copy_n!(scope, source.key, 10)
      before = counts(scope)

      assert {:rate_limited, minutes} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      assert minutes in 59..60
      assert counts(scope) == before
    end

    test "refusals and failures do not count", %{scope: scope, source: source} do
      copy_n!(scope, source.key, 9)

      assert {:error, :not_found} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), "nope")
      FaultInjection.fail_next!(:plan_copy_plan)
      assert :failed = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      assert length(copy_ids(scope)) == 9

      assert {:ok, _} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      assert {:rate_limited, _} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)
    end

    test "a replayed request id is not refused and counts once", %{scope: scope, source: source} do
      copy_n!(scope, source.key, 9)
      id = Ecto.UUID.generate()

      assert {:ok, %{duplicate: false}} =
               Plans.copy_ready_plan(scope, id, source.key, again: true)

      assert {:ok, %{duplicate: true}} = Plans.copy_ready_plan(scope, id, source.key, again: true)
      assert length(copy_ids(scope)) == 10
    end

    test "the allowance returns once the window has passed", %{scope: scope, source: source} do
      copy_n!(scope, source.key, 10)

      assert {:rate_limited, _} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      age_copies!(scope, 59)

      assert {:rate_limited, 1} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)

      age_copies!(scope, 61)

      assert {:ok, _} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)
    end

    test "the limit is per user", %{scope: scope, source: source} do
      copy_n!(scope, source.key, 10)
      assert {:ok, _} = Plans.copy_ready_plan(scope_fixture(), Ecto.UUID.generate(), source.key)
    end

    test "copying creates no sessions or tempo entries (FR-017)", %{scope: scope, source: source} do
      copy!(scope, source.key)
      assert Practice.list_tempo_entries(scope) == []
      assert Practice.list_sessions(scope, Date.utc_today()) == []
    end

    test "two users copying concurrently both succeed", %{source: source} do
      scopes = [scope_fixture(), scope_fixture()]

      results =
        scopes
        |> Enum.map(
          &Task.async(fn ->
            Plans.copy_ready_plan(&1, Ecto.UUID.generate(), source.key, again: true)
          end)
        )
        |> Task.await_many(10_000)

      assert [{:ok, _}, {:ok, _}] = results
    end
  end

  test "a gallery plan that is not listed or does not exist is not found" do
    scope = scope_fixture()

    assert {:error, :not_found} =
             Plans.copy_ready_plan(scope, Ecto.UUID.generate(), "no-such-plan")

    assert Plans.list_plans(scope) == []
  end

  describe "audio of copied templates" do
    setup do
      source = shared_template_plan!()
      template = Repo.one!(from(e in Exercise, where: e.team_key == ^source.shared_key))
      %{scope: scope_fixture(), source: source, template: template}
    end

    defp insert_audio!(template, position, attrs) do
      Repo.insert!(
        struct!(
          Fretmonk.Exercises.AudioItem,
          Map.merge(
            %{
              exercise_id: template.id,
              position: position,
              url: "https://audio.fretmonk.test/t#{position}.mp3",
              start_seconds: 5,
              end_seconds: nil,
              name: "Track #{position}",
              kind: :backing
            },
            attrs
          )
        )
      )
    end

    test "a copy carries every audio row with new ids, independent of the source", %{
      scope: scope,
      source: source,
      template: template
    } do
      insert_audio!(template, 0, %{})

      insert_audio!(template, 1, %{
        name: nil,
        kind: :reference,
        start_seconds: nil,
        end_seconds: 90,
        loop: true
      })

      %{plan: plan} = copy!(scope, source.key)

      copied =
        Repo.get!(Exercise, hd(blocks_of(plan)).exercise_id)
        |> Repo.preload(:audio_items)

      items = Enum.sort_by(copied.audio_items, & &1.position)

      assert Enum.map(
               items,
               &{&1.position, &1.url, &1.start_seconds, &1.end_seconds, &1.name, &1.kind, &1.loop}
             ) ==
               [
                 {0, "https://audio.fretmonk.test/t0.mp3", 5, nil, "Track 0", :backing, false},
                 {1, "https://audio.fretmonk.test/t1.mp3", nil, 90, nil, :reference, true}
               ]

      source_ids =
        Repo.all(
          from(a in Fretmonk.Exercises.AudioItem,
            where: a.exercise_id == ^template.id,
            select: a.id
          )
        )

      assert length(source_ids) == 2
      assert Enum.all?(items, &(&1.id not in source_ids))

      Repo.delete_all(from(a in Fretmonk.Exercises.AudioItem, where: a.exercise_id == ^copied.id))

      assert Repo.aggregate(
               from(a in Fretmonk.Exercises.AudioItem, where: a.exercise_id == ^template.id),
               :count
             ) == 2
    end

    test "duplicating an own plan keeps the same exercises and their audio", %{
      scope: scope,
      source: source,
      template: template
    } do
      insert_audio!(template, 0, %{})
      %{plan: plan} = copy!(scope, source.key)

      exercise_id = hd(blocks_of(plan)).exercise_id
      {:ok, %{plan: duplicate}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)

      assert hd(blocks_of(duplicate)).exercise_id == exercise_id

      assert Repo.aggregate(
               from(a in Fretmonk.Exercises.AudioItem, where: a.exercise_id == ^exercise_id),
               :count
             ) == 1
    end
  end

  describe "a gallery copy on Free (068)" do
    # The first of twelve exercises carries more clips and tablatures than the Free per-exercise
    # limits allow; the copy must arrive whole anyway.
    setup do
      free = Entitlements.for_tier(:free)
      clips = Entitlements.limit(free, :clips_per_exercise) + 2
      tablatures = Entitlements.limit(free, :tablatures_per_exercise) + 1

      keys = for n <- 1..12, do: "free-copy-#{System.unique_integer([:positive])}-#{n}"

      templates =
        keys
        |> Enum.with_index()
        |> Enum.map(fn
          {key, 0} ->
            template_attrs(%{
              key: key,
              clips:
                for(
                  n <- 1..clips,
                  do: TemplateMaterialFixtures.clip_attrs(%{"name" => "Clip #{n}"})
                ),
              tablatures:
                TemplateMaterialFixtures.tablatures_attrs(
                  for(n <- 1..tablatures, do: %{"label" => "Tab #{n}"})
                )
            })

          {key, _} ->
            template_attrs(%{key: key})
        end)

      blocks =
        keys
        |> Enum.with_index(1)
        |> Enum.map(fn {key, position} ->
          %{
            "template" => key,
            "day" => 1,
            "position" => position,
            "duration_minutes" => 10,
            "start_bpm" => 60,
            "target_bpm" => 80
          }
        end)

      input = plan_input(%{blocks: blocks})
      load_plans!([input], templates: templates)

      scope = scope_fixture() |> set_tier(:free)
      own = Entitlements.limit(free, :exercises)
      plans = Entitlements.limit(free, :plans) - 1

      seed_exercises(scope, own)
      seed_plans(scope, plans)

      %{scope: scope, key: input["key"], own: own, clips: clips, tablatures: tablatures}
    end

    test "arrives whole at the exercise limit and one plan below the plan limit", ctx do
      %{plan: plan, exercises_count: 12} = copy!(ctx.scope, ctx.key)

      assert length(blocks_of(plan)) == 12

      [first | _] =
        Repo.all(
          from(e in Exercise,
            where: e.user_id == ^ctx.scope.user.id and not is_nil(e.source_key),
            order_by: e.name
          )
        )

      assert Repo.aggregate(
               from(e in Exercise,
                 where: e.user_id == ^ctx.scope.user.id and not is_nil(e.source_key)
               ),
               :count
             ) == 12

      with_media =
        Repo.all(
          from(e in Exercise,
            where: e.user_id == ^ctx.scope.user.id and not is_nil(e.source_key),
            select: {e.id, fragment("jsonb_array_length(?)", e.tablatures)}
          )
        )

      assert Enum.any?(with_media, fn {_id, n} -> n == ctx.tablatures end)

      {copied_id, _} = Enum.find(with_media, fn {_id, n} -> n == ctx.tablatures end)

      assert Repo.aggregate(from(c in VideoClip, where: c.exercise_id == ^copied_id), :count) ==
               ctx.clips

      assert first.source_author == "team"
    end

    test "never counts toward the own-exercise limit, before or after editing", ctx do
      assert Exercises.count_own_exercises(ctx.scope) == ctx.own

      copy!(ctx.scope, ctx.key)
      assert Exercises.count_own_exercises(ctx.scope) == ctx.own
      assert Exercises.count_exercises(ctx.scope) == ctx.own + 12

      copied =
        Repo.one!(
          from(e in Exercise,
            where: e.user_id == ^ctx.scope.user.id and not is_nil(e.source_key),
            order_by: e.name,
            limit: 1
          )
        )

      {:ok, edited, _} =
        Exercises.update_exercise(ctx.scope, copied.id, copied.lock_version, %{
          "name" => "Renamed copy"
        })

      assert edited.name == "Renamed copy"
      assert edited.source_key == copied.source_key
      assert Exercises.count_own_exercises(ctx.scope) == ctx.own
    end

    test "a copied exercise cannot become an own one through an edit", ctx do
      copy!(ctx.scope, ctx.key)

      copied =
        Repo.one!(
          from(e in Exercise,
            where: e.user_id == ^ctx.scope.user.id and not is_nil(e.source_key),
            order_by: e.name,
            limit: 1
          )
        )

      {:ok, edited, _} =
        Exercises.update_exercise(ctx.scope, copied.id, copied.lock_version, %{
          "name" => "Another name",
          "source_key" => nil,
          "source_title" => nil,
          "source_author" => nil
        })

      assert edited.source_key == copied.source_key
      assert edited.source_author == copied.source_author
      assert Exercises.count_own_exercises(ctx.scope) == ctx.own
    end
  end
end
