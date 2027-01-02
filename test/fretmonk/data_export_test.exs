defmodule Fretmonk.DataExportTest do
  use Fretmonk.DataCase, async: false

  import Fretmonk.DataExportFixtures
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  alias Fretmonk.DataExport
  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  @now ~U[2026-12-12 23:59:58Z]

  setup do
    scope = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())
    seeded = full_account_fixture(scope)
    %{scope: scope, seeded: seeded}
  end

  defp export(scope) do
    scope
    |> DataExport.build(@now)
    |> DataExport.encode()
    |> IO.iodata_to_binary()
  end

  defp decode(json), do: Jason.decode!(json)

  test "the document has the sections in contract order", %{scope: scope} do
    json = export(scope)
    assert %Jason.OrderedObject{values: values} = Jason.decode!(json, objects: :ordered_objects)

    assert Keyword.keys(Enum.map(values, fn {k, v} -> {String.to_atom(k), v} end)) ==
             ~w(format_version generated_at account exercises plans publications tempo_log sessions billing)a
  end

  test "lists everything the user owns", %{scope: scope, seeded: seeded} do
    doc = scope |> export() |> decode()

    assert doc["format_version"] == 3
    assert doc["generated_at"] == "2026-12-12T23:59:58Z"
    ids = MapSet.new(doc["exercises"], & &1["id"])
    assert Enum.all?(Map.values(seeded.exercises), &MapSet.member?(ids, &1.id))
    assert length(doc["plans"]) == 3
    assert Enum.all?(doc["plans"], &(&1["blocks"] != []))
    assert length(doc["tempo_log"]) == 3
    assert length(doc["sessions"]) == 3

    account = doc["account"]
    assert account["email"] == scope.user.email
    refute Map.has_key?(account, "provider_uid")
    refute Map.has_key?(account, "sign_in_provider")
    assert [%{"kind" => "google", "email" => email}] = account["sign_in_methods"]
    assert email == scope.user.email
  end

  describe "publications" do
    import Fretmonk.PublicationsFixtures
    import Ecto.Query, only: [from: 2]

    test "is empty without a publication", %{scope: scope} do
      assert scope |> export() |> decode() |> Map.fetch!("publications") == []
    end

    test "lists the user's publications of any status with their reach", %{scope: scope} do
      public_plan = publishable_plan_fixture(scope)
      older_plan = publishable_plan_fixture(scope)
      withdrawn_plan = publishable_plan_fixture(scope)
      public = publication_fixture(scope, public_plan)
      older = publication_fixture(scope, older_plan)
      withdrawn = publication_fixture(scope, withdrawn_plan)

      Repo.update_all(from(p in Fretmonk.Publications.Publication, where: p.id == ^older.id),
        set: [reach: :signed_in, made_public_at: nil]
      )

      {:ok, _} = Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), withdrawn_plan.id)

      other = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())
      _foreign = publication_fixture(other, publishable_plan_fixture(other))

      rows = scope |> export() |> decode() |> Map.fetch!("publications")
      assert length(rows) == 3
      by_id = Map.new(rows, &{&1["id"], &1})

      assert Enum.sort(Map.keys(by_id["#{public.id}"])) ==
               ~w(id made_public_at published_at reach status title)

      assert %{"reach" => "public", "status" => "published", "made_public_at" => made} =
               by_id[public.id]

      assert made =~ ~r/\A\d{4}-\d{2}-\d{2}T/

      assert %{"reach" => "signed_in", "made_public_at" => nil, "status" => "published"} =
               by_id[older.id]

      assert %{"reach" => "public", "status" => "withdrawn_by_author"} = by_id[withdrawn.id]
      assert by_id[public.id]["title"] == public.title
    end
  end

  describe "account tier" do
    defp account_keys(scope) do
      json = export(scope)
      assert %Jason.OrderedObject{values: values} = Jason.decode!(json, objects: :ordered_objects)
      assert {_, %Jason.OrderedObject{values: account}} = List.keyfind(values, "account", 0)
      Enum.map(account, &elem(&1, 0))
    end

    test "states the stored tier, pro for a default account", %{scope: scope} do
      doc = scope |> export() |> decode()
      assert doc["account"]["tier"] == "pro"
      assert doc["format_version"] == 3
    end

    test "states free for an account set to Free", %{scope: scope} do
      {1, _} =
        Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
          set: [tier: :free]
        )

      free_scope = scope_fixture(Repo.get!(Fretmonk.Accounts.User, scope.user.id))
      doc = free_scope |> export() |> decode()
      assert doc["account"]["tier"] == "free"
      assert doc["format_version"] == 3
    end

    test "places tier after sign_in_methods and before created_at", %{scope: scope} do
      keys = account_keys(scope)

      assert keys ==
               ~w(name email photo_url language theme session_end_animation sign_in_methods tier created_at reminders)
    end

    test "everything else is unchanged for the same data and clock", %{scope: scope} do
      doc = scope |> export() |> decode()
      {_tier, account} = Map.pop(doc["account"], "tier")

      assert Map.keys(account) |> Enum.sort() ==
               ~w(created_at email language name photo_url reminders session_end_animation sign_in_methods theme)

      assert account["email"] == scope.user.email
      assert [%{"kind" => "google"}] = account["sign_in_methods"]
      assert doc["generated_at"] == "2026-12-12T23:59:58Z"

      assert Map.keys(doc) |> Enum.sort() ==
               ~w(account billing exercises format_version generated_at plans publications sessions tempo_log)
    end
  end

  test "excludes the soft-deleted tempo entry", %{scope: scope, seeded: seeded} do
    doc = scope |> export() |> decode()
    refute Enum.any?(doc["tempo_log"], &(&1["bpm"] == seeded.deleted_tempo_entry.bpm))
  end

  test "a session whose plan was deleted has a null plan name", %{scope: scope} do
    doc = scope |> export() |> decode()
    assert Enum.count(doc["sessions"], &is_nil(&1["plan_name"])) == 1
    assert Enum.any?(doc["sessions"], &(&1["plan_name"] == "Export plan 1"))
  end

  test "exercise material is exported with coded values and full video urls", %{
    scope: scope,
    seeded: seeded
  } do
    doc = scope |> export() |> decode()
    by_id = Map.new(doc["exercises"], &{&1["id"], &1})

    clips = by_id[seeded.exercises.clips.id]
    assert [%{"video_url" => "https://www.youtube.com/watch?v=" <> _} | _] = clips["video_clips"]

    tab = by_id[seeded.exercises.tablature.id]
    assert tab["tuning"] == "drop_d"
    assert [%{"string" => _, "fret" => _, "muted" => _} | _] = tab["tablature"]["notes"]

    assert [%{"position" => 1, "label" => nil, "tempo_hint" => nil} = first] = tab["tablatures"]
    assert first["notes"] == tab["tablature"]["notes"]
    assert first["time_signature"] == tab["tablature"]["time_signature"]
    assert first["measures"] == tab["tablature"]["measures"]

    assert by_id[seeded.exercises.fretboard.id]["fretboard"] |> is_map()
    assert [%{"kind" => kind} | _] = by_id[seeded.exercises.audio.id]["audio_links"]
    assert kind in ["backing", "reference"]
    refute Enum.any?(doc["exercises"], &Map.has_key?(&1, "name_key"))
  end

  test "every tablature is exported in order, \"tablature\" is the first, the version stays 1",
       %{scope: scope} do
    {:ok, exercise, _} =
      Fretmonk.Exercises.create_exercise(
        scope,
        Fretmonk.ExercisesFixtures.exercise_attrs_with_tablature(
          [
            tablatures: [
              %{
                "label" => "Position 5",
                "signature" => "3/4",
                "measures" => 3,
                "tempo_hint" => 90,
                "notes" => [[1, 5, 7, nil], [2, 5, "x", nil]]
              },
              %{"label" => "Legato", "signature" => "6/8", "measures" => 1},
              %{"label" => "Alternate", "tempo_hint" => 120, "notes" => [[3, 1, 2, "h"]]}
            ]
          ],
          %{name: "Three ways"}
        )
      )

    doc = scope |> export() |> decode()
    assert doc["format_version"] == 3

    exported = Enum.find(doc["exercises"], &(&1["id"] == exercise.id))

    assert [
             %{"position" => 1, "label" => "Position 5", "tempo_hint" => 90} = first,
             %{"position" => 2, "label" => "Legato", "tempo_hint" => nil} = second,
             %{"position" => 3, "label" => "Alternate", "tempo_hint" => 120} = third
           ] = exported["tablatures"]

    assert {first["time_signature"], first["measures"]} == {"3/4", 3}
    assert [%{"string" => 1, "fret" => 7, "muted" => false}, %{"muted" => true}] = first["notes"]
    assert {second["time_signature"], second["measures"], second["notes"]} == {"6/8", 1, []}
    assert [%{"technique" => "h"}] = third["notes"]

    assert exported["tablature"]["notes"] == first["notes"]
    assert exported["tablature"]["time_signature"] == first["time_signature"]
    assert exported["tablature"]["measures"] == first["measures"]
  end

  test "timestamps are ISO 8601 UTC and dates are plain", %{scope: scope} do
    doc = scope |> export() |> decode()

    for at <- [
          doc["account"]["created_at"],
          hd(doc["exercises"])["created_at"],
          hd(doc["tempo_log"])["logged_at"]
        ] do
      assert at =~ ~r/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/
    end

    assert hd(doc["sessions"])["date"] =~ ~r/\A\d{4}-\d{2}-\d{2}\z/
  end

  test "accents and emoji stay intact", %{scope: scope} do
    fixture =
      exercise_with_attrs_fixture(scope, %{
        "name" => "Escala pentatônica 🎸",
        "category" => "technique",
        "default_duration_minutes" => 10,
        "default_start_bpm" => 60,
        "default_target_bpm" => 90,
        "instructions" => "Palhetada alternada — ação"
      })

    json = export(scope)

    assert json =~ "Escala pentatônica 🎸"
    assert json =~ "Palhetada alternada — ação"
    assert fixture.id
  end

  test "a gallery origin author is written as the catalog text", %{scope: scope} do
    {1, _} =
      Repo.update_all(
        from(p in Plan, where: p.user_id == ^scope.user.id and p.name == "Export plan 2"),
        set: [
          origin: :gallery,
          source_key: "rock",
          source_title: "Rock Discipline",
          source_author: "team"
        ]
      )

    doc = scope |> export() |> decode()
    plan = Enum.find(doc["plans"], &(&1["name"] == "Export plan 2"))
    assert plan["origin_kind"] == "gallery"
    assert %{"title" => "Rock Discipline", "author" => author} = plan["origin"]
    assert is_binary(author) and author != "team"
  end

  test "filename uses the UTC date" do
    assert DataExport.filename(~U[2026-12-12 23:59:58Z]) == "fretmonk-data-2026-12-12.json"
    assert DataExport.filename(~U[2027-01-01 00:00:00Z]) == "fretmonk-data-2027-01-01.json"
  end

  test "building changes nothing", %{scope: scope} do
    count = fn -> Repo.aggregate(Exercise, :count) end

    stamps = fn ->
      Repo.all(from(e in Exercise, select: {e.id, e.updated_at}) |> order_by([e], e.id))
    end

    {before_count, before_stamps} = {count.(), stamps.()}

    _ = export(scope)

    assert count.() == before_count
    assert stamps.() == before_stamps
  end

  @tag timeout: 120_000
  test "500 exercises and 1,825 sessions build within a generous bound", %{scope: scope} do
    now = DateTime.utc_now()

    exercises =
      for n <- 1..500 do
        %{
          id: Ecto.UUID.generate(),
          user_id: scope.user.id,
          name: "Bulk #{n}",
          name_key: "bulk #{n}",
          category: :technique,
          default_duration_minutes: 10,
          default_start_bpm: 60,
          default_target_bpm: 90,
          instructions: "",
          tuning: :standard,
          tablatures: [%Fretmonk.Exercises.TabVariation{}],
          inserted_at: now,
          updated_at: now
        }
      end

    exercises |> Enum.chunk_every(100) |> Enum.each(&Repo.insert_all(Exercise, &1))

    sessions =
      for n <- 1..1825 do
        %{
          id: Ecto.UUID.generate(),
          user_id: scope.user.id,
          date: Date.add(Date.utc_today(), -n - 10),
          weekday: 1,
          minutes: 30,
          block_count: 2,
          inserted_at: now
        }
      end

    sessions
    |> Enum.chunk_every(500)
    |> Enum.each(&Repo.insert_all(Fretmonk.Practice.CompletedSession, &1))

    {micros, json} = :timer.tc(fn -> export(scope) end)
    assert micros < 30_000_000
    assert length(decode(json)["exercises"]) >= 500
  end

  describe "account reminders" do
    test "is null when the setting was never saved", %{scope: scope} do
      doc = scope |> export() |> decode()

      assert Map.has_key?(doc["account"], "reminders")
      assert doc["account"]["reminders"] == nil
    end

    test "has the four fields and no token, counter or day row", %{scope: scope} do
      {:ok, _} =
        Fretmonk.Reminders.save(
          scope,
          %{"enabled" => "true", "time_of_day" => "07:30"},
          "Asia/Tokyo"
        )

      Repo.insert!(%Fretmonk.Reminders.Day{
        user_id: scope.user.id,
        date: ~D[2026-12-29],
        status: :sent,
        due_at: ~U[2026-12-29 22:00:00Z]
      })

      json = export(scope)
      doc = decode(json)

      assert doc["account"]["reminders"] == %{
               "enabled" => true,
               "time_of_day" => "07:30",
               "time_zone" => "Asia/Tokyo",
               "stopped_for_rejections" => false
             }

      refute json =~ "unsubscribe_token"
      refute json =~ "rejection_count"
      refute json =~ "armed_at"
      refute json =~ "reminder_days"
    end

    test "states that reminders were stopped for rejections", %{scope: scope} do
      {:ok, _} = Fretmonk.Reminders.save(scope, %{"enabled" => "true"}, nil)

      Repo.update_all(Fretmonk.Reminders.Settings,
        set: [enabled: false, stopped_reason: :rejected]
      )

      doc = scope |> export() |> decode()
      assert %{"enabled" => false, "stopped_for_rejections" => true} = doc["account"]["reminders"]
    end
  end

  describe "an account with no content of its own" do
    setup do
      user = Fretmonk.AccountsFixtures.user_fixture()

      {1, _} =
        Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
          set: [name: nil, photo_url: nil]
        )

      %{empty_scope: scope_fixture(Repo.get!(Fretmonk.Accounts.User, user.id))}
    end

    test "has the account and four empty lists, with nullable fields as null", %{
      empty_scope: scope
    } do
      doc = scope |> export() |> decode()

      assert doc["account"]["email"] == scope.user.email
      assert doc["account"]["name"] == nil
      assert doc["account"]["photo_url"] == nil
      assert Map.has_key?(doc["account"], "name")
      assert Map.has_key?(doc["account"], "photo_url")

      for section <- ~w(exercises plans tempo_log sessions) do
        assert doc[section] == [], "#{section} should be an empty list"
      end
    end
  end

  describe "ownership" do
    setup %{scope: scope} do
      other_user = Fretmonk.AccountsFixtures.user_fixture()
      other_scope = scope_fixture(other_user)
      other = full_account_fixture(other_scope)

      # A block of the exporting user pointing at the other user's exercise must not leak it.
      [own_plan | _] = Repo.all(from(p in Plan, where: p.user_id == ^scope.user.id, limit: 1))

      {_, _} =
        Repo.update_all(
          from(b in Fretmonk.Plans.Block,
            where: b.plan_id == ^own_plan.id,
            update: [set: [exercise_id: ^other.exercises.clips.id]]
          ),
          []
        )

      %{other_user: other_user, other: other}
    end

    test "none of another user's ids, email or content appear", ctx do
      json = export(ctx.scope)
      other_ids = Enum.map(ctx.other.exercises, fn {_, e} -> e.id end)

      for id <- [ctx.other_user.id, ctx.other_user.email | other_ids] do
        refute json =~ to_string(id)
      end

      for plan <- ctx.other.plans, do: refute(json =~ to_string(plan.id))

      doc = decode(json)
      assert MapSet.disjoint?(MapSet.new(doc["exercises"], & &1["id"]), MapSet.new(other_ids))
      assert length(doc["plans"]) == 3
      assert length(doc["tempo_log"]) == 3
      assert length(doc["sessions"]) == 3
      assert doc["account"]["email"] == ctx.scope.user.email
    end

    test "internal and secret fields never appear", ctx do
      json = export(ctx.scope)

      for key <-
            ~w(provider_uid lock_version name_key team_key source_key user_id token
               usage_event day_state recording) do
        refute json =~ ~s("#{key}")
      end

      refute json =~ to_string(ctx.scope.user.id)
      refute json =~ "provider_uid"
    end
  end

  test "every exercise exports chords, an empty list when none, format version 1", %{
    scope: scope
  } do
    {:ok, chorded, _} =
      Fretmonk.Exercises.create_exercise(
        scope,
        Fretmonk.ExercisesFixtures.exercise_attrs_with_chords(
          [Fretmonk.ExercisesFixtures.chord_fixture()],
          %{name: "Chorded export"}
        )
      )

    doc = scope |> export() |> decode()
    assert doc["format_version"] == 3
    assert Enum.all?(doc["exercises"], &is_list(&1["chords"]))
    exported = Enum.find(doc["exercises"], &(&1["id"] == chorded.id))
    assert [%{"name" => "Am", "strings" => [_ | _]}] = exported["chords"]
    assert Enum.any?(doc["exercises"], &(&1["chords"] == []))
  end

  test "every exercise exports its chord label mode", %{scope: scope} do
    {:ok, intervals, _} =
      Fretmonk.Exercises.create_exercise(
        scope,
        Fretmonk.ExercisesFixtures.exercise_attrs_with_chords(
          [Fretmonk.ExercisesFixtures.chord_fixture(%{"root" => "A", "variation" => "m7"})],
          %{name: "Intervals export", chord_label_mode: "intervals"}
        )
      )

    doc = scope |> export() |> decode()
    assert Enum.all?(doc["exercises"], &(&1["chord_label_mode"] in ["notes", "intervals"]))
    exported = Enum.find(doc["exercises"], &(&1["id"] == intervals.id))
    assert exported["chord_label_mode"] == "intervals"
    assert [%{"root" => "A", "variation" => "m7"}] = exported["chords"]
    assert doc["format_version"] == 3
  end

  test "the legacy fretboard_scales tool is not exported", %{scope: scope} do
    plan = Fretmonk.PlansFixtures.plan_fixture(scope, name: "Legacy plan")
    exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope)
    Fretmonk.PlansFixtures.legacy_fretboard_block_fixture(scope, plan, exercise, ["tuner"])

    doc = scope |> export() |> decode()
    tools = for p <- doc["plans"], b <- p["blocks"], t <- b["tools"], do: t

    assert "tuner" in tools
    refute "fretboard_scales" in tools
  end

  test "a block with note_reader lists it after the other tools", %{scope: scope} do
    plan = Fretmonk.PlansFixtures.plan_fixture(scope, name: "Reader plan")
    exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope)

    Fretmonk.PlansFixtures.legacy_fretboard_block_fixture(scope, plan, exercise, [
      "note_reader",
      "recorder"
    ])

    doc = scope |> export() |> decode()
    exported = Enum.find(doc["plans"], &(&1["name"] == "Reader plan"))

    assert [%{"tools" => ["recorder", "note_reader"]}] = exported["blocks"]
  end

  describe "active plans (SC-009)" do
    for n <- 0..3 do
      test "a user with #{n} active plans exports exactly #{n} as active" do
        scope = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())

        for i <- 1..3,
            do:
              Fretmonk.PlansFixtures.plan_fixture(scope,
                name: "Plan #{i}",
                active: i <= unquote(n)
              )

        doc = scope |> export() |> decode()

        assert length(doc["plans"]) == 3
        assert Enum.count(doc["plans"], &(&1["active"] == true)) == unquote(n)
        assert Enum.count(doc["plans"], &(&1["active"] == false)) == 3 - unquote(n)
      end
    end
  end

  describe "plan order (FR-019)" do
    setup do
      scope = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())

      [a, b, c] =
        for {name, active} <- [{"Alpha", true}, {"Bravo", true}, {"Charlie", false}],
            do: Fretmonk.PlansFixtures.plan_fixture(scope, name: name, active: active)

      %{scope: scope, a: a, b: b, c: c}
    end

    defp positions(scope) do
      doc = scope |> export() |> decode()
      Map.new(doc["plans"], &{&1["name"], &1["order_position"]})
    end

    test "active plans carry their name-order rank by default, inactive ones null", %{
      scope: scope
    } do
      assert positions(scope) == %{"Alpha" => 1, "Bravo" => 2, "Charlie" => nil}
    end

    test "active plans carry the saved order", %{scope: scope, b: b} do
      assert {:ok, _} = Fretmonk.Plans.move_plan(scope, Ecto.UUID.generate(), b.id, "up")
      assert positions(scope) == %{"Alpha" => 2, "Bravo" => 1, "Charlie" => nil}
    end
  end

  describe "feature use events (feature 058)" do
    test "the export carries no feature_use_events row", %{scope: scope} do
      today = Date.utc_today()
      assert :stored = Fretmonk.Metrics.record_feature_use(scope.user.id, "recorder", today)

      assert Repo.exists?(
               from e in Fretmonk.Metrics.FeatureUse, where: e.account_id == ^scope.user.id
             )

      json = export(scope)
      doc = decode(json)

      assert Map.keys(doc) |> Enum.sort() ==
               ~w(account billing exercises format_version generated_at plans publications sessions tempo_log)

      refute json =~ "feature_use"
      refute json =~ "recorder\""
    end
  end

  describe "an email account" do
    test "exports its name, the method and its address" do
      user = Fretmonk.AccountsFixtures.email_user_fixture("ana@example.com", name: "Ana Souza")
      account = user |> scope_fixture() |> export() |> decode() |> Map.fetch!("account")

      assert [%{"kind" => "email", "email" => "ana@example.com"}] = account["sign_in_methods"]
      assert account["email"] == "ana@example.com"
      assert account["name"] == "Ana Souza"
    end

    test "an account with both methods lists them in row order with their dates" do
      created = ~U[2026-12-01 10:00:00Z]
      added = ~U[2026-12-02 11:30:00Z]

      user =
        Fretmonk.AccountsFixtures.user_with_methods(:both,
          created_with: :email,
          email: "both@example.com",
          google_email: "g@example.com",
          created_at: created,
          added_at: added
        )

      account = user |> scope_fixture() |> export() |> decode() |> Map.fetch!("account")

      assert account["sign_in_methods"] == [
               %{
                 "kind" => "google",
                 "email" => "g@example.com",
                 "added_at" => "2026-12-02T11:30:00Z"
               },
               %{
                 "kind" => "email",
                 "email" => "both@example.com",
                 "added_at" => "2026-12-01T10:00:00Z"
               }
             ]

      assert account["email"] == "both@example.com"
      refute Map.has_key?(account, "sign_in_provider")
      refute inspect(account) =~ "provider_uid"
    end
  end

  describe "a Free account (068 FR-018)" do
    test "exports every plan, every exercise and the stored active values, as on Pro" do
      scope = scope_fixture(Fretmonk.AccountsFixtures.user_fixture())

      Fretmonk.FreeTierHelpers.seed_plans(scope, 6, active: 3)
      Fretmonk.FreeTierHelpers.seed_exercises(scope, 4)
      pro = scope |> export() |> decode()

      Fretmonk.FreeTierHelpers.set_tier(scope, :free)
      free = scope |> export() |> decode()

      assert length(free["plans"]) == length(pro["plans"])
      assert length(free["exercises"]) == length(pro["exercises"])
      # The stored activation, not the effective one the tier shows.
      assert Enum.count(free["plans"], & &1["active"]) ==
               Enum.count(pro["plans"], & &1["active"])
    end
  end

  describe "billing section (spec 071, FR-021)" do
    import Fretmonk.BillingFixtures, only: [free!: 1]
    import Fretmonk.SubscriptionFixtures

    test "a never-paid account exports empty lists and the format version", %{scope: scope} do
      doc = scope |> export() |> decode()

      assert doc["format_version"] == 3
      assert doc["billing"] == %{"subscriptions" => [], "payments" => []}
    end

    test "the billing section closes the document, after the sessions", %{scope: scope} do
      assert %Jason.OrderedObject{values: values} =
               scope |> export() |> Jason.decode!(objects: :ordered_objects)

      assert values |> List.last() |> elem(0) == "billing"
    end

    test "a subscriber exports the subscription and every payment, as plain data" do
      user = free!(Fretmonk.AccountsFixtures.user_fixture())
      scope = scope_fixture(user)
      sub = card_account!(user, plan: :yearly, amount: 4900, currency: :usd)
      switch = scheduled_switch!(sub, to_plan: :monthly, amount: 500)

      doc = scope |> export() |> decode()

      assert %{"subscriptions" => [subscription], "payments" => [payment]} = doc["billing"]

      assert %{"plan" => "yearly", "state" => "active", "currency" => "usd", "amount" => 4900} =
               subscription

      assert subscription["current_period_end"] ==
               sub.current_period_end |> DateTime.truncate(:second) |> DateTime.to_iso8601()

      assert subscription["next_charge_at"] == subscription["current_period_end"]
      assert subscription["ended_at"] == nil
      assert subscription["cancel_effective_at"] == nil

      assert %{"to_plan" => "monthly", "amount" => 500, "currency" => "usd"} =
               subscription["scheduled_switch"]

      assert switch.state == :scheduled

      assert %{"amount" => 4900, "currency" => "usd", "plan" => "yearly", "method" => "card"} =
               payment

      assert payment["state"] == "paid"
      assert is_binary(payment["paid_at"])
    end

    test "an ended subscription carries its reason and date" do
      user = free!(Fretmonk.AccountsFixtures.user_fixture())
      scope = scope_fixture(user)
      ended_account!(user, :renewal_failed)

      doc = scope |> export() |> decode()

      assert [
               %{"state" => "ended", "ended_reason" => "renewal_failed", "next_charge_at" => nil} =
                 ended
             ] =
               doc["billing"]["subscriptions"]

      assert is_binary(ended["ended_at"])
      assert [%{"method" => "card"}] = doc["billing"]["payments"]
    end

    test "a Pix payer exports the payment and no subscription" do
      user = free!(Fretmonk.AccountsFixtures.user_fixture())
      pix_account!(user, DateTime.add(DateTime.utc_now(:second), 10, :day))

      doc = user |> scope_fixture() |> export() |> decode()

      assert doc["billing"]["subscriptions"] == []

      assert [%{"method" => "pix", "currency" => "brl", "state" => "paid"}] =
               doc["billing"]["payments"]
    end

    test "carries no card brand, last four digits or company reference" do
      user = free!(Fretmonk.AccountsFixtures.user_fixture())
      scope = scope_fixture(user)
      sub = card_account!(user)
      payment = Repo.one!(from p in Fretmonk.Billing.Payment, where: p.subscription_id == ^sub.id)

      json = export(scope)
      doc = decode(json)

      refute json =~ "visa"
      refute json =~ "4242"
      refute json =~ sub.provider_subscription_ref
      refute json =~ payment.provider_ref
      refute json =~ "card_brand"
      refute json =~ "card_last4"
      refute json =~ "provider"

      assert doc["billing"]["subscriptions"] |> hd() |> Map.keys() |> Enum.sort() ==
               ~w(amount ended_at ended_reason next_charge_at plan scheduled_switch started_at state)
               |> Kernel.++(~w(cancel_effective_at currency current_period_end))
               |> Enum.sort()

      assert doc["billing"]["payments"] |> hd() |> Map.keys() |> Enum.sort() ==
               ~w(amount covers_from covers_until currency method paid_at plan state)
    end

    test "only the account's own payments are exported" do
      user = free!(Fretmonk.AccountsFixtures.user_fixture())
      other = free!(Fretmonk.AccountsFixtures.user_fixture())
      card_account!(other)

      assert user |> scope_fixture() |> export() |> decode() |> get_in(["billing", "payments"]) ==
               []
    end
  end

  describe "trial section (spec 072, FR-020)" do
    import Ecto.Query, only: [from: 2]
    import Fretmonk.TrialFixtures, only: [trial_fixture: 2]

    alias Fretmonk.Billing.Trial

    defp drop_trial(scope),
      do: Repo.delete_all(from t in Trial, where: t.user_id == ^scope.user.id)

    test "absent when the account has no trial", %{scope: scope} do
      drop_trial(scope)
      doc = scope |> export() |> decode()

      refute Map.has_key?(doc, "trial")
      assert doc["format_version"] == 3
    end

    test "carries the origin, the dates, the state word and the conversion instant only",
         %{scope: scope} do
      starts_at = ~U[2026-12-01 10:00:00Z]

      trial_fixture(scope.user,
        state: :converted,
        origin: :at_opening,
        starts_at: starts_at,
        converted_at: ~U[2026-12-05 09:30:00Z],
        announced_at: starts_at,
        announcement_email_state: :sent,
        notice_dismissed_at: starts_at,
        ending_email_at: starts_at,
        ending_email_state: :sent
      )

      doc = scope |> export() |> decode()

      assert %{
               "origin" => "at_opening",
               "starts_at" => "2026-12-01T10:00:00Z",
               "ends_at" => "2026-12-15T10:00:00Z",
               "state" => "Convertido",
               "converted_at" => "2026-12-05T09:30:00Z"
             } == doc["trial"]
    end

    test "the state word follows the account's language", %{scope: scope} do
      trial_fixture(scope.user, state: :ended)
      user = scope.user |> Ecto.Changeset.change(locale: "en-US") |> Repo.update!()

      doc = %{scope | user: user} |> export() |> decode()

      assert doc["trial"]["state"] == "Ended"
      assert doc["trial"]["converted_at"] == nil
    end

    test "the trial section follows the account section", %{scope: scope} do
      trial_fixture(scope.user, state: :running)

      assert %Jason.OrderedObject{values: values} =
               scope |> export() |> Jason.decode!(objects: :ordered_objects)

      keys = Enum.map(values, &elem(&1, 0))

      assert Enum.find_index(keys, &(&1 == "trial")) ==
               Enum.find_index(keys, &(&1 == "account")) + 1
    end
  end
end
