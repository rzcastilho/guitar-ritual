defmodule FretmonkWeb.FreeDailyLoopTest do
  @moduledoc """
  Feature 069, US5 (FR-005, SC-007): the free daily loop carries no Pro mark and no Pro
  explanation. What a Free account is handed is the exact list of the eight Pro tools; the timer,
  the fixed metronome, the tuner, the recorder, clip play/loop/seek, the tempo log, the scale and
  chord diagram controls, the chord list and the tablature variations are not among them. The marks
  themselves are drawn on the device, so the server page holds none of them.
  """
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.FreeTierHelpers, only: [seed_pro_material: 1, set_tier: 2]
  import Fretmonk.PlansFixtures, only: [plan_fixture: 2]

  alias Fretmonk.Entitlements

  # The eight Pro tools (spec FR-001): the whole of what a Free account may be told is locked.
  @pro_tools ~w(
    add_backing_audio audio_speed clip_speed edit_caged edit_drawings edit_fretboard_regions
    note_reader speed_trainer
  )

  # Free controls, by the name a mark or an explanation would use for them.
  @free_controls ~w(
    timer metronome fixed_metronome tuner recorder clip_play clip_loop clip_seek tempo_log
    scale_diagram chord_diagram chord_list tablature tablature_variations publish
    view_fretboard_regions view_caged view_drawings
  )

  setup :register_and_sign_in

  setup %{user: user} do
    scope = set_tier(scope_fixture(user), :free)
    plan_fixture(scope, name: "Daily loop", active: true)
    %{scope: scope, material: seed_pro_material(scope)}
  end

  defp doc(view), do: view |> render() |> LazyHTML.from_fragment()

  defp locked_lists(view) do
    view
    |> doc()
    |> LazyHTML.query("[data-locked-tools]")
    |> LazyHTML.attribute("data-locked-tools")
    |> Enum.map(&Jason.decode!/1)
  end

  defp pro_tags(view) do
    view
    |> doc()
    |> LazyHTML.query(".tag")
    |> Enum.filter(&(&1 |> LazyHTML.text() |> String.trim() == "Pro"))
  end

  defp assert_free_page(view) do
    assert Enum.count(LazyHTML.query(doc(view), "[data-pro-locked]")) == 0
    assert pro_tags(view) == []
    refute has_element?(view, "#pro-explanation")
  end

  test "the account is Free and the Pro list is exactly the eight Pro tools" do
    assert Entitlements.locked_tools(Entitlements.for_tier(:free)) == Enum.sort(@pro_tools)
    assert Enum.all?(@free_controls, &(&1 not in @pro_tools))
  end

  for {path, hook} <- [
        {"/practice", "#practice-engine"},
        {"/plan", ".plan-board"}
      ] do
    test "#{path} hands over the eight Pro tools and marks nothing else", %{conn: conn} do
      {:ok, view, _} = live(conn, unquote(path))

      assert has_element?(view, unquote(hook))
      assert [list] = locked_lists(view)
      assert Enum.sort(list) == Enum.sort(@pro_tools)
      assert Enum.all?(@free_controls, &(&1 not in list))
      assert_free_page(view)
    end
  end

  test "/exercises/:id hands every Pro hook the eight tools and renders no mark", %{
    conn: conn,
    material: %{exercise: exercise}
  } do
    {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

    # The editor shows every free part: diagram, chord list, tablature variations, clips.
    for id <- ["#fretboard-editor", "#chord-editor", "#tablature-editor", "#clip-preview"] do
      assert has_element?(view, id), id
    end

    lists = locked_lists(view)
    assert lists != []

    for list <- lists do
      assert Enum.sort(list) == Enum.sort(@pro_tools)
      assert Enum.all?(@free_controls, &(&1 not in list))
    end

    assert_free_page(view)
  end

  test "/gallery renders no Pro mark and hands no locked list", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/gallery")

    assert has_element?(view, "#gallery-heading")
    assert locked_lists(view) == []
    assert_free_page(view)
  end
end
