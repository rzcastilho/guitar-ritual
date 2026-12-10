defmodule GuitarRitual.TemplatesTest do
  use GuitarRitual.DataCase, async: true

  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Exercises.Exercise
  alias GuitarRitual.Templates
  alias GuitarRitual.Templates.{TemplateChange, TemplateText}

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

    test "display_language/0 is pt" do
      assert Templates.display_language() == "pt"
    end
  end

  describe "update reaches the library" do
    test "list_library/2 shows the new text while a customized copy keeps the old" do
      scope = GuitarRitual.ExercisesFixtures.scope_fixture()
      identity = team_identity_fixture()
      template = template_fixture(%{identity: identity})

      {:ok, copy, _} =
        GuitarRitual.Exercises.create_exercise(scope, %{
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

      library = GuitarRitual.Exercises.list_library(scope)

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
end
