defmodule FretmonkWeb.CatalogCoverageTest do
  @moduledoc """
  No interface text outside the catalog (FR-010, R-10): with a locale that has
  no translations Gettext returns the msgid, so every visible text must look
  like a catalog key (data-model.md § 2).
  """
  # async: false: the failed-save test arms the global fault-injection seam (R-06).
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Phoenix.Template, only: [render_to_string: 4]

  @key_pattern ~r/^[a-z0-9_]+(\.[a-z0-9_]+)+$/
  @text_attributes ~w(aria-label title alt placeholder aria-description aria-placeholder)
  @skipped_tags ~w(script style)

  setup do
    Gettext.put_locale(FretmonkWeb.Gettext, "xx")
    :ok
  end

  @internal [:plan, :plans, :practice, :exercises, :exercise_new, :gallery]

  @screens [
    landing: "/",
    sign_in: "/sign-in",
    terms: "/terms",
    privacy: "/privacy",
    offline: "/offline",
    plan: "/plan",
    plans: "/plans",
    practice: "/practice",
    exercises: "/exercises",
    exercise_new: "/exercises/new",
    gallery: "/gallery",
    not_found: "/no-such-page"
  ]

  for {name, path} <- @screens do
    test "#{name} shows only catalog keys", %{conn: conn} do
      # A locale without a catalog shows msgids, so any other text is hard-coded.
      conn = Phoenix.ConnTest.init_test_session(conn, %{"pseudo_locale" => "xx"})

      conn =
        if unquote(name) in @internal do
          conn |> log_in_user(user_fixture()) |> get(unquote(path))
        else
          get(conn, unquote(path))
        end

      assert_only_catalog_keys(conn.resp_body)
    end
  end

  describe "exercise editor states" do
    setup %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      %{conn: log_in_user(conn, user_fixture())}
    end

    # A LiveView renders in its own process, whose locale the test cannot switch, so these
    # states are checked in pt-BR: every text must be translated, none may be a bare key.
    defp live_editor(conn) do
      {:ok, view, _} = live(conn, "/exercises/new")
      view
    end

    defp assert_translated(html) do
      texts = html |> LazyHTML.from_document() |> LazyHTML.to_tree() |> collect([])
      assert texts != []

      for text <- texts, part <- text |> String.split("·") |> Enum.map(&String.trim/1) do
        refute part =~ @key_pattern, "untranslated catalog key: #{inspect(part)}"
      end
    end

    test "with field errors is fully translated", %{conn: conn} do
      view = live_editor(conn)

      html =
        view
        |> form("#exercise-form", exercise: %{name: " ", default_start_bpm: "7"})
        |> render_submit()

      assert has_element?(view, ".field-error")
      assert_translated(html)
    end

    test "after save with a duplicate warning is fully translated", %{conn: conn} do
      view = live_editor(conn)
      view |> form("#exercise-form", exercise: %{name: "Same"}) |> render_submit()

      other = live_editor(conn)
      html = other |> form("#exercise-form", exercise: %{name: "same"}) |> render_submit()

      assert has_element?(other, ".exercise-warning")
      assert_translated(html)
    end
  end

  describe "exercise editor dialogs and failed save" do
    setup %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      user = user_fixture()
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)
      exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope, %{name: "Spider walk"})
      %{conn: log_in_user(conn, user), exercise: exercise}
    end

    test "unsaved dialog and delete button are fully translated", %{
      conn: conn,
      exercise: exercise
    } do
      {:ok, view, _} = live(conn, "/exercises/#{exercise.id}")

      assert has_element?(view, "#unsaved-changes-dialog")
      assert has_element?(view, "#delete-exercise[data-two-press-delete]")
      assert_translated(render(view))
    end

    test "stale dialog is fully translated", %{conn: conn, exercise: exercise} do
      {:ok, a, _} = live(conn, "/exercises/#{exercise.id}")
      {:ok, b, _} = live(conn, "/exercises/#{exercise.id}")

      a |> form("#exercise-form", exercise: %{name: "From A"}) |> render_submit()
      html = b |> form("#exercise-form", exercise: %{name: "From B"}) |> render_submit()

      assert has_element?(b, "#stale-exercise-dialog #stale-reload")
      assert_translated(html)
    end

    test "failed-save state is fully translated", %{conn: conn, exercise: exercise} do
      {:ok, view, _} = live(conn, "/exercises/#{exercise.id}")
      Fretmonk.Exercises.FaultInjection.fail_next_save!()

      html = view |> form("#exercise-form", exercise: %{name: "Renamed"}) |> render_submit()

      assert_push_event(view, "exercise:save_result", %{status: "failed"})
      assert_translated(html)
    end
  end

  describe "exercise list states" do
    setup %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      user = user_fixture()
      %{conn: log_in_user(conn, user), scope: Fretmonk.ExercisesFixtures.scope_fixture(user)}
    end

    test "empty library is fully translated", %{conn: conn} do
      {:ok, view, _} = live(conn, "/exercises")
      assert has_element?(view, "#exercises-empty")
      assert_translated(render(view))
    end

    test "with items is fully translated", %{conn: conn, scope: scope} do
      Fretmonk.ExercisesFixtures.exercise_fixture(scope, %{name: "Spider walk"})
      {:ok, view, _} = live(conn, "/exercises")
      assert has_element?(view, "#exercises-mine .exercise-row")
      assert has_element?(view, "#exercises-count")
      assert_translated(render(view))
    end

    test "no results is fully translated", %{conn: conn, scope: scope} do
      Fretmonk.ExercisesFixtures.exercise_fixture(scope, %{name: "Spider walk"})
      {:ok, view, _} = live(conn, "/exercises?q=zzz")
      assert has_element?(view, "#exercises-mine-empty")
      assert has_element?(view, "#exercises-templates-empty")
      assert has_element?(view, "#clear-filters")
      assert_translated(render(view))
    end
  end

  describe "gallery list states" do
    import Fretmonk.GalleryFixtures

    setup %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      %{conn: log_in_user(conn, user_fixture())}
    end

    test "no plans yet is fully translated", %{conn: conn} do
      {:ok, view, _} = live(conn, "/gallery")
      assert has_element?(view, "#gallery-empty")
      assert_translated(render(view))
    end

    test "with plans is fully translated", %{conn: conn} do
      Fretmonk.TemplatesFixtures.template_fixture(%{key: "chromatic-1-2-3-4"})
      load_plans!([plan_input(%{topics: ["technique", "music-theory"]})])
      {:ok, view, _} = live(conn, "/gallery")
      assert has_element?(view, "#gallery_plans li[data-role], #gallery_plans .gallery-card")
      assert has_element?(view, "#gallery-count")
      assert_translated(render(view))
    end

    test "no results is fully translated", %{conn: conn} do
      Fretmonk.TemplatesFixtures.template_fixture(%{key: "chromatic-1-2-3-4"})
      load_plans!([plan_input(%{level: "beginner"})])
      {:ok, view, _} = live(conn, "/gallery?level=advanced")
      assert has_element?(view, "#gallery-no-results")
      assert_translated(render(view))
    end
  end

  describe "gallery plan states" do
    import Fretmonk.GalleryFixtures

    setup %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      Fretmonk.TemplatesFixtures.template_fixture(%{key: "chromatic-1-2-3-4"})
      load_plans!([plan_input(%{key: "coverage"})])
      %{conn: log_in_user(conn, user_fixture())}
    end

    test "plan view is fully translated", %{conn: conn} do
      {:ok, view, _} = live(conn, "/gallery/plans/coverage")
      assert has_element?(view, "#gallery-plan")
      assert_translated(render(view))
    end

    test "exercise view is fully translated", %{conn: conn} do
      {:ok, view, _} = live(conn, "/gallery/plans/coverage/exercises/chromatic-1-2-3-4")
      assert has_element?(view, "#gallery-exercise")
      assert_translated(render(view))
    end

    test "copy question is fully translated", %{conn: conn} do
      {:ok, view, _} = live(conn, "/gallery/plans/coverage")

      render_hook(element(view, "#gallery-copy"), "copy", %{
        "request_id" => Ecto.UUID.generate()
      })

      assert has_element?(view, "#gallery-copy-question")
      assert_translated(render(view))
    end

    test "the copy texts exist in both catalogs" do
      keys = ~w(gallery.copy.button gallery.copy.in_progress plan.copy.team_mark
                plan.copy.activate_title plan.copy.activate_body plan.copy.activate plan.copy.not_now
                plan.origin.copied_from exercise.origin.from_team)

      for locale <- ["pt_BR", "en"] do
        messages =
          for %Expo.Message.Singular{msgid: msgid, msgstr: msgstr} <-
                Expo.PO.parse_file!("priv/gettext/#{locale}/LC_MESSAGES/default.po").messages,
              into: %{},
              do: {IO.iodata_to_binary(msgid), IO.iodata_to_binary(msgstr)}

        for key <- keys do
          assert String.trim(Map.get(messages, key, "")) != "", "#{locale}: #{key}"
        end
      end
    end

    test "unavailable state is fully translated", %{conn: conn} do
      # An unavailable address answers 404 (spec 059): read the dead render.
      html = conn |> get("/gallery/plans/missing") |> html_response(404)

      assert html
             |> LazyHTML.from_document()
             |> LazyHTML.query("#gallery-unavailable")
             |> Enum.count() == 1

      assert_translated(html)
    end
  end

  describe "exercise editor clip section" do
    setup %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(Fretmonk.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
      %{conn: log_in_user(conn, user_fixture())}
    end

    defp submit_clip(view, clip) do
      base = %{
        "url" => "https://youtu.be/dQw4w9WgXcQ",
        "start" => "",
        "end" => "1:00",
        "name" => ""
      }

      view |> element("#clip-form") |> render_submit(%{"clip" => Map.merge(base, clip)})
    end

    test "empty section is fully translated", %{conn: conn} do
      view = live_editor(conn)
      assert has_element?(view, "#clips-empty")
      assert_translated(render(view))
    end

    test "rows, unavailable mark and status are fully translated", %{conn: conn} do
      view = live_editor(conn)
      submit_clip(view, %{"name" => "Intro"})
      submit_clip(view, %{})
      render_async(view)

      assert has_element?(view, ".clip-row[data-status='unavailable']")
      assert has_element?(view, "[id^='clip-open-']")
      assert has_element?(view, "[id^='clip-remove-'][aria-label]")
      assert has_element?(view, "#clip-status p")
      assert_translated(render(view))
    end

    test "every clip error is fully translated", %{conn: conn} do
      view = live_editor(conn)

      for clip <- [
            %{"url" => ""},
            %{"url" => "nope"},
            %{"start" => "2:7x", "end" => ""},
            %{"start" => "999:00", "end" => "1:00"},
            %{"start" => "1:30", "end" => "1:00"},
            %{"name" => String.duplicate("a", 101)}
          ] do
        html = submit_clip(view, clip)
        assert has_element?(view, ".field-error")
        assert_translated(html)
      end
    end

    test "limit state is fully translated", %{conn: conn} do
      view = live_editor(conn)
      for _ <- 1..20, do: submit_clip(view, %{})

      assert has_element?(view, "#clips-limit-notice")
      assert_translated(render(view))

      html = submit_clip(view, %{})
      assert_translated(html)
    end

    test "library counts are fully translated", %{conn: conn} do
      user = user_fixture()
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)

      for count <- [0, 1, 3] do
        {:ok, _, _} =
          Fretmonk.Exercises.create_exercise(
            scope,
            Fretmonk.ExercisesFixtures.exercise_attrs_with_clips(count, %{name: "N#{count}"})
          )
      end

      {:ok, view, _} = live(log_in_user(conn, user), "/exercises")
      assert has_element?(view, ".exercise-row-material")
      assert_translated(render(view))
    end
  end

  describe "plan and practice catalog coverage" do
    @plan_key ~r/["']((?:plan|practice)\.[a-z_]+(?:\.[a-z_]+)*)["']/
    @po_files [
      "priv/gettext/pt_BR/LC_MESSAGES/default.po",
      "priv/gettext/pt_BR/LC_MESSAGES/errors.po"
    ]

    defp plan_keys(root, extensions) do
      for path <- Path.wildcard(Path.join(root, "**/*")),
          Path.extname(path) in extensions,
          not String.contains?(path, "/locales/"),
          [_, key] <- Regex.scan(@plan_key, File.read!(path)),
          uniq: true,
          do: key
    end

    defp server_messages do
      for file <- @po_files,
          %{msgid: msgid} = message <- Expo.PO.parse_file!(file).messages,
          into: %{} do
        {IO.iodata_to_binary(msgid), message}
      end
    end

    defp filled?(parts), do: parts |> IO.iodata_to_binary() |> String.trim() != ""

    test "every plan and practice key used in lib/ has a pt-BR text with its plural forms" do
      messages = server_messages()
      keys = plan_keys("lib", [".ex", ".heex"])
      assert keys != []

      for key <- keys, not String.ends_with?(key, ".md") do
        message = Map.get(messages, key)

        case message do
          nil ->
            # A key only ever sent to the client lives in the client catalog.
            assert Map.has_key?(client_catalog(), key) or plural_key?(key, messages),
                   "plan key without a pt-BR text: #{key}"

          %Expo.Message.Singular{msgstr: msgstr} ->
            assert filled?(msgstr), "empty pt-BR text: #{key}"

          %Expo.Message.Plural{msgstr: forms} ->
            assert map_size(forms) >= 2, "plural key needs both forms: #{key}"
            for {_index, form} <- forms, do: assert(filled?(form), "empty plural form: #{key}")
        end
      end
    end

    test "every plan and practice key used in assets/js has a pt-BR text with its plural forms" do
      catalog = client_catalog()
      keys = plan_keys("assets/js", [".ts"])
      assert keys != []

      for key <- keys, not String.ends_with?(key, ".md") do
        case Map.fetch(catalog, key) do
          {:ok, text} when is_binary(text) ->
            assert String.trim(text) != "", "empty pt-BR text: #{key}"

          {:ok, %{"one" => one, "other" => other}} ->
            assert String.trim(one) != "" and String.trim(other) != "",
                   "empty plural form: #{key}"

          {:ok, _} ->
            flunk("plural key needs one and other: #{key}")

          :error ->
            flunk("plan key without a pt-BR text: #{key}")
        end
      end
    end

    test "the plan screen client keys of 015 exist and the removed ones are gone" do
      catalog = client_catalog()

      for key <- ~w(duration.minutes duration.hours plan.week.today_note
                    plan.week.label plan.study_days_value plan.block.meta plan.block.context
                    plan.block.tools plan.block.notes_placeholder plan.block.unit_minutes
                    plan.block.unit_bpm plan.library.add_to common.decrease common.increase
                    category.warm_up category.technique category.theory category.repertoire
                    category.improvisation category.ear_training) do
        assert Map.has_key?(catalog, key), "missing client text: #{key}"
      end

      for key <- ~w(plan.minutes plan.hours plan.hours_minutes plan.study_days plan.week_total
                    plan.today plan.block.select) do
        refute Map.has_key?(catalog, key), "obsolete client text: #{key}"
      end
    end

    test "the practice texts of the screen contract exist in the client catalog" do
      catalog = client_catalog()

      for key <- ~w(practice.header.blocks practice.summary.line practice.timer.restart
                    practice.zero.message practice.rest.title practice.status.saved
                    practice.fact.sign_in practice.storage.unavailable practice.clock.invalid
                    practice.header.progress_label practice.blocks.heading practice.focus.overline
                    practice.block.meta practice.transport.previous practice.transport.next
                    practice.zero.title practice.tools.note practice.tools.none_link) do
        assert Map.has_key?(catalog, key), "missing client text: #{key}"
      end

      for {key, %{"one" => one, "other" => other}} <- catalog,
          String.starts_with?(key, "practice."),
          do: assert(one != "" and other != "")
    end

    @tablature_key ~r/["']((?:tablature)\.[a-z_]+(?:\.[a-z_]+)*)["']/

    test "every tablature key used in lib/ and assets/js has a pt-BR and en text" do
      files = Path.wildcard("lib/**/*.{ex,heex}") ++ Path.wildcard("assets/js/**/*.ts")
      server = server_messages()
      pt = client_catalog()
      en = client_catalog("en-US")

      keys =
        for path <- files,
            not String.contains?(path, "/locales/"),
            [_, key] <- Regex.scan(@tablature_key, File.read!(path)),
            uniq: true,
            do: key

      assert keys != []

      for key <- keys do
        in_server? = Map.has_key?(server, key)

        assert in_server? or (Map.has_key?(pt, key) and Map.has_key?(en, key)),
               "tablature key missing from a catalog: #{key}"
      end

      # keys built at run time (`tablature.technique.${id}`, `tablature.tuning.${id}`)
      for key <-
            ~w(tablature.technique.h tablature.technique.p tablature.technique.slide
               tablature.technique.b tablature.technique.vibrato tablature.tuning.standard
               tablature.tuning.drop_d tablature.tuning.half_step_down) do
        assert Map.has_key?(pt, key) and Map.has_key?(en, key), "missing client text: #{key}"
      end
    end

    @fretboard_key ~r/["']((?:fretboard)\.[a-z_]+(?:\.[a-z_]+)*)["']/

    test "every fretboard key used in lib/ and assets/js has a pt-BR and en text" do
      files = Path.wildcard("lib/**/*.{ex,heex}") ++ Path.wildcard("assets/js/**/*.ts")
      server = server_messages()
      pt = client_catalog()
      en = client_catalog("en-US")

      keys =
        for path <- files,
            not String.contains?(path, "/locales/"),
            [_, key] <- Regex.scan(@fretboard_key, File.read!(path)),
            # prefixes of keys built at run time (`fretboard.scale.${id}`) are not keys
            not Enum.any?(Map.keys(pt), &String.starts_with?(&1, key <> ".")),
            uniq: true,
            do: key

      assert keys != []

      for key <- keys do
        in_server? = Map.has_key?(server, key)

        assert in_server? or (Map.has_key?(pt, key) and Map.has_key?(en, key)),
               "fretboard key missing from a catalog: #{key}"
      end
    end

    test "the fretboard server texts are translated" do
      messages = server_messages()

      for key <-
            ~w(fretboard.heading fretboard.hint fretboard.summary fretboard.summary.blank
               fretboard.error.invalid exercise.material.part.fretboard
               exercise.material.part.tablature exercise.material.separator) do
        assert %Expo.Message.Singular{msgstr: msgstr} = Map.fetch!(messages, key)
        assert filled?(msgstr), "empty pt-BR text: #{key}"
      end

      for key <-
            ~w(exercise.material.part.videos.one exercise.material.part.audio.one
               exercise.material.part.chords.one) do
        assert %Expo.Message.Plural{msgstr: %{0 => one, 1 => other}} = Map.fetch!(messages, key)
        assert filled?(one) and filled?(other), "empty pt-BR text: #{key}"
      end
    end

    @removed_practice_keys ~w(practice.tools.soon practice.tools.plan_link
                              practice.metronome.state_on practice.metronome.state_off)

    test "the removed practice texts are gone from the client catalogs" do
      for locale <- ["pt-BR", "en-US"], key <- @removed_practice_keys do
        refute Map.has_key?(client_catalog(locale), key), "removed text still present: #{key}"
      end
    end

    test "the practice server texts are translated" do
      messages = server_messages()

      for key <-
            ~w(practice.heading practice.loading practice.no_plan.body practice.no_plan.link
                    practice.error.invalid_date practice.error.load_failed practice.error.empty_day) do
        assert %Expo.Message.Singular{msgstr: msgstr} = Map.fetch!(messages, key)
        assert filled?(msgstr), "empty pt-BR text: #{key}"
      end
    end

    @metronome_keys ~w(practice.metronome.heading practice.metronome.origin_last
                       practice.metronome.origin_start practice.metronome.target
                       practice.metronome.bpm_unit practice.metronome.step_down
                       practice.metronome.step_up practice.metronome.tap
                       practice.metronome.turn_on practice.metronome.turn_off
                       practice.metronome.signature_legend practice.metronome.signature_changed
                       practice.metronome.beat_of practice.metronome.mute_video
                       practice.metronome.sound_blocked practice.metronome.tempo_changed
                       practice.tempo_log.heading practice.tempo_log.add practice.tempo_log.empty
                       practice.tempo_log.pending_announce
                       practice.tempo_log.logged practice.tempo_log.deleted
                       practice.tempo_log.delete practice.summary.no_tempos)
    @metronome_plural_keys ~w(practice.tempo_log.count practice.summary.tempos)

    for locale <- ["pt-BR", "en-US"] do
      test "the metronome and tempo log texts exist in the #{locale} client catalog" do
        catalog = client_catalog(unquote(locale))

        for key <- @metronome_keys do
          assert is_binary(catalog[key]) and String.trim(catalog[key]) != "",
                 "missing #{unquote(locale)} text: #{key}"
        end

        for key <- @metronome_plural_keys do
          assert %{"one" => one, "other" => other} = catalog[key],
                 "plural key needs one and other (#{unquote(locale)}): #{key}"

          assert String.trim(one) != "" and String.trim(other) != ""
          assert one =~ "{count}" and other =~ "{count}"
        end
      end
    end

    @theme_client_keys ~w(theme.announce.dark theme.announce.light theme.announce.system
                          state.saving state.saved state.not_saved common.retry)

    for locale <- ["pt-BR", "en-US"] do
      test "the theme control texts exist in the #{locale} client catalog" do
        catalog = client_catalog(unquote(locale))

        for key <- @theme_client_keys do
          assert is_binary(catalog[key]) and String.trim(catalog[key]) != "",
                 "missing #{unquote(locale)} text: #{key}"
        end
      end
    end

    defp client_catalog(locale \\ "pt-BR") do
      "assets/js/i18n/locales/#{locale}.json" |> File.read!() |> Jason.decode!()
    end

    defp plural_key?(key, messages) do
      Enum.any?(messages, fn
        {_, %Expo.Message.Plural{msgid: id, msgid_plural: plural}} ->
          key in [IO.iodata_to_binary(id), IO.iodata_to_binary(plural)]

        _ ->
          false
      end)
    end
  end

  test "server error page shows only catalog keys" do
    html = render_to_string(FretmonkWeb.ErrorHTML, "500", "html", [])
    assert_only_catalog_keys(html)
  end

  defp assert_only_catalog_keys(html) do
    document = LazyHTML.from_document(html)
    texts = document |> LazyHTML.to_tree() |> collect([])

    assert texts != []

    # Language names are shown in their own language and are never translated.
    native_names = Enum.map(Fretmonk.Languages.all(), & &1.native_name)

    for text <- texts,
        part <- text |> String.split("·") |> Enum.map(&String.trim/1),
        part not in native_names do
      assert part =~ @key_pattern, "text outside the catalog: #{inspect(part)}"
    end
  end

  defp collect(nodes, acc) when is_list(nodes), do: Enum.reduce(nodes, acc, &collect/2)

  defp collect(text, acc) when is_binary(text) do
    case String.trim(text) do
      "" -> acc
      trimmed -> [trimmed | acc]
    end
  end

  defp collect({tag, _attrs, _children}, acc) when tag in @skipped_tags, do: acc

  # The visitor's own name and email are data, not interface text.
  defp collect({_tag, attrs, children}, acc) do
    if List.keymember?(attrs, "data-user-data", 0),
      do: acc,
      else: collect_element(attrs, children, acc)
  end

  defp collect(_other, acc), do: acc

  defp collect_element(attrs, children, acc) do
    attr_texts =
      for {name, value} <- attrs, name in @text_attributes, String.trim(value) != "", do: value

    collect(children, attr_texts ++ acc)
  end

  describe "exercise editor with audio" do
    test "the summary material rows are fully translated", %{conn: conn} do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      user = user_fixture()
      scope = Fretmonk.ExercisesFixtures.scope_fixture(user)

      {:ok, exercise, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          Fretmonk.ExercisesFixtures.exercise_attrs_with_audio(2, %{name: "Com áudio"})
        )

      {:ok, view, html} = live(log_in_user(conn, user), "/exercises/#{exercise.id}")

      assert has_element?(view, "#summary-audio-count", "2")
      assert has_element?(view, "#summary-audio-row th", "Áudios (links)")
      assert_translated(html)
    end
  end
end
