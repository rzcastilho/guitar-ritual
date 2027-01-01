defmodule FretmonkWeb.ProLockedToolsAttrTest do
  # Feature 069 (R-06, FR-012, contracts/client-capabilities.md): the server hands the device the
  # Pro tools the stored tier lacks, on the practice engine, the plan board and the exercise editor.
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.FreeTierHelpers, only: [seed_pro_material: 1, set_tier: 2]
  import Fretmonk.PlansFixtures, only: [plan_fixture: 2]

  alias Fretmonk.Entitlements

  setup :register_and_sign_in

  setup %{user: user} do
    scope = scope_fixture(user)
    plan_fixture(scope, name: "Locked tools", active: true)
    %{scope: scope, free_locked: Entitlements.locked_tools(Entitlements.for_tier(:free))}
  end

  defp locked_attr(view, selector) do
    view
    |> element(selector)
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.attribute("data-locked-tools")
    |> List.first()
    |> Jason.decode!()
  end

  describe "/practice" do
    test "the engine root carries the Free list and [] on Pro", %{
      conn: conn,
      scope: scope,
      free_locked: free_locked
    } do
      set_tier(scope, :free)
      {:ok, view, _} = live(conn, ~p"/practice")
      assert free_locked != []
      assert locked_attr(view, "#practice-engine") == free_locked

      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/practice")
      assert locked_attr(view, "#practice-engine") == []
    end
  end

  describe "/plan" do
    test "the plan board root carries the Free list and [] on Pro", %{
      conn: conn,
      scope: scope,
      free_locked: free_locked
    } do
      set_tier(scope, :free)
      {:ok, view, _} = live(conn, ~p"/plan")
      assert locked_attr(view, ".plan-board") == free_locked

      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/plan")
      assert locked_attr(view, ".plan-board") == []
    end
  end

  describe "/exercises/new" do
    @hooks ["#fretboard-editor", "#audio-preview", "#clip-preview"]

    test "the fretboard editor, audio list and previews carry the Free list and [] on Pro", %{
      conn: conn,
      scope: scope,
      free_locked: free_locked
    } do
      set_tier(scope, :free)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for selector <- @hooks do
        assert locked_attr(view, selector) == free_locked, selector
      end

      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/exercises/new")

      for selector <- @hooks do
        assert locked_attr(view, selector) == [], selector
      end
    end

    test "the audio list carries it once the exercise has audio", %{conn: conn, scope: scope} do
      %{exercise: exercise} = seed_pro_material(scope)
      set_tier(scope, :free)
      {:ok, view, _} = live(conn, ~p"/exercises/#{exercise.id}")

      assert locked_attr(view, "#audio-list") ==
               Entitlements.locked_tools(Entitlements.for_tier(:free))
    end
  end

  describe "seed_pro_material/2" do
    test "stores the Pro material and leaves the tier as it was", %{scope: scope} do
      set_tier(scope, :free)
      %{exercise: exercise, block: block} = seed_pro_material(scope)

      assert Fretmonk.Entitlements.for_user_id(scope.user.id).tier == :free
      assert :note_reader in block.tools

      stored =
        Fretmonk.Repo.preload(
          Fretmonk.Repo.get!(Fretmonk.Exercises.Exercise, exercise.id),
          :audio_items
        )

      assert length(stored.audio_items) == 3
      assert stored.fretboard["region"]["kind"] == "caged"
      assert stored.fretboard["region"]["position"] == 2
      assert stored.fretboard["marks"] != []
      assert length(stored.tablatures) == 3
    end
  end

  describe "a request cannot name its own tier" do
    test "tier, capabilities and locked_tools params leave the stored tier's list", %{
      conn: conn,
      scope: scope,
      free_locked: free_locked
    } do
      set_tier(scope, :free)
      query = "?tier=pro&capabilities=all&locked_tools=%5B%5D"

      {:ok, view, _} = live(conn, "/practice" <> query)
      assert locked_attr(view, "#practice-engine") == free_locked

      {:ok, view, _} = live(conn, "/plan" <> query)
      assert locked_attr(view, ".plan-board") == free_locked

      {:ok, view, _} = live(conn, "/exercises/new" <> query)
      assert locked_attr(view, "#fretboard-editor") == free_locked
    end
  end
end
