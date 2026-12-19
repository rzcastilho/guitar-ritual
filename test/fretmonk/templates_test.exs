defmodule Fretmonk.TemplatesTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.TemplateMaterialFixtures
  import Fretmonk.TemplatesFixtures

  alias Fretmonk.Exercises.{Exercise, Tablature}
  alias Fretmonk.Templates
  alias Fretmonk.Templates.{TemplateChange, TemplateText}

  defp batch(items), do: %{"templates" => items}
  defp changes(key), do: Repo.all(from c in TemplateChange, where: c.template_key == ^key)
  defp texts(exercise), do: Repo.all(from t in TemplateText, where: t.exercise_id == ^exercise.id)

  defp error_codes({:error, errors}), do: errors |> Enum.map(& &1.code) |> Enum.sort()

  describe "apply_batch/2 statuses" do
    test "loads, then reports unchanged, then updates" do
      identity = team_identity_fixture(label: "Ana Souza")
      item = template_attrs(%{"key" => "scale-a"})

      assert {:ok, [%{key: "scale-a", status: :loaded}]} =
               Templates.apply_batch(identity, batch([item]))

      assert {:ok, [%{key: "scale-a", status: :unchanged}]} =
               Templates.apply_batch(identity, batch([item]))

      changed = Map.put(item, "default_start_bpm", 70)

      assert {:ok, [%{key: "scale-a", status: :updated}]} =
               Templates.apply_batch(identity, batch([changed]))

      assert [%{identity_label: "Ana Souza", action: action1}, %{action: action2}] =
               "scale-a" |> changes() |> Enum.sort_by(& &1.inserted_at)

      assert Enum.sort([action1, action2]) == ["load", "update"]
    end

    test "results keep the request order" do
      identity = team_identity_fixture()
      a = template_attrs(%{"key" => "a-1"})
      b = template_attrs(%{"key" => "b-1"})
      {:ok, _} = Templates.apply_batch(identity, batch([b]))

      assert {:ok, [%{key: "a-1", status: :loaded}, %{key: "b-1", status: :unchanged}]} =
               Templates.apply_batch(identity, batch([a, b]))
    end

    test "names are trimmed, so a padded resend is unchanged and records nothing" do
      identity = team_identity_fixture()
      item = template_attrs(%{"key" => "trim-1"})
      {:ok, _} = Templates.apply_batch(identity, batch([item]))

      padded = put_in(item, ["texts", "pt", "name"], "  " <> item["texts"]["pt"]["name"] <> " ")

      assert {:ok, [%{status: :unchanged}]} = Templates.apply_batch(identity, batch([padded]))
      assert length(changes("trim-1")) == 1
    end

    test "update bumps lock_version and records the update; unchanged records nothing" do
      identity = team_identity_fixture()
      exercise = template_fixture(%{identity: identity})
      item = template_attrs(%{"key" => exercise.team_key, "category" => "theory"})

      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([item]))
      reloaded = Repo.get!(Exercise, exercise.id)
      assert reloaded.lock_version == exercise.lock_version + 1
      assert reloaded.category == :theory

      assert {:ok, [%{status: :unchanged}]} = Templates.apply_batch(identity, batch([item]))
      assert Repo.get!(Exercise, exercise.id).lock_version == reloaded.lock_version
      assert length(changes(exercise.team_key)) == 2
    end
  end

  describe "full replacement of languages" do
    test "languages not sent are removed" do
      identity = team_identity_fixture()
      exercise = template_fixture(%{identity: identity})
      assert length(texts(exercise)) == 2

      item =
        template_attrs(%{
          "key" => exercise.team_key,
          "texts" => %{"pt" => %{"name" => "Só português"}}
        })

      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([item]))
      assert [%{language: "pt", name: "Só português", instructions: ""}] = texts(exercise)
    end
  end

  describe "all or nothing" do
    test "any invalid item applies and records nothing, listing every problem" do
      identity = team_identity_fixture()
      good = template_attrs(%{"key" => "good-1"})

      bad =
        template_attrs(%{"key" => "bad-1", "default_duration_minutes" => 7, "category" => "jazz"})

      assert {:error, errors} = result = Templates.apply_batch(identity, batch([good, bad]))
      assert error_codes(result) == ["category_invalid", "duration_invalid"]
      assert Enum.all?(errors, &(&1.key == "bad-1" and &1.index == 1))
      refute Repo.get_by(Exercise, team_key: "good-1")
      assert changes("good-1") == []
    end
  end

  describe "chords (041)" do
    import Fretmonk.ExercisesFixtures,
      only: [chord_fixture: 0, chord_fixture: 1, barre_chord_fixture: 0]

    defp chorded(key, chords), do: template_attrs(%{"key" => key, "chords" => chords})

    test "stores chords in order; an unchanged push is a no-op, a changed list is rewritten" do
      identity = team_identity_fixture()
      item = chorded("ch-1", [chord_fixture(), barre_chord_fixture()])

      assert {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))

      assert Enum.map(Repo.get_by!(Exercise, team_key: "ch-1").chords, & &1["name"]) == [
               "Am",
               "F"
             ]

      assert {:ok, [%{status: :unchanged}]} = Templates.apply_batch(identity, batch([item]))

      changed = Map.put(item, "chords", [barre_chord_fixture(), chord_fixture()])
      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([changed]))

      assert Enum.map(Repo.get_by!(Exercise, team_key: "ch-1").chords, & &1["name"]) == [
               "F",
               "Am"
             ]
    end

    test "chords default to none and removing them is an update" do
      identity = team_identity_fixture()

      assert {:ok, [%{status: :loaded}]} =
               Templates.apply_batch(identity, batch([chorded("ch-2", [chord_fixture()])]))

      assert {:ok, [%{status: :updated}]} =
               Templates.apply_batch(identity, batch([template_attrs(%{"key" => "ch-2"})]))

      assert Repo.get_by!(Exercise, team_key: "ch-2").chords == []
    end

    test "root, variation, T finger and chord_label_mode arrive unchanged; the mode is compared" do
      identity = team_identity_fixture()

      chord =
        chord_fixture(%{
          "root" => "A",
          "variation" => "m7",
          "strings" => List.update_at(chord_fixture()["strings"], 2, &Map.put(&1, "finger", "T"))
        })

      item = Map.merge(chorded("ch-4", [chord]), %{"chord_label_mode" => "intervals"})
      assert {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))

      stored = Repo.get_by!(Exercise, team_key: "ch-4")
      assert stored.chord_label_mode == :intervals
      assert [%{"root" => "A", "variation" => "m7", "strings" => strings}] = stored.chords
      assert Enum.any?(strings, &(&1["finger"] == "T"))

      assert {:ok, [%{status: :unchanged}]} = Templates.apply_batch(identity, batch([item]))

      notes = Map.delete(item, "chord_label_mode")
      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([notes]))
      assert Repo.get_by!(Exercise, team_key: "ch-4").chord_label_mode == :notes
    end

    test "an unknown chord_label_mode is chord_label_mode_invalid" do
      identity = team_identity_fixture()
      bad = Map.put(chorded("ch-5", []), "chord_label_mode", "solfege")

      assert ["chord_label_mode_invalid"] =
               error_codes(Templates.apply_batch(identity, batch([bad])))
    end

    test "an invalid element is chords_invalid and more than twelve is chords_limit" do
      identity = team_identity_fixture()
      bad = chorded("ch-3", [%{"name" => "X"}])
      assert ["chords_invalid"] = error_codes(Templates.apply_batch(identity, batch([bad])))

      not_a_list = chorded("ch-3", "nope")

      assert ["chords_invalid"] =
               error_codes(Templates.apply_batch(identity, batch([not_a_list])))

      many = chorded("ch-3", List.duplicate(chord_fixture(), 13))
      assert ["chords_limit"] = error_codes(Templates.apply_batch(identity, batch([many])))
      assert Repo.get_by(Exercise, team_key: "ch-3") == nil
    end
  end

  describe "validation error codes" do
    setup do
      %{identity: team_identity_fixture()}
    end

    test "duration 7", %{identity: i} do
      item = template_attrs(%{"default_duration_minutes" => 7})
      assert ["duration_invalid"] = error_codes(Templates.apply_batch(i, batch([item])))
    end

    test "tempo 241 and 39, start and target", %{identity: i} do
      item = template_attrs(%{"default_start_bpm" => 39, "default_target_bpm" => 241})

      assert ["tempo_invalid", "tempo_invalid"] =
               error_codes(Templates.apply_batch(i, batch([item])))
    end

    test "category jazz", %{identity: i} do
      item = template_attrs(%{"category" => "jazz"})
      assert ["category_invalid"] = error_codes(Templates.apply_batch(i, batch([item])))
    end

    test "blank pt name", %{identity: i} do
      item = template_attrs(%{"texts" => %{"pt" => %{"name" => "   "}}})
      assert ["name_required"] = error_codes(Templates.apply_batch(i, batch([item])))
    end

    test "name too long", %{identity: i} do
      item = template_attrs(%{"texts" => %{"pt" => %{"name" => String.duplicate("a", 101)}}})
      assert ["name_too_long"] = error_codes(Templates.apply_batch(i, batch([item])))
    end

    test "instructions too long", %{identity: i} do
      item =
        template_attrs(%{
          "texts" => %{"pt" => %{"name" => "x", "instructions" => String.duplicate("a", 10_001)}}
        })

      assert ["instructions_too_long"] = error_codes(Templates.apply_batch(i, batch([item])))
    end

    test "language es is unsupported", %{identity: i} do
      item = template_attrs(%{"texts" => %{"pt" => %{"name" => "x"}, "es" => %{"name" => "y"}}})

      assert {:error, [%{field: "texts.es", code: "language_unsupported", message: message}]} =
               Templates.apply_batch(i, batch([item]))

      assert message =~ "es"
    end

    test "texts missing or empty", %{identity: i} do
      for texts <- [nil, %{}] do
        item = template_attrs(%{"texts" => texts})
        assert ["texts_required"] = error_codes(Templates.apply_batch(i, batch([item])))
      end
    end

    test "key Chromatic_1 is invalid and reported by index", %{identity: i} do
      item = template_attrs(%{"key" => "Chromatic_1"})

      assert {:error, [%{key: nil, index: 0, field: "key", code: "key_invalid"}]} =
               Templates.apply_batch(i, batch([item]))
    end

    test "duplicate key in the request", %{identity: i} do
      item = template_attrs(%{"key" => "dup-1"})
      assert ["key_duplicate"] = error_codes(Templates.apply_batch(i, batch([item, item])))
    end

    test "unknown fields", %{identity: i} do
      item = template_attrs(%{"colour" => "red"})

      assert {:error, [%{field: "colour", code: "field_unknown"}]} =
               Templates.apply_batch(i, batch([item]))
    end

    test "empty or missing templates, and oversized batches", %{identity: i} do
      assert ["templates_required"] = error_codes(Templates.apply_batch(i, %{}))
      assert ["templates_required"] = error_codes(Templates.apply_batch(i, batch([])))

      items = for n <- 1..201, do: template_attrs(%{"key" => "k-#{n}"})
      assert ["batch_too_large"] = error_codes(Templates.apply_batch(i, batch(items)))
    end

    test "errors never echo submitted text", %{identity: i} do
      secret = "SEGREDO-#{String.duplicate("x", 101)}"
      item = template_attrs(%{"texts" => %{"pt" => %{"name" => secret}}})
      {:error, errors} = Templates.apply_batch(i, batch([item]))
      refute inspect(errors) =~ "SEGREDO"
    end
  end

  describe "display copy and listed" do
    test "pt text is the display copy and lists the template" do
      exercise = template_fixture(%{"key" => "pt-1"})
      assert exercise.listed
      assert exercise.name =~ "Modelo"
      assert exercise.name_key == String.downcase(exercise.name)
      assert exercise.user_id == nil
      assert Exercise.origin(exercise) == :template
    end

    test "en-only template is unlisted and shows the en copy" do
      exercise = hidden_template_fixture()
      refute exercise.listed
      assert exercise.name =~ "Hidden"
    end

    test "update dropping pt unlists but keeps the last pt copy" do
      identity = team_identity_fixture()
      exercise = template_fixture(%{identity: identity})

      item =
        template_attrs(%{
          "key" => exercise.team_key,
          "texts" => %{"en" => %{"name" => "Only en"}}
        })

      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([item]))
      reloaded = Repo.get!(Exercise, exercise.id)
      refute reloaded.listed
      assert reloaded.name == exercise.name
      assert reloaded.instructions == exercise.instructions
    end

    test "update adding pt lists a hidden template" do
      identity = team_identity_fixture()
      exercise = hidden_template_fixture(%{identity: identity})

      item =
        template_attrs(%{
          "key" => exercise.team_key,
          "texts" => %{"pt" => %{"name" => "Agora em pt"}}
        })

      {:ok, _} = Templates.apply_batch(identity, batch([item]))
      reloaded = Repo.get!(Exercise, exercise.id)
      assert reloaded.listed
      assert reloaded.name == "Agora em pt"
      assert reloaded.name_key == "agora em pt"
    end
  end

  describe "update reaches the library" do
    test "list_library/2 shows the new text while a customized copy keeps the old" do
      scope = Fretmonk.ExercisesFixtures.scope_fixture()
      identity = team_identity_fixture()
      template = template_fixture(%{identity: identity})

      {:ok, copy, _} =
        Fretmonk.Exercises.create_exercise(scope, %{
          name: template.name,
          category: template.category,
          default_duration_minutes: 10,
          default_start_bpm: 60,
          default_target_bpm: 100,
          instructions: template.instructions
        })

      item =
        template_attrs(%{
          "key" => template.team_key,
          "texts" => %{"pt" => %{"name" => "Renomeado", "instructions" => "Novo texto"}}
        })

      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([item]))

      library = Fretmonk.Exercises.list_library(scope)

      assert %{name: "Renomeado", instructions: "Novo texto"} =
               Enum.find(library, &(&1.id == template.id))

      assert %{name: name, instructions: instructions} = Enum.find(library, &(&1.id == copy.id))
      assert name == template.name
      assert instructions == template.instructions
    end
  end

  describe "concurrency" do
    test "concurrent loads of the same key serialize into one template" do
      identity = team_identity_fixture()
      item = template_attrs(%{"key" => "race-1"})
      parent = self()

      statuses =
        1..4
        |> Task.async_stream(
          fn _ ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, self())
            {:ok, [%{status: status}]} = Templates.apply_batch(identity, batch([item]))
            status
          end,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, status} -> status end)

      assert Enum.count(statuses, &(&1 == :loaded)) == 1
      assert Enum.count(statuses, &(&1 == :unchanged)) == 3
      assert length(changes("race-1")) == 1
    end
  end

  describe "apply_items/2" do
    test "applies validated items inside the caller's transaction" do
      identity = team_identity_fixture()

      {:ok, items} =
        Templates.Input.validate_batch(batch([template_attrs(%{"key" => "items-1"})]))

      assert {:ok, [%{key: "items-1", status: :loaded}]} =
               Repo.transaction(fn -> Templates.apply_items(identity, items) end)

      assert Repo.get_by!(Exercise, team_key: "items-1").listed
      assert length(changes("items-1")) == 1
    end

    test "rolls back with the caller's transaction" do
      identity = team_identity_fixture()

      {:ok, items} =
        Templates.Input.validate_batch(batch([template_attrs(%{"key" => "items-2"})]))

      assert {:error, :stop} =
               Repo.transaction(fn ->
                 Templates.apply_items(identity, items)
                 Repo.rollback(:stop)
               end)

      refute Repo.get_by(Exercise, team_key: "items-2")
      assert changes("items-2") == []
    end

    test "reports unchanged items without a record" do
      identity = team_identity_fixture()
      item = template_attrs(%{"key" => "items-3"})
      {:ok, items} = Templates.Input.validate_batch(batch([item]))

      Repo.transaction(fn -> Templates.apply_items(identity, items) end)

      assert {:ok, [%{status: :unchanged}]} =
               Repo.transaction(fn -> Templates.apply_items(identity, items) end)

      assert length(changes("items-3")) == 1
    end
  end

  describe "visible_keys/1" do
    test "returns only the keys of listed templates" do
      listed = template_fixture()
      hidden = hidden_template_fixture()

      keys = Templates.visible_keys([listed.team_key, hidden.team_key, "absent-key"])

      assert MapSet.equal?(keys, MapSet.new([listed.team_key]))
    end

    test "is empty for an empty list" do
      assert Templates.visible_keys([]) == MapSet.new()
    end
  end

  describe "apply_batch/2 after the refactor" do
    test "keeps the 009 result shape and error shape" do
      identity = team_identity_fixture()

      assert {:ok, [%{key: "shape-1", status: :loaded}]} =
               Templates.apply_batch(identity, batch([template_attrs(%{"key" => "shape-1"})]))

      assert {:error, [%{code: "templates_required"}]} = Templates.apply_batch(identity, %{})
    end
  end

  describe "material (033)" do
    defp stored(key) do
      Repo.get_by!(Exercise, team_key: key) |> Repo.preload([:clips, :audio_items])
    end

    test "insert and update write tuning, tablature, diagram, clips and audio" do
      identity = team_identity_fixture()
      item = template_with_material_attrs(%{"key" => "mat-1"})

      assert {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))

      exercise = stored("mat-1")
      assert exercise.tuning == :drop_d

      assert [%{label: nil, signature: "4/4", measures: 1, tempo_hint: nil, notes: notes}] =
               exercise.tablatures

      assert length(notes) == 4
      assert is_map(exercise.fretboard)

      assert Enum.map(exercise.clips, &{&1.position, &1.video_id, &1.start_seconds}) ==
               [{0, "dQw4w9WgXcQ", 30}, {1, "dQw4w9WgXcQ", 100}]

      assert [%{position: 0, kind: :backing}, %{position: 1, kind: :reference}] =
               exercise.audio_items

      changed =
        item
        |> Map.put("default_start_bpm", 70)
        |> Map.put("clips", [clip_attrs(%{"name" => "Only"})])
        |> Map.put("tuning", "half_step_down")

      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([changed]))

      exercise = stored("mat-1")
      assert exercise.tuning == :half_step_down
      assert [%{name: "Only", position: 0}] = exercise.clips
    end

    test "absent, null and empty lists remove material and absent tuning stores standard" do
      identity = team_identity_fixture()

      for {removal, n} <- Enum.with_index([%{}, nil, []], 1) do
        key = "mat-rm-#{n}"
        item = template_with_material_attrs(%{"key" => key})
        {:ok, _} = Templates.apply_batch(identity, batch([item]))

        cleared =
          item
          |> Map.put("default_start_bpm", 90 + n)
          |> Map.merge(%{"clips" => removal, "audio_items" => removal})
          |> Map.merge(%{"tablature" => removal && nil, "fretboard" => nil, "tuning" => nil})
          |> then(fn map ->
            if removal == %{},
              do: Map.drop(map, ~w(clips audio_items tablature fretboard tuning)),
              else: map
          end)

        assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([cleared]))

        exercise = stored(key)
        assert exercise.clips == []
        assert exercise.audio_items == []
        assert [%{label: nil, notes: []}] = exercise.tablatures
        assert exercise.fretboard == nil
        assert exercise.tuning == :standard
      end
    end

    test "an invalid batch writes nothing" do
      identity = team_identity_fixture()
      good = template_with_material_attrs(%{"key" => "mat-good"})
      bad = template_with_material_attrs(%{"key" => "mat-bad", "tuning" => "open_g"})

      assert {:error, [%{key: "mat-bad", field: "tuning", code: "tuning_invalid"}]} =
               Templates.apply_batch(identity, batch([good, bad]))

      refute Repo.get_by(Exercise, team_key: "mat-good")
      assert Repo.all(TemplateChange) == []
    end

    test "errors carry key, index, field, code and a fixed message" do
      identity = team_identity_fixture()

      item =
        template_with_material_attrs(%{
          "key" => "mat-err",
          "clips" => [clip_attrs(%{"url" => "SECRET"})]
        })

      assert {:error, [error]} = Templates.apply_batch(identity, batch([item]))

      assert %{key: "mat-err", index: 0, field: "clips.0.url", code: "link_invalid"} = error
      refute error.message =~ "SECRET"
    end

    test "SC-006: 200 templates with full material encode under 1 000 000 bytes and apply" do
      identity = team_identity_fixture()
      items = sc006_batch(200)

      assert byte_size(Jason.encode!(batch(items))) < 1_000_000
      assert {:ok, results} = Templates.apply_batch(identity, batch(items))
      assert length(results) == 200
      assert Enum.all?(results, &(&1.status == :loaded))
      assert [%{notes: notes}] = stored("sc006-200").tablatures
      assert length(notes) == 64
    end
  end

  describe "material change detection (033)" do
    setup do
      identity = team_identity_fixture()
      item = template_with_material_attrs(%{"key" => "det-1"})
      {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))
      %{identity: identity, item: item}
    end

    defp update_count(key), do: key |> changes() |> Enum.count(&(&1.action == "update"))

    test "a material-only difference is updated with one update record", ctx do
      changed =
        Map.update!(ctx.item, "clips", fn [first, second] ->
          [Map.put(first, "end_seconds", 96), second]
        end)

      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(ctx.identity, batch([changed]))
      assert update_count("det-1") == 1
      assert [%{end_seconds: 96} | _] = stored("det-1").clips |> Enum.sort_by(& &1.position)
    end

    test "tuning, diagram and audio differences are updates too", ctx do
      for {field, value} <- [
            {"tuning", "half_step_down"},
            {"fretboard", nil},
            {"audio_items", []}
          ] do
        changed = Map.put(ctx.item, field, value)

        assert {:ok, [%{status: :updated}]} =
                 Templates.apply_batch(ctx.identity, batch([changed]))

        {:ok, _} = Templates.apply_batch(ctx.identity, batch([ctx.item]))
      end
    end

    test "an identical push is unchanged and records nothing", ctx do
      assert {:ok, [%{status: :unchanged}]} =
               Templates.apply_batch(ctx.identity, batch([ctx.item]))

      assert update_count("det-1") == 0
      assert length(changes("det-1")) == 1
    end

    test "reordering clips is an update", ctx do
      changed = Map.update!(ctx.item, "clips", &Enum.reverse/1)
      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(ctx.identity, batch([changed]))
      assert update_count("det-1") == 1
    end

    test "another YouTube link form, a padded name and reordered tab notes are unchanged", ctx do
      resend =
        ctx.item
        |> Map.update!("clips", fn [first, second] ->
          [
            Map.merge(first, %{
              "url" => "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
              "name" => "  Shape E  "
            }),
            second
          ]
        end)
        |> Map.update!(
          "tablature",
          &Map.update!(&1, "notes", fn notes -> Enum.reverse(notes) end)
        )

      assert {:ok, [%{status: :unchanged}]} = Templates.apply_batch(ctx.identity, batch([resend]))
      assert update_count("det-1") == 0
    end
  end

  describe "tablatures (049)" do
    test "a list of labeled tablatures is stored whole, in order" do
      identity = team_identity_fixture()
      list = tablatures_attrs([%{"label" => "Up", "tempo_hint" => 80}, %{"label" => "Down"}])

      item =
        template_with_material_attrs(%{
          "key" => "tabs-1",
          "tablature" => nil,
          "tablatures" => list
        })

      assert {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))

      assert [
               %{label: "Up", tempo_hint: 80, notes: [_ | _]},
               %{label: "Down", tempo_hint: nil}
             ] = stored("tabs-1").tablatures
    end

    test "the legacy single tablature is one unlabeled tablature" do
      identity = team_identity_fixture()
      item = template_with_material_attrs(%{"key" => "tabs-legacy"})

      assert {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))
      assert [%{label: nil, tempo_hint: nil, notes: [_ | _]}] = stored("tabs-legacy").tablatures
    end

    test "both keys refuse the whole load" do
      identity = team_identity_fixture()

      item =
        template_with_material_attrs(%{"key" => "tabs-both", "tablatures" => tablatures_attrs()})

      assert {:error, [%{key: "tabs-both", code: "tablature_conflict"}]} =
               Templates.apply_batch(identity, batch([item]))

      assert Repo.get_by(Exercise, team_key: "tabs-both") == nil
    end

    test "each list problem refuses the whole batch, naming the item and the tablature" do
      identity = team_identity_fixture()
      good = template_with_material_attrs(%{"key" => "tabs-good"})

      cases = [
        {"tablature_limit", [], nil},
        {"tablature_limit", List.duplicate(%{"label" => "A"}, 9), nil},
        {"tablature_label", [%{"label" => "A"}, %{"label" => nil}], "2"},
        {"tablature_label", [%{"label" => "A"}, %{"label" => String.duplicate("x", 41)}], "2"},
        {"tablature_label_duplicate", [%{"label" => "A"}, %{"label" => " a "}], "2"},
        {"tablature_tempo_hint", [%{"label" => "A"}, %{"label" => "B", "tempo_hint" => 241}],
         "2"},
        {"tablature_invalid", [%{"label" => "A"}, %{"label" => "B", "signature" => "5/4"}], "2"}
      ]

      for {code, overrides, position} <- cases do
        bad =
          template_with_material_attrs(%{
            "key" => "tabs-bad",
            "tablature" => nil,
            "tablatures" => tablatures_attrs(overrides)
          })

        assert {:error, [%{key: "tabs-bad", code: ^code} = problem]} =
                 Templates.apply_batch(identity, batch([good, bad]))

        if position, do: assert(problem.message =~ position)
        assert Repo.get_by(Exercise, team_key: "tabs-good") == nil
        assert Repo.get_by(Exercise, team_key: "tabs-bad") == nil
      end
    end

    test "resending the same list is unchanged, a reorder is an update" do
      identity = team_identity_fixture()

      item =
        template_with_material_attrs(%{
          "key" => "tabs-order",
          "tablature" => nil,
          "tablatures" => tablatures_attrs()
        })

      assert {:ok, [%{status: :loaded}]} = Templates.apply_batch(identity, batch([item]))
      assert {:ok, [%{status: :unchanged}]} = Templates.apply_batch(identity, batch([item]))

      reordered = Map.update!(item, "tablatures", &Enum.reverse/1)
      assert {:ok, [%{status: :updated}]} = Templates.apply_batch(identity, batch([reordered]))
      assert [%{label: "Descending"}, %{label: "Ascending"}] = stored("tabs-order").tablatures
    end
  end

  describe "starter file material (033)" do
    @starter Path.expand("../../priv/content/templates.json", __DIR__)

    test "stores at least one template with tablature and diagram and no clip or audio link" do
      params = @starter |> File.read!() |> Jason.decode!()
      assert {:ok, results} = Templates.apply_batch(team_identity_fixture(), params)
      assert Enum.all?(results, &(&1.status == :loaded))

      stored_templates =
        Repo.all(
          from e in Exercise, where: not is_nil(e.team_key), preload: [:clips, :audio_items]
        )

      assert Enum.any?(stored_templates, &(Tablature.has_notes?(&1) and is_map(&1.fretboard)))

      assert Enum.any?(
               stored_templates,
               &(&1.team_key == "chromatic-1-2-3-4" and Tablature.has_notes?(&1))
             )

      assert Enum.all?(stored_templates, &(&1.clips == [] and &1.audio_items == []))
    end
  end

  describe "localize/2 (034)" do
    defp both(attrs \\ %{}), do: template_fixture(attrs)

    test "a template with an en text shows all its fields from it" do
      template = both()
      [localized] = Templates.localize([template], "en")

      assert localized.name == "Template " <> String.replace_prefix(template.name, "Modelo ", "")
      assert localized.instructions =~ "Instructions"
      assert localized.name_key == String.downcase(localized.name)
      assert localized.id == template.id
    end

    test "the source language keeps the main row" do
      template = both()
      assert [^template] = Templates.localize([template], "pt")
    end

    test "a template with no text in the language keeps every Portuguese field" do
      template =
        both(%{
          texts: %{"pt" => %{"name" => "Só em português", "instructions" => "Instrução"}}
        })

      assert [^template] = Templates.localize([template], "en")
    end

    test "fields are never mixed: an empty en instruction is not filled from Portuguese" do
      template =
        both(%{
          texts: %{
            "pt" => %{"name" => "Escala", "instructions" => "Toque devagar"},
            "en" => %{"name" => "Scale"}
          }
        })

      [localized] = Templates.localize([template], "en")
      assert localized.name == "Scale"
      assert localized.instructions == ""
    end

    test "rows that are not templates pass through untouched" do
      own = %{id: Ecto.UUID.generate(), team_key: nil, name: "Meu"}
      assert [^own] = Templates.localize([own], "en")
    end

    test "the id and name keys can be renamed" do
      template = both()
      row = %{exercise_id: template.id, exercise_name: template.name, team_key: template.team_key}

      [localized] = Templates.localize([row], "en", id: :exercise_id, name: :exercise_name)
      assert localized.exercise_name =~ "Template"
    end

    test "a single map gives a single map" do
      template = both()
      assert %Exercise{name: "Template" <> _} = Templates.localize(template, "en")
    end
  end

  describe "library name search and order on the shown name (034)" do
    import Fretmonk.AccountsFixtures
    import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

    alias Fretmonk.Exercises

    setup do
      template_fixture(%{
        texts: %{
          "pt" => %{"name" => "Zebra azul"},
          "en" => %{"name" => "Alpha scale"}
        }
      })

      template_fixture(%{
        texts: %{
          "pt" => %{"name" => "Abelha"},
          "en" => %{"name" => "Zulu picking"}
        }
      })

      %{
        pt: scope_fixture(user_fixture(locale: "pt-BR")),
        en: scope_fixture(user_fixture(locale: "en-US"))
      }
    end

    test "order follows the language shown", %{pt: pt, en: en} do
      assert Enum.map(Exercises.list_library(pt), & &1.name) == ["Abelha", "Zebra azul"]
      assert Enum.map(Exercises.list_library(en), & &1.name) == ["Alpha scale", "Zulu picking"]
    end

    test "search matches the shown name only", %{pt: pt, en: en} do
      assert [%{name: "Alpha scale"}] = Exercises.list_library(en, q: "alpha")
      assert [] = Exercises.list_library(pt, q: "alpha")
      assert [%{name: "Abelha"}] = Exercises.list_library(pt, q: "abel")
      assert %{templates: 1} = Exercises.library_counts(en, q: "alpha")
    end

    test "search is accent-insensitive on the localized key", %{en: en} do
      template_fixture(%{
        texts: %{"pt" => %{"name" => "Ritmo"}, "en" => %{"name" => "Rhythm Étude"}}
      })

      assert [%{name: "Rhythm Étude"}] = Exercises.list_library(en, q: "etude")
    end
  end

  describe "identify/1 (040)" do
    defp token_of(identity_fun \\ & &1) do
      {:ok, identity, token} = Templates.grant_identity("moderator")
      {identity_fun.(identity), token}
    end

    defp expire(identity),
      do:
        Repo.update_all(from(i in Templates.TeamIdentity, where: i.id == ^identity.id),
          set: [expires_at: DateTime.add(DateTime.utc_now(), -60, :second)]
        )

    test "a valid token is the identity" do
      {identity, token} = token_of()
      assert {:ok, found} = Templates.identify(["Bearer " <> token])
      assert found.id == identity.id
    end

    test "missing credentials" do
      {_identity, token} = token_of()

      for headers <- [
            [],
            ["Bearer " <> token, "Bearer " <> token],
            ["Basic " <> token],
            ["bearer " <> token],
            ["Bearer "],
            ["Bearer abc123"],
            ["Bearer grt_" <> String.duplicate("a", 200)],
            nil
          ] do
        assert Templates.identify(headers) == {:error, :missing_credential}
      end
    end

    test "an unknown token is invalid" do
      assert Templates.identify(["Bearer grt_unknown"]) == {:error, :invalid_credential}
    end

    test "an expired token is invalid" do
      {identity, token} = token_of()
      expire(identity)
      assert Templates.identify(["Bearer " <> token]) == {:error, :invalid_credential}
    end

    test "a revoked token is revoked, also when expired" do
      {identity, token} = token_of()
      assert :ok = Templates.revoke_identity(identity.id)
      assert Templates.identify(["Bearer " <> token]) == {:error, :revoked_credential}
      expire(identity)
      assert Templates.identify(["Bearer " <> token]) == {:error, :revoked_credential}
    end

    test "authenticate/1 results are unchanged" do
      {identity, token} = token_of()
      assert {:ok, %{id: id}} = Templates.authenticate(token)
      assert id == identity.id
      assert Templates.authenticate("grt_unknown") == :error
      assert Templates.authenticate("") == :error
      assert Templates.authenticate(nil) == :error
      assert Templates.authenticate(String.duplicate("a", 201)) == :error
      expire(identity)
      assert Templates.authenticate(token) == :error
    end
  end
end
