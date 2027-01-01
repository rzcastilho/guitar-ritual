defmodule FretmonkWeb.PracticeProMaterialTest do
  @moduledoc """
  Feature 069, FR-006 (US1): a Free account's `/practice` and `/exercises/:id` show every Pro part
  of an exercise, with the same element ids and payload as on Pro.
  """
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.FreeTierHelpers
  import Fretmonk.PracticeFixtures, only: [today: 0]

  setup :register_and_sign_in

  setup %{user: user} do
    scope = set_tier(scope_fixture(user), :free)
    %{scope: scope, material: seed_pro_material(scope)}
  end

  defp load_blocks(conn) do
    {:ok, view, _} = live(conn, ~p"/practice")
    render_hook(view, "load", %{"date" => Date.to_iso8601(today()), "weekday" => 1})
    assert_reply(view, %{status: "ok", blocks: blocks})
    blocks
  end

  defp field_value(view, selector) do
    view
    |> element(selector)
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.attribute("value")
  end

  test "the editor renders every audio row, the region, the marks and every variation", %{
    conn: conn,
    material: %{exercise: exercise}
  } do
    {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

    assert has_element?(view, "#audio-list")

    rows = view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("[id^='audio-row-']")
    assert Enum.count(rows) == 3

    assert has_element?(view, "#fretboard-editor")
    assert [fretboard] = field_value(view, "#exercise_fretboard")

    assert %{"region" => %{"kind" => "caged", "position" => 2}, "marks" => [_, _]} =
             Jason.decode!(fretboard)

    assert [tablatures] = field_value(view, "#exercise_tablatures")
    assert length(Jason.decode!(tablatures)) == 3
  end

  test "practice delivers the region, the marks, every variation and every audio entry", %{
    conn: conn,
    material: %{exercise: exercise}
  } do
    assert [%{} = block] = Enum.filter(load_blocks(conn), &(&1.exercise_id == exercise.id))

    assert block.fretboard["region"]["kind"] == "caged"
    assert length(block.fretboard["marks"]) == 2
    assert length(block.tablatures) == 3
    assert length(block.audio) == 3
  end

  test "the practice payload is the same on Pro", %{conn: conn, scope: scope} do
    as_free = load_blocks(conn)
    set_tier(scope, :pro)
    assert load_blocks(conn) == as_free
  end
end
