defmodule GuitarRitualWeb.CatalogCoverageTest do
  @moduledoc """
  No interface text outside the catalog (FR-010, R-10): with a locale that has
  no translations Gettext returns the msgid, so every visible text must look
  like a catalog key (data-model.md § 2).
  """
  # async: false: the failed-save test arms the global fault-injection seam (R-06).
  use GuitarRitualWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Phoenix.Template, only: [render_to_string: 4]

  @key_pattern ~r/^[a-z0-9_]+(\.[a-z0-9_]+)+$/
  @text_attributes ~w(aria-label title alt placeholder aria-description aria-placeholder)
  @skipped_tags ~w(script style)

  setup do
    Gettext.put_locale(GuitarRitualWeb.Gettext, "en")
    :ok
  end

  @internal [:plan, :practice, :exercises, :exercise_new]

  @screens [
    sign_in: "/",
    terms: "/terms",
    privacy: "/privacy",
    offline: "/offline",
    plan: "/plan",
    practice: "/practice",
    exercises: "/exercises",
    exercise_new: "/exercises/new",
    not_found: "/no-such-page"
  ]

  for {name, path} <- @screens do
    test "#{name} shows only catalog keys", %{conn: conn} do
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
      Gettext.put_locale(GuitarRitualWeb.Gettext, "pt_BR")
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
      Gettext.put_locale(GuitarRitualWeb.Gettext, "pt_BR")
      user = user_fixture()
      scope = GuitarRitual.ExercisesFixtures.scope_fixture(user)
      exercise = GuitarRitual.ExercisesFixtures.exercise_fixture(scope, %{name: "Spider walk"})
      %{conn: log_in_user(conn, user), exercise: exercise}
    end

    test "unsaved and delete dialogs are fully translated", %{conn: conn, exercise: exercise} do
      {:ok, view, _} = live(conn, "/exercises/#{exercise.id}")

      view |> element("#delete-exercise") |> render_click()

      assert has_element?(view, "#unsaved-changes-dialog")
      assert has_element?(view, "#delete-exercise-dialog")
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
      GuitarRitual.Exercises.FaultInjection.fail_next_save!()

      html = view |> form("#exercise-form", exercise: %{name: "Renamed"}) |> render_submit()

      assert has_element?(view, "#exercise-alert p")
      assert_translated(html)
    end
  end

  describe "exercise list states" do
    setup %{conn: conn} do
      Gettext.put_locale(GuitarRitualWeb.Gettext, "pt_BR")
      user = user_fixture()
      %{conn: log_in_user(conn, user), scope: GuitarRitual.ExercisesFixtures.scope_fixture(user)}
    end

    test "empty library is fully translated", %{conn: conn} do
      {:ok, view, _} = live(conn, "/exercises")
      assert has_element?(view, "#exercises-empty")
      assert_translated(render(view))
    end

    test "with items is fully translated", %{conn: conn, scope: scope} do
      GuitarRitual.ExercisesFixtures.exercise_fixture(scope, %{name: "Spider walk"})
      {:ok, view, _} = live(conn, "/exercises")
      assert has_element?(view, "#exercises .exercise-link")
      assert has_element?(view, "#exercise-count")
      assert_translated(render(view))
    end

    test "no results is fully translated", %{conn: conn, scope: scope} do
      GuitarRitual.ExercisesFixtures.exercise_fixture(scope, %{name: "Spider walk"})
      {:ok, view, _} = live(conn, "/exercises?q=zzz")
      assert has_element?(view, "#exercises-no-results")
      assert_translated(render(view))
    end
  end

  describe "exercise editor clip section" do
    setup %{conn: conn} do
      Gettext.put_locale(GuitarRitualWeb.Gettext, "pt_BR")
      Req.Test.set_req_test_to_shared(%{})
      Req.Test.stub(GuitarRitual.YouTube, &Plug.Conn.send_resp(&1, 404, ""))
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

      assert has_element?(view, "#clip-limit")
      assert_translated(render(view))

      html = submit_clip(view, %{})
      assert_translated(html)
    end

    test "library counts are fully translated", %{conn: conn} do
      user = user_fixture()
      scope = GuitarRitual.ExercisesFixtures.scope_fixture(user)

      for count <- [0, 1, 3] do
        {:ok, _, _} =
          GuitarRitual.Exercises.create_exercise(
            scope,
            GuitarRitual.ExercisesFixtures.exercise_attrs_with_clips(count, %{name: "N#{count}"})
          )
      end

      {:ok, view, _} = live(log_in_user(conn, user), "/exercises")
      assert has_element?(view, ".exercise-material")
      assert_translated(render(view))
    end
  end

  test "server error page shows only catalog keys" do
    html = render_to_string(GuitarRitualWeb.ErrorHTML, "500", "html", [])
    assert_only_catalog_keys(html)
  end

  defp assert_only_catalog_keys(html) do
    document = LazyHTML.from_document(html)
    texts = document |> LazyHTML.to_tree() |> collect([])

    assert texts != []

    for text <- texts, part <- text |> String.split("·") |> Enum.map(&String.trim/1) do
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
end
