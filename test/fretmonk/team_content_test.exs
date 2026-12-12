defmodule Fretmonk.TeamContentTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.GalleryFixtures
  import Fretmonk.PlansFixtures
  import Fretmonk.TemplateMaterialFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Gallery
  alias Fretmonk.Gallery.{PlanChange, ReadyBlock, ReadyPlan, ReadyPlanText}
  alias Fretmonk.TeamContent

  defp statuses(%{plans: plans}), do: Map.new(plans, &{&1.key, &1.status})
  defp plan(key), do: Repo.get_by(ReadyPlan, team_key: key)

  defp changes(key),
    do: Repo.all(from c in PlanChange, where: c.plan_key == ^key, order_by: c.inserted_at)

  defp plan_count, do: Repo.aggregate(ReadyPlan, :count)

  defp texts(key) do
    Repo.all(
      from t in ReadyPlanText,
        join: p in ReadyPlan,
        on: p.id == t.gallery_plan_id,
        where: p.team_key == ^key,
        select: t.language
    )
    |> Enum.sort()
  end

  setup do
    template = template_fixture()
    %{identity: team_identity_fixture(label: "Ana (content)"), template: template.team_key}
  end

  describe "statuses and records" do
    test "loaded, then unchanged, then updated, with one record per change", ctx do
      item = plan_input(%{key: "p-one", template: ctx.template})

      assert {:ok, result} = TeamContent.apply(ctx.identity, %{"plans" => [item]})
      assert result.templates == []
      assert statuses(result) == %{"p-one" => :loaded}
      assert [%{action: "load", identity_label: "Ana (content)"}] = changes("p-one")

      assert {:ok, again} = TeamContent.apply(ctx.identity, %{"plans" => [item]})
      assert statuses(again) == %{"p-one" => :unchanged}
      assert length(changes("p-one")) == 1

      edited = Map.put(item, "level", "advanced")
      assert {:ok, updated} = TeamContent.apply(ctx.identity, %{"plans" => [edited]})
      assert statuses(updated) == %{"p-one" => :updated}
      assert Enum.map(changes("p-one"), & &1.action) == ["load", "update"]
      assert plan("p-one").level == "advanced"
    end

    test "totals and display copy are computed", ctx do
      blocks = [
        %{
          "template" => ctx.template,
          "day" => 1,
          "position" => 1,
          "duration_minutes" => 15,
          "start_bpm" => 60,
          "target_bpm" => 90
        },
        %{
          "template" => ctx.template,
          "day" => 1,
          "position" => 2,
          "duration_minutes" => 20,
          "start_bpm" => 60,
          "target_bpm" => 90
        },
        %{
          "template" => ctx.template,
          "day" => 3,
          "position" => 1,
          "duration_minutes" => 45,
          "start_bpm" => 60,
          "target_bpm" => 90
        }
      ]

      item =
        plan_input(%{
          key: "totals",
          blocks: blocks,
          texts: %{"pt" => %{"title" => "Ação Básica", "description" => "Tom"}}
        })

      assert {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})
      stored = plan("totals")
      assert stored.study_days == 2
      assert stored.weekly_minutes == 80
      assert stored.listed
      assert stored.title == "Ação Básica"
      assert stored.title_key == "acao basica"
      assert stored.search_text == "acao basica tom"
      assert %DateTime{} = stored.published_at
      assert byte_size(stored.content_digest) == 32
    end
  end

  describe "all or nothing" do
    test "an invalid plan with a valid template writes nothing", ctx do
      tpl = template_attrs(%{"key" => "fresh-tpl"})
      bad = plan_input(%{key: "bad", template: ctx.template, level: "expert"})

      assert {:error, [%{section: "plans", code: "level_invalid", key: "bad"}]} =
               TeamContent.apply(ctx.identity, %{"templates" => [tpl], "plans" => [bad]})

      refute Repo.get_by(Exercise, team_key: "fresh-tpl")
      assert plan_count() == 0
    end

    test "an invalid template with a valid plan writes nothing", ctx do
      tpl = template_attrs(%{"key" => "bad-tpl", "default_duration_minutes" => 7})
      good = plan_input(%{key: "good", template: ctx.template})

      assert {:error, [%{section: "templates", code: "duration_invalid"}]} =
               TeamContent.apply(ctx.identity, %{"templates" => [tpl], "plans" => [good]})

      assert plan_count() == 0
    end

    test "errors of both sections are reported together", ctx do
      tpl = template_attrs(%{"key" => "bad-tpl", "category" => "jazz"})
      bad = plan_input(%{key: "bad", template: ctx.template, topics: []})

      assert {:error, errors} =
               TeamContent.apply(ctx.identity, %{"templates" => [tpl], "plans" => [bad]})

      assert Enum.sort(Enum.map(errors, &{&1.section, &1.code})) ==
               [{"plans", "topics_required"}, {"templates", "category_invalid"}]
    end

    test "a plan with a valid sibling that is invalid writes neither", ctx do
      good = plan_input(%{key: "sibling", template: ctx.template})
      bad = plan_input(%{key: "broken", template: "missing-template"})

      assert {:error, [%{code: "template_unknown", field: "blocks[0].template"}]} =
               TeamContent.apply(ctx.identity, %{"plans" => [good, bad]})

      assert plan_count() == 0
      assert changes("sibling") == []
    end
  end

  describe "templates and plans in one request" do
    test "a plan may reference a template of the same request", ctx do
      tpl = template_attrs(%{"key" => "same-request"})
      item = plan_input(%{key: "uses-new", template: "same-request"})

      assert {:ok, result} =
               TeamContent.apply(ctx.identity, %{"templates" => [tpl], "plans" => [item]})

      assert [%{key: "same-request", status: :loaded}] = result.templates
      assert statuses(result) == %{"uses-new" => :loaded}

      exercise = Repo.get_by!(Exercise, team_key: "same-request")
      assert Repo.exists?(from b in ReadyBlock, where: b.exercise_id == ^exercise.id)
    end

    test "an English-only template of the same request is not referenceable", ctx do
      tpl = template_attrs(%{"key" => "en-only", "texts" => %{"en" => %{"name" => "X"}}})
      item = plan_input(%{key: "uses-en", template: "en-only"})

      assert {:error, [%{section: "plans", code: "template_unknown"}]} =
               TeamContent.apply(ctx.identity, %{"templates" => [tpl], "plans" => [item]})
    end

    test "templates-only and plans-only requests work; neither is rejected", ctx do
      tpl = template_attrs(%{"key" => "only-tpl"})

      assert {:ok, %{plans: [], templates: [%{status: :loaded}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [tpl]})

      assert {:error, [%{section: "request", code: "content_required"}]} =
               TeamContent.apply(ctx.identity, %{})

      assert {:error, [%{section: "request", code: "content_required"}]} =
               TeamContent.apply(ctx.identity, %{"templates" => [], "plans" => []})

      assert {:error, [%{section: "request", code: "field_unknown", field: "extra"}]} =
               TeamContent.apply(ctx.identity, %{"plans" => [], "extra" => 1})
    end
  end

  describe "full replacement" do
    test "languages not sent are removed, published_at is kept, plan without pt is unlisted",
         ctx do
      item = plan_input(%{key: "repl", template: ctx.template})
      {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})
      first = plan("repl")
      assert texts("repl") == ["en", "pt"]

      old_block_ids =
        Repo.all(from b in ReadyBlock, where: b.gallery_plan_id == ^first.id, select: b.id)

      en_only = Map.put(item, "texts", %{"en" => %{"title" => "English only"}})
      assert {:ok, result} = TeamContent.apply(ctx.identity, %{"plans" => [en_only]})
      assert statuses(result) == %{"repl" => :updated}

      updated = plan("repl")
      assert texts("repl") == ["en"]
      refute updated.listed
      assert updated.title == "English only"
      assert updated.published_at == first.published_at
      assert DateTime.compare(updated.updated_at, first.updated_at) in [:gt, :eq]

      new_block_ids =
        Repo.all(from b in ReadyBlock, where: b.gallery_plan_id == ^first.id, select: b.id)

      assert new_block_ids != [] and Enum.all?(new_block_ids, &(&1 not in old_block_ids))
    end

    test "a first load without pt is unlisted", ctx do
      item =
        plan_input(%{
          key: "en-first",
          template: ctx.template,
          texts: %{"en" => %{"title" => "Only EN"}}
        })

      assert {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})
      refute plan("en-first").listed
    end
  end

  describe "difference rules (R-06)" do
    test "topic and tool order are not differences", ctx do
      block = fn tools ->
        %{
          "template" => ctx.template,
          "day" => 1,
          "position" => 1,
          "duration_minutes" => 10,
          "start_bpm" => 60,
          "target_bpm" => 80,
          "tools" => tools
        }
      end

      item =
        plan_input(%{
          key: "order",
          template: ctx.template,
          topics: ["scales", "rhythm"],
          blocks: [block.(["metronome"])]
        })

      {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})

      reordered = Map.put(item, "topics", ["rhythm", "scales"])
      assert {:ok, result} = TeamContent.apply(ctx.identity, %{"plans" => [reordered]})
      assert statuses(result) == %{"order" => :unchanged}
      assert length(changes("order")) == 1
    end

    test "a block field, a description or a topic change is a difference", ctx do
      item = plan_input(%{key: "diff", template: ctx.template})
      {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})

      [block] = item["blocks"]

      for edited <- [
            Map.put(item, "blocks", [Map.put(block, "target_bpm", 90)]),
            Map.put(item, "texts", put_in(item["texts"], ["pt", "description"], "Outra")),
            Map.put(item, "topics", ["rhythm"])
          ] do
        assert {:ok, result} = TeamContent.apply(ctx.identity, %{"plans" => [edited]})
        assert statuses(result) == %{"diff" => :updated}
        {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})
      end
    end
  end

  describe "list_changes/1" do
    test "returns the records of one key and rejects an invalid key", ctx do
      item = plan_input(%{key: "rec", template: ctx.template})
      {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})

      {:ok, _} =
        TeamContent.apply(ctx.identity, %{"plans" => [Map.put(item, "level", "advanced")]})

      assert {:ok, [%{action: "update"}, %{action: "load"}]} = Gallery.list_changes("rec")
      assert {:ok, []} = Gallery.list_changes("unknown-key")
      assert {:error, :key_invalid} = Gallery.list_changes("Bad Key")
      assert {:error, :key_invalid} = Gallery.list_changes(nil)
    end

    test "records are append-only", ctx do
      item = plan_input(%{key: "append", template: ctx.template})
      {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})

      assert_raise Postgrex.Error, ~r/append-only/, fn ->
        Repo.query!("UPDATE gallery_plan_changes SET plan_key = 'x'")
      end

      assert_raise Postgrex.Error, ~r/append-only/, fn ->
        Repo.query!("DELETE FROM gallery_plan_changes")
      end
    end
  end

  describe "isolation from user data (FR-019)" do
    test "user plans, exercises and the active plan are untouched", ctx do
      scope = Fretmonk.ExercisesFixtures.scope_fixture()
      _plan = plan_fixture(scope)
      _exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope)

      snapshot = fn ->
        {Repo.all(from p in Fretmonk.Plans.Plan, order_by: p.id),
         Repo.all(from b in Fretmonk.Plans.Block, order_by: b.id),
         Repo.all(from e in Exercise, where: not is_nil(e.user_id), order_by: e.id),
         Repo.all(from u in Fretmonk.Accounts.User, order_by: u.id)}
      end

      before = snapshot.()
      item = plan_input(%{key: "iso", template: ctx.template})
      {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})

      {:ok, _} =
        TeamContent.apply(ctx.identity, %{"plans" => [Map.put(item, "level", "advanced")]})

      assert snapshot.() == before
    end
  end

  describe "template material (033)" do
    test "a combined push stores material and validates it like the templates endpoint", ctx do
      item = template_with_material_attrs(%{"key" => "mat-combined"})

      assert {:ok, %{templates: [%{status: :loaded}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [item]})

      exercise =
        Repo.get_by!(Exercise, team_key: "mat-combined") |> Repo.preload([:clips, :audio_items])

      assert length(exercise.clips) == 2
      assert length(exercise.audio_items) == 2
      assert exercise.tuning == :drop_d
    end

    test "invalid material errors carry section templates and nothing is written", ctx do
      bad =
        template_with_material_attrs(%{
          "key" => "mat-combined-bad",
          "clips" => [clip_attrs(%{"start_seconds" => "90"})],
          "tablature" => "blank"
        })

      plan = plan_input(%{key: "mat-plan", template: ctx.template})

      assert {:error, errors} =
               TeamContent.apply(ctx.identity, %{"templates" => [bad], "plans" => [plan]})

      assert Enum.all?(errors, &(&1.section == "templates" and &1.key == "mat-combined-bad"))

      assert Enum.sort(Enum.map(errors, & &1.code)) ==
               ["tablature_invalid", "time_invalid"]

      refute Repo.get_by(Exercise, team_key: "mat-combined-bad")
      assert plan("mat-plan") == nil
    end
  end

  describe "material change detection (033)" do
    test "material-only change is updated, identical and equivalent resends are unchanged", ctx do
      item = template_with_material_attrs(%{"key" => "det-combined"})

      assert {:ok, %{templates: [%{status: :loaded}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [item]})

      assert {:ok, %{templates: [%{status: :unchanged}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [item]})

      equivalent =
        Map.update!(item, "clips", fn [first, second] ->
          [Map.put(first, "url", "https://www.youtube.com/watch?v=dQw4w9WgXcQ"), second]
        end)

      assert {:ok, %{templates: [%{status: :unchanged}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [equivalent]})

      changed =
        Map.update!(item, "clips", fn [first, second] ->
          [Map.put(first, "end_seconds", 96), second]
        end)

      assert {:ok, %{templates: [%{status: :updated}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [changed]})

      assert {:ok, %{templates: [%{status: :unchanged}]}} =
               TeamContent.apply(ctx.identity, %{"templates" => [changed]})
    end
  end

  describe "localized search columns are written on every push (034)" do
    alias Fretmonk.Exercises.NameKey
    alias Fretmonk.Templates.TemplateText

    defp template_texts(key) do
      Repo.all(
        from t in TemplateText,
          join: e in Exercise,
          on: e.id == t.exercise_id,
          where: e.team_key == ^key,
          select: {t.language, t.name, t.name_key}
      )
    end

    defp plan_texts(key) do
      Repo.all(
        from t in ReadyPlanText,
          join: p in ReadyPlan,
          on: p.id == t.gallery_plan_id,
          where: p.team_key == ^key,
          select: {t.language, t.title, t.description, t.search_text}
      )
    end

    test "name_key and search_text are written for every text row", ctx do
      template =
        template_attrs(%{
          key: "loc-template",
          texts: %{
            "pt" => %{"name" => "Escala Ação"},
            "en" => %{"name" => "  Major Scale  "}
          }
        })

      item =
        plan_input(%{
          key: "loc-plan",
          template: "loc-template",
          texts: %{
            "pt" => %{"title" => "Semana Ação", "description" => "Descrição"},
            "en" => %{"title" => "Strong Week", "description" => "Daily"}
          }
        })

      assert {:ok, _} =
               TeamContent.apply(ctx.identity, %{"templates" => [template], "plans" => [item]})

      assert [{"en", _, "major scale"}, {"pt", _, "escala acao"}] =
               Enum.sort(template_texts("loc-template"))

      assert [{"en", _, _, "strong week daily"}, {"pt", _, _, "semana acao descricao"}] =
               Enum.sort(plan_texts("loc-plan"))

      for {_lang, name, key} <- template_texts("loc-template"),
          do: assert(key == NameKey.normalize(name))
    end

    test "a re-push after a name or title change updates them", ctx do
      template = template_attrs(%{key: "loc-template-2", texts: %{"pt" => %{"name" => "Antes"}}})
      item = plan_input(%{key: "loc-plan-2", template: "loc-template-2"})
      body = %{"templates" => [template], "plans" => [item]}
      assert {:ok, _} = TeamContent.apply(ctx.identity, body)

      template = put_in(template, ["texts", "pt", "name"], "Depois")
      item = put_in(item, ["texts", "en", "title"], "Renamed Title")

      assert {:ok, _} =
               TeamContent.apply(ctx.identity, %{
                 body
                 | "templates" => [template],
                   "plans" => [item]
               })

      assert [{"pt", "Depois", "depois"}] = template_texts("loc-template-2")

      assert {"en", "Renamed Title", _, search} =
               Enum.find(plan_texts("loc-plan-2"), &(elem(&1, 0) == "en"))

      assert search =~ "renamed title"
    end

    test "the generated search document follows search_text", ctx do
      item = plan_input(%{key: "loc-plan-3", template: ctx.template})
      assert {:ok, _} = TeamContent.apply(ctx.identity, %{"plans" => [item]})

      assert Repo.one(
               from t in ReadyPlanText,
                 join: p in ReadyPlan,
                 on: p.id == t.gallery_plan_id,
                 where:
                   p.team_key == "loc-plan-3" and t.language == "en" and
                     fragment("? @@ to_tsquery('simple', 'plan:*')", t.search_document),
                 select: count()
             ) == 1
    end
  end
end
