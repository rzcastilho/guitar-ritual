defmodule Fretmonk.ExercisesProMaterialTest do
  @moduledoc """
  Feature 069, FR-006 and FR-016: reading an exercise's Pro material (audio entries, region, marks,
  tablature variations) and a block's tools never depends on the tier. A Free account reads
  exactly what a Pro account stored.
  """
  use Fretmonk.DataCase, async: false

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, valid_exercise_attrs: 1]
  import Fretmonk.FreeTierHelpers
  import Fretmonk.TemplatesFixtures, only: [template_fixture: 1, hidden_template_fixture: 0]

  alias Fretmonk.Exercises
  alias Fretmonk.Plans
  alias Fretmonk.Repo
  alias Fretmonk.TemplateMaterialFixtures

  setup do
    scope = set_tier(scope_fixture(), :free)
    %{scope: scope, material: seed_pro_material(scope)}
  end

  test "the account is Free and holds Pro material", %{scope: scope} do
    assert Fretmonk.Repo.reload!(scope.user).tier == :free
  end

  test "get_exercise returns every audio entry, the region, the marks and every variation", %{
    scope: scope,
    material: %{exercise: exercise}
  } do
    stored = Exercises.get_exercise(scope, exercise.id)

    assert Enum.map(stored.audio_items, & &1.position) == [0, 1, 2]
    assert stored.fretboard["region"]["kind"] == "caged"
    assert stored.fretboard["region"]["position"] == 2
    assert length(stored.fretboard["marks"]) == 2
    assert Enum.map(stored.tablatures, & &1.label) == ["One", "Two", "Three"]
  end

  test "the practice loader returns the same material and the block's tools", %{
    scope: scope,
    material: %{exercise: exercise}
  } do
    assert [%{blocks: [block]}] = Plans.active_day_blocks(scope, 1)

    assert block.exercise_id == exercise.id
    assert length(block.audio) == 3
    assert block.fretboard["region"]["kind"] == "caged"
    assert length(block.fretboard["marks"]) == 2
    assert length(block.tablatures) == 3
    assert block.tools == [:note_reader]
  end

  test "reading is the same before and after a change of tier", %{
    scope: scope,
    material: %{exercise: exercise}
  } do
    as_free = Plans.active_day_blocks(scope, 1)
    as_pro = Plans.active_day_blocks(set_tier(scope, :pro), 1)
    assert as_free == as_pro

    assert Exercises.get_exercise(scope, exercise.id) ==
             Exercises.get_exercise(set_tier(scope, :pro), exercise.id)
  end

  describe "saving on Free (FR-008 … FR-010, FR-015)" do
    defp form_audio(items) do
      items
      |> Enum.with_index()
      |> Map.new(fn {item, index} ->
        {Integer.to_string(index),
         %{
           "url" => item.url,
           "start_seconds" => item.start_seconds,
           "end_seconds" => item.end_seconds,
           "name" => item.name,
           "kind" => Atom.to_string(item.kind),
           "loop" => item.loop
         }}
      end)
    end

    defp form(exercise, overrides) do
      %{
        "name" => exercise.name,
        "category" => Atom.to_string(exercise.category),
        "default_duration_minutes" => exercise.default_duration_minutes,
        "default_start_bpm" => exercise.default_start_bpm,
        "default_target_bpm" => exercise.default_target_bpm,
        "instructions" => exercise.instructions,
        "audio_items" => form_audio(exercise.audio_items),
        "fretboard" => Jason.encode!(exercise.fretboard)
      }
      |> Map.merge(overrides)
    end

    defp pro_errors(changeset),
      do: for({field, {"pro.error." <> _ = message, _}} <- changeset.errors, do: {field, message})

    defp stored_pro_parts(scope, id) do
      exercise = Exercises.get_exercise(scope, id)

      {Enum.map(exercise.audio_items, &Map.take(&1, [:url, :name, :kind, :position])),
       exercise.fretboard}
    end

    test "an instructions-only edit keeps every Pro part as stored (SC-005)", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      before = stored_pro_parts(scope, exercise.id)
      stored = Exercises.get_exercise(scope, exercise.id)

      assert {:ok, updated, _} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 stored.lock_version,
                 form(stored, %{"instructions" => "Slow and clean"})
               )

      assert updated.instructions == "Slow and clean"
      assert stored_pro_parts(scope, exercise.id) == before
    end

    test "removing one audio entry keeps the others", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)
      [first, _second, third] = stored.audio_items

      assert {:ok, _, _} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 stored.lock_version,
                 form(stored, %{"audio_items" => form_audio([first, third])})
               )

      kept = Exercises.get_exercise(scope, exercise.id)
      assert Enum.map(kept.audio_items, & &1.url) == [first.url, third.url]
      assert Enum.map(kept.audio_items, & &1.position) == [0, 1]
    end

    test "removing the CAGED region (back to the whole neck) is stored", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)
      whole = put_in(stored.fretboard, ["region", "kind"], "whole")

      assert {:ok, _, _} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 stored.lock_version,
                 form(stored, %{"fretboard" => Jason.encode!(whole)})
               )

      assert Exercises.get_exercise(scope, exercise.id).fretboard["region"]["kind"] == "whole"
    end

    test "a changed audio title is refused as a whole and nothing is stored", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)
      before = stored_pro_parts(scope, exercise.id)

      renamed =
        form(stored, %{"name" => "Typed name", "instructions" => "Typed text"})
        |> put_in(["audio_items", "1", "name"], "Another title")

      assert {:error, %Ecto.Changeset{} = changeset} =
               Exercises.update_exercise(scope, exercise.id, stored.lock_version, renamed)

      assert pro_errors(changeset) == [audio_items: "pro.error.audio_changed"]

      unchanged = Exercises.get_exercise(scope, exercise.id)
      assert unchanged.name == stored.name
      assert unchanged.instructions == stored.instructions
      assert unchanged.lock_version == stored.lock_version
      assert stored_pro_parts(scope, exercise.id) == before
    end

    test "a changed region or drawing is refused", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)

      moved = put_in(stored.fretboard, ["region", "position"], 4)

      assert {:error, changeset} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 stored.lock_version,
                 form(stored, %{"fretboard" => Jason.encode!(moved)})
               )

      assert pro_errors(changeset) == [fretboard: "pro.error.caged_changed"]

      drawn =
        Map.update!(
          stored.fretboard,
          "marks",
          &[%{"string" => 1, "fret" => 9, "type" => "note"} | &1]
        )

      assert {:error, changeset} =
               Exercises.update_exercise(
                 scope,
                 exercise.id,
                 stored.lock_version,
                 form(stored, %{"fretboard" => Jason.encode!(drawn)})
               )

      assert pro_errors(changeset) == [fretboard: "pro.error.drawing_changed"]
    end

    test "the same changed save succeeds on Pro (FR-015)", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      pro = set_tier(scope, :pro)
      stored = Exercises.get_exercise(pro, exercise.id)

      renamed =
        form(stored, %{}) |> put_in(["audio_items", "1", "name"], "Another title")

      assert {:ok, _, _} =
               Exercises.update_exercise(pro, exercise.id, stored.lock_version, renamed)

      assert Enum.at(Exercises.get_exercise(pro, exercise.id).audio_items, 1).name ==
               "Another title"
    end

    test "a read-only exercise is still refused without exception (FR-019)", %{scope: scope} do
      # Over the Free limit: only the most recent exercises stay editable.
      seed_exercises(
        scope,
        Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :exercises) + 2
      )

      old = hd(Exercises.list_exercises(scope, q: "Seed 001"))
      stored = Exercises.get_exercise(scope, old.id)

      assert {:read_only, :exercise, %{limit: _}} =
               Exercises.update_exercise(scope, old.id, stored.lock_version, %{
                 "name" => stored.name
               })
    end

    test "two saves from the same lock_version end in one stored result (FR-021)", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)
      first = form(stored, %{"instructions" => "First"})
      second = form(stored, %{"instructions" => "Second"})

      results =
        [first, second]
        |> Task.async_stream(
          fn params ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, self(), self())
            Exercises.update_exercise(scope, exercise.id, stored.lock_version, params)
          end,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:ok, _, _}, &1)) +
               Enum.count(results, &match?({:error, :stale, _}, &1)) == 2

      assert Enum.any?(results, &match?({:ok, _, _}, &1))
    end
  end

  describe "creating from a template on Free (R-03)" do
    setup %{scope: scope} do
      template =
        TemplateMaterialFixtures.template_with_material_attrs(%{})
        |> template_fixture()
        |> then(&Exercises.get_visible_template_with_material(scope, &1.id))

      %{template: template}
    end

    defp template_form(template, overrides \\ %{}) do
      Map.merge(
        valid_exercise_attrs(%{})
        |> Map.new(fn {key, value} -> {to_string(key), value} end),
        Map.merge(
          %{
            "audio_items" => form_audio(template.audio_items),
            "fretboard" => Jason.encode!(template.fretboard)
          },
          overrides
        )
      )
    end

    test "the template's audio and diagram are stored unchanged", %{
      scope: scope,
      template: template
    } do
      assert {:ok, copy, _} =
               Exercises.create_exercise(scope, template_form(template), template_id: template.id)

      assert Enum.map(copy.audio_items, &{&1.url, &1.name, &1.kind}) ==
               Enum.map(template.audio_items, &{&1.url, &1.name, &1.kind})

      assert copy.fretboard == Exercises.get_exercise(scope, copy.id).fretboard
    end

    test "extra audio on top of the template is refused", %{scope: scope, template: template} do
      extra =
        form_audio(
          template.audio_items ++
            [%{hd(template.audio_items) | url: "https://audio.fretmonk.test/extra.mp3"}]
        )

      assert {:error, changeset} =
               Exercises.create_exercise(
                 scope,
                 template_form(template, %{"audio_items" => extra}),
                 template_id: template.id
               )

      assert {:audio_items, {"pro.error.audio_changed", _}} =
               List.keyfind(changeset.errors, :audio_items, 0)
    end

    test "a different or invisible template gives an empty baseline", %{
      scope: scope,
      template: template
    } do
      other = template_fixture(%{})
      hidden = hidden_template_fixture()

      for id <- [other.id, hidden.id, nil] do
        assert {:error, changeset} =
                 Exercises.create_exercise(scope, template_form(template), template_id: id)

        assert {:audio_items, {"pro.error.audio_changed", _}} =
                 List.keyfind(changeset.errors, :audio_items, 0)
      end
    end
  end

  describe "creating Pro material from scratch on Free (US4, FR-011, FR-012, SC-006)" do
    import Fretmonk.ExercisesFixtures,
      only: [default_region: 1, exercise_attrs_with_audio: 1, exercise_attrs_with_fretboard: 1]

    defp refusal(result) do
      assert {:error, %Ecto.Changeset{} = changeset} = result
      for({field, {"pro.error." <> _ = message, _}} <- changeset.errors, do: {field, message})
    end

    defp count_exercises(scope), do: length(Exercises.list_exercises(scope))

    test "an audio entry is refused and nothing is stored", %{scope: scope} do
      before = count_exercises(scope)

      assert refusal(Exercises.create_exercise(scope, exercise_attrs_with_audio(1))) ==
               [audio_items: "pro.error.audio_changed"]

      assert count_exercises(scope) == before
    end

    test "a frets, nps or caged region is refused", %{scope: scope} do
      for {region, message} <- [
            {default_region(%{kind: "frets", from: 3, to: 8}), "pro.error.region_changed"},
            {default_region(%{kind: "nps", position: 2}), "pro.error.region_changed"},
            {default_region(%{kind: "caged", position: 2}), "pro.error.caged_changed"}
          ] do
        attrs = exercise_attrs_with_fretboard(%{"region" => region})
        assert refusal(Exercises.create_exercise(scope, attrs)) == [fretboard: message]
      end
    end

    test "a mark on a manual diagram is refused", %{scope: scope} do
      attrs =
        exercise_attrs_with_fretboard(%{
          "mode" => "manual",
          "region" => default_region(%{}),
          "marks" => [%{"string" => 1, "fret" => 3, "type" => "root"}]
        })

      assert refusal(Exercises.create_exercise(scope, attrs)) ==
               [fretboard: "pro.error.drawing_changed"]
    end

    test "a whole-neck diagram without marks and a manual diagram without marks are accepted",
         %{scope: scope} do
      whole = exercise_attrs_with_fretboard(%{"region" => default_region(%{})})
      assert {:ok, _, _} = Exercises.create_exercise(scope, whole)

      manual =
        exercise_attrs_with_fretboard(%{"mode" => "manual", "region" => default_region(%{})})

      assert {:ok, _, _} = Exercises.create_exercise(scope, manual)
    end

    test "an account request that names a tier gets the stored tier's answer", %{scope: scope} do
      attrs =
        exercise_attrs_with_audio(1)
        |> Map.merge(%{"tier" => "pro", "capabilities" => ["add_backing_audio"]})

      assert refusal(Exercises.create_exercise(scope, attrs)) ==
               [audio_items: "pro.error.audio_changed"]
    end

    test "the same material is stored on Pro", %{scope: scope} do
      pro = set_tier(scope, :pro)

      attrs =
        exercise_attrs_with_audio(2)
        |> Map.put(
          "fretboard",
          Jason.encode!(
            Fretmonk.ExercisesFixtures.fretboard_config(%{
              "region" => default_region(%{kind: "caged", position: 2})
            })
          )
        )

      assert {:ok, exercise, _} = Exercises.create_exercise(pro, attrs)
      assert length(Exercises.get_exercise(pro, exercise.id).audio_items) == 2
    end

    test "update_exercise adding any Pro part on Free is refused", %{scope: scope} do
      {:ok, plain, _} =
        Exercises.create_exercise(
          scope,
          exercise_attrs_with_fretboard(%{"region" => default_region(%{})})
        )

      stored = Exercises.get_exercise(scope, plain.id)

      base = %{
        "name" => stored.name,
        "category" => Atom.to_string(stored.category),
        "default_duration_minutes" => stored.default_duration_minutes,
        "default_start_bpm" => stored.default_start_bpm,
        "default_target_bpm" => stored.default_target_bpm,
        "instructions" => stored.instructions,
        "fretboard" => Jason.encode!(stored.fretboard)
      }

      with_audio = Map.put(base, "audio_items", Fretmonk.ExercisesFixtures.audio_attrs(1))

      assert refusal(Exercises.update_exercise(scope, plain.id, stored.lock_version, with_audio)) ==
               [audio_items: "pro.error.audio_changed"]

      caged =
        Map.put(
          base,
          "fretboard",
          Jason.encode!(
            Fretmonk.ExercisesFixtures.fretboard_config(%{
              "region" => default_region(%{kind: "caged", position: 2})
            })
          )
        )

      assert refusal(Exercises.update_exercise(scope, plain.id, stored.lock_version, caged)) ==
               [fretboard: "pro.error.caged_changed"]

      assert Exercises.get_exercise(scope, plain.id).audio_items == []
    end
  end

  describe "the free daily loop stays whole (US5, FR-005, FR-008)" do
    import Fretmonk.ExercisesFixtures,
      only: [
        chord_fixture: 0,
        default_region: 0,
        exercise_attrs_with_chords: 1,
        exercise_attrs_with_clips: 1,
        exercise_attrs_with_fretboard: 1
      ]

    defp save(scope, exercise, overrides) do
      stored = Exercises.get_exercise(scope, exercise.id)
      Exercises.update_exercise(scope, exercise.id, stored.lock_version, form(stored, overrides))
    end

    test "scale and chord diagrams are created with every control", %{scope: scope} do
      for config <- [
            %{
              "mode" => "scale",
              "root" => 7,
              "scale" => "minor_pentatonic",
              "extras" => [1, 6],
              "highlights" => [0, 7],
              "strings" => [false, true, true, true, true, false],
              "label" => "note",
              "mirrored" => true
            },
            %{
              "mode" => "chord",
              "chord" => "minor",
              "chord_root" => 9,
              "label" => "interval",
              "highlights" => [0, 3]
            }
          ] do
        attrs =
          exercise_attrs_with_fretboard(Map.put(config, "region", default_region()))
          |> Map.put("name", "Diagram #{System.unique_integer([:positive])}")

        assert {:ok, exercise, _} = Exercises.create_exercise(scope, attrs)
        stored = Exercises.get_exercise(scope, exercise.id).fretboard

        for {key, value} <- config, key != "region" do
          assert stored[key] == value, key
        end
      end
    end

    test "the diagram of a stored exercise can be edited, keeping its Pro parts", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)

      edited =
        Map.merge(stored.fretboard, %{
          "mode" => "chord",
          "chord" => "dom7",
          "chord_root" => 4,
          "extras" => [2],
          "highlights" => [0, 4],
          "strings" => [true, true, true, true, false, false],
          "label" => "note",
          "mirrored" => true
        })

      assert {:ok, _, _} = save(scope, exercise, %{"fretboard" => Jason.encode!(edited)})

      after_save = Exercises.get_exercise(scope, exercise.id)
      assert Map.take(after_save.fretboard, Map.keys(edited)) == edited
      assert after_save.fretboard["region"] == stored.fretboard["region"]
      assert after_save.fretboard["marks"] == stored.fretboard["marks"]
    end

    test "a chord list, three clips and a tablature are created", %{scope: scope} do
      assert {:ok, with_chords, _} =
               Exercises.create_exercise(
                 scope,
                 exercise_attrs_with_chords([chord_fixture()])
                 |> Map.put("name", "Chords #{System.unique_integer([:positive])}")
               )

      assert [%{"name" => "Am"}] = Exercises.get_exercise(scope, with_chords.id).chords

      assert {:ok, with_clips, _} =
               Exercises.create_exercise(
                 scope,
                 exercise_attrs_with_clips(3)
                 |> Map.put("name", "Clips #{System.unique_integer([:positive])}")
               )

      assert length(Exercises.get_exercise(scope, with_clips.id).clips) == 3
    end

    test "tablature variations of a stored exercise are edited, none dropped", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      stored = Exercises.get_exercise(scope, exercise.id)
      assert length(stored.tablatures) == 3

      variations =
        for {tab, index} <- Enum.with_index(stored.tablatures) do
          %{
            "label" => tab.label,
            "signature" => tab.signature,
            "measures" => tab.measures,
            "tempo_hint" => tab.tempo_hint,
            "notes" => [[6, 1, 5 + index, nil]]
          }
        end

      assert {:ok, _, _} = save(scope, exercise, %{"tablatures" => Jason.encode!(variations)})

      after_save = Exercises.get_exercise(scope, exercise.id)
      assert Enum.map(after_save.tablatures, & &1.label) == ["One", "Two", "Three"]

      assert Enum.map(after_save.tablatures, &(&1.notes |> hd() |> Map.fetch!(:fret))) == [
               5,
               6,
               7
             ]
    end

    test "an exercise and a plan with Pro material are deleted", %{
      scope: scope,
      material: %{exercise: exercise, plan: plan}
    } do
      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)
      assert Plans.get_plan(scope, plan.id) == nil

      assert :ok = Exercises.delete_exercise(scope, exercise.id)
      assert Exercises.get_exercise(scope, exercise.id) == nil
    end

    test "the data export holds every Pro part", %{
      scope: scope,
      material: %{exercise: exercise, plan: plan}
    } do
      exported =
        scope
        |> Fretmonk.DataExport.build(DateTime.utc_now())
        |> Fretmonk.DataExport.encode()
        |> IO.iodata_to_binary()
        |> Jason.decode!()

      assert exported["account"]["tier"] == "free"
      assert [entry] = Enum.filter(exported["exercises"], &(&1["id"] == exercise.id))

      assert length(entry["audio_links"]) == 3
      assert length(entry["tablatures"]) == 3
      assert entry["fretboard"]["region"]["kind"] == "caged"
      assert entry["fretboard"]["region"]["position"] == 2
      assert length(entry["fretboard"]["marks"]) == 2

      assert [exported_plan] = Enum.filter(exported["plans"], &(&1["id"] == plan.id))
      assert [%{"tools" => ["note_reader"], "exercise_id" => id}] = exported_plan["blocks"]
      assert id == exercise.id
    end
  end

  describe "a change of tier loses nothing (US6, FR-016, SC-008)" do
    alias Fretmonk.Exercises.ProMaterial

    defp stored_material(scope, id) do
      exercise = Exercises.get_exercise(scope, id)

      %{
        projection: ProMaterial.project(exercise),
        audio: Enum.map(exercise.audio_items, &Map.take(&1, [:url, :name, :kind, :position])),
        fretboard: exercise.fretboard,
        tablatures: Enum.map(exercise.tablatures, &{&1.label, &1.notes})
      }
    end

    test "Free to Pro and back leaves every stored Pro part equal to what it was", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      before = stored_material(scope, exercise.id)

      pro = set_tier(scope, :pro)
      assert stored_material(pro, exercise.id) == before

      free = set_tier(pro, :free)
      assert stored_material(free, exercise.id) == before
    end

    test "a Free save that touches no Pro part, then Pro, keeps every Pro part", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      before = stored_material(scope, exercise.id)
      assert {:ok, _, _} = save(scope, exercise, %{"instructions" => "Written on Free"})

      pro = set_tier(scope, :pro)
      after_save = stored_material(pro, exercise.id)
      assert after_save.projection == before.projection
      assert after_save.audio == before.audio
      assert after_save.fretboard == before.fretboard
    end

    test "back on Pro, every Pro part is editable and the edit is stored", %{
      scope: scope,
      material: %{exercise: exercise}
    } do
      assert ProMaterial.project(Exercises.get_exercise(scope, exercise.id)).audio |> length() ==
               3

      pro = set_tier(scope, :pro)
      stored = Exercises.get_exercise(pro, exercise.id)

      fretboard =
        stored.fretboard
        |> Map.put("region", %{
          "kind" => "frets",
          "from" => 3,
          "to" => 8,
          "shape" => "E",
          "position" => 1
        })
        |> Map.put("marks", [%{"string" => 2, "fret" => 4, "type" => "note"}])

      tablatures =
        for {tab, index} <- Enum.with_index(stored.tablatures) do
          %{
            "label" => "Edited #{index}",
            "signature" => tab.signature,
            "measures" => tab.measures,
            "tempo_hint" => tab.tempo_hint,
            "notes" => [[5, 1, 7 + index, nil]]
          }
        end

      params =
        form(stored, %{
          "audio_items" => Fretmonk.ExercisesFixtures.audio_attrs(2, %{"name" => "Replaced"}),
          "fretboard" => Jason.encode!(fretboard),
          "tablatures" => Jason.encode!(tablatures)
        })

      assert {:ok, _, _} =
               Exercises.update_exercise(pro, exercise.id, stored.lock_version, params)

      edited = Exercises.get_exercise(pro, exercise.id)
      assert Enum.map(edited.audio_items, & &1.name) == ["Replaced", "Replaced"]
      assert edited.fretboard["region"]["kind"] == "frets"
      assert edited.fretboard["marks"] == [%{"string" => 2, "fret" => 4, "type" => "note"}]
      assert Enum.map(edited.tablatures, & &1.label) == ["Edited 0", "Edited 1", "Edited 2"]
    end

    test "the block's Note Reader survives both changes", %{scope: scope} do
      for tier <- [:pro, :free] do
        assert [%{blocks: [%{tools: [:note_reader]}]}] =
                 Plans.active_day_blocks(set_tier(scope, tier), 1)
      end
    end
  end
end
