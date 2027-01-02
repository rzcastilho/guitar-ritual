defmodule Fretmonk.EntitlementsTest do
  use Fretmonk.DataCase, async: true

  import ExUnit.CaptureLog
  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Entitlements

  @capabilities [
    :clip_speed,
    :audio_speed,
    :add_backing_audio,
    :speed_trainer,
    :note_reader,
    :edit_fretboard_regions,
    :edit_caged,
    :edit_drawings,
    :view_fretboard_regions,
    :view_caged,
    :view_drawings
  ]

  defp set_tier(user, tier) do
    Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id), set: [tier: tier])
  end

  describe "the Pro table" do
    test "equals today's behaviour" do
      pro = Entitlements.for_tier(:pro)

      assert pro.limits.plans == 100
      assert pro.limits.active_plans == 3
      assert pro.limits.clips_per_exercise == 20
      assert pro.limits.audio_links_per_exercise == 20
      assert pro.limits.tablatures_per_exercise == 8
    end

    test "is unlimited where today has no limit" do
      pro = Entitlements.for_tier(:pro)

      assert pro.limits.exercises == :unlimited
      assert pro.limits.kept_takes_per_exercise == :unlimited
      assert pro.limits.history_weeks == :unlimited
    end

    test "includes every capability" do
      for capability <- @capabilities do
        assert Entitlements.capability?(Entitlements.for_tier(:pro), capability)
      end
    end
  end

  describe "locked_tools/1 (069)" do
    @free_locked ~w(add_backing_audio audio_speed clip_speed edit_caged edit_drawings
                    edit_fretboard_regions note_reader speed_trainer)

    test "Pro has nothing locked" do
      assert Entitlements.locked_tools(Entitlements.for_tier(:pro)) == []
    end

    test "Free lacks the eight Pro tools, sorted, and never a :view_* capability" do
      locked = Entitlements.locked_tools(Entitlements.for_tier(:free))

      assert locked == @free_locked
      assert locked == Enum.sort(locked)
      refute Enum.any?(locked, &String.starts_with?(&1, "view_"))
    end

    test "answers for a user and a scope by their tier" do
      user = %Fretmonk.Accounts.User{id: Ecto.UUID.generate(), tier: :free}
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

      assert Entitlements.locked_tools(user) == @free_locked
      assert Entitlements.locked_tools(scope) == @free_locked
      assert Entitlements.locked_tools(%{user | tier: :pro}) == []
    end

    test "an unknown tier is Pro: nothing locked" do
      user = %Fretmonk.Accounts.User{id: Ecto.UUID.generate(), tier: nil}

      capture_log([level: :warning], fn ->
        assert Entitlements.locked_tools(user) == []
      end)
    end
  end

  describe "within?/2 and at_limit?/2" do
    test "count is within a limit when it is below it" do
      assert Entitlements.within?(0, 3)
      assert Entitlements.within?(2, 3)
      refute Entitlements.within?(3, 3)
      refute Entitlements.within?(4, 3)
      assert Entitlements.at_limit?(3, 3)
      refute Entitlements.at_limit?(2, 3)
    end

    test ":unlimited is always within" do
      assert Entitlements.within?(0, :unlimited)
      assert Entitlements.within?(1_000_000, :unlimited)
      refute Entitlements.at_limit?(1_000_000, :unlimited)
    end

    test "a limit of zero admits nothing" do
      refute Entitlements.within?(0, 0)
    end
  end

  describe "for_tier/1" do
    test "reads atoms and strings" do
      assert Entitlements.for_tier(:free).tier == :free
      assert Entitlements.for_tier("free").tier == :free
      assert Entitlements.for_tier(:pro).tier == :pro
      assert Entitlements.for_tier("pro").tier == :pro
    end

    test "an unknown or missing tier is Pro and logs a warning without personal data" do
      for unknown <- [nil, :gold, "gold"] do
        log =
          capture_log([level: :warning], fn ->
            assert Entitlements.for_tier(unknown) == Entitlements.for_tier(:pro)
          end)

        assert log =~ "unknown account tier"
        refute log =~ "gold"
        refute log =~ "@"
      end
    end
  end

  describe "for_user_id/1" do
    test "reads the stored tier" do
      user = user_fixture()
      assert Entitlements.for_user_id(user.id).tier == :pro

      set_tier(user, :free)
      assert Entitlements.for_user_id(user.id).tier == :free
    end

    test "a missing user is Pro" do
      assert Entitlements.for_user_id(Ecto.UUID.generate()).tier == :pro
    end
  end

  describe "a tier that cannot be read (068, edge cases)" do
    test "a scope or user without a readable tier gives Pro: no limit is invented" do
      pro = Entitlements.for_tier(:pro)
      user = %Fretmonk.Accounts.User{id: Ecto.UUID.generate(), tier: nil}
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

      for subject <- [user, scope] do
        capture_log([level: :warning], fn ->
          assert Entitlements.limit(subject, :exercises) == :unlimited
          assert Entitlements.limit(subject, :kept_takes_per_exercise) == :unlimited
          assert Entitlements.limit(subject, :history_weeks) == :unlimited
          assert Entitlements.limit(subject, :plans) == Entitlements.limit(pro, :plans)
        end)
      end
    end

    test "the warning names the user id only" do
      user = %Fretmonk.Accounts.User{
        id: Ecto.UUID.generate(),
        email: "someone@example.com",
        tier: nil
      }

      log = capture_log([level: :warning], fn -> Entitlements.for_user(user) end)

      assert log =~ "unknown account tier"
      assert log =~ user.id
      refute log =~ "someone@example.com"
    end

    test "the last tier known keeps applying: a stale scope is not re-read" do
      user = user_fixture()
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}
      assert Entitlements.limit(scope, :history_weeks) == :unlimited

      # The stored tier changes after the scope was loaded: the scope still answers as loaded.
      set_tier(user, :free)
      assert Entitlements.limit(scope, :history_weeks) == :unlimited
      assert Entitlements.for_user_id(user.id).tier == :free
    end
  end

  describe "limit/2" do
    test "accepts an entry, a scope and a user" do
      user = user_fixture()
      scope = %Scope{user: user, session_id: Ecto.UUID.generate()}

      assert Entitlements.limit(Entitlements.for_tier(:pro), :plans) == 100
      assert Entitlements.limit(scope, :plans) == 100
      assert Entitlements.limit(user, :plans) == 100
    end

    test "follows the user struct's tier" do
      user = user_fixture()
      assert Entitlements.limit(%{user | tier: :free}, :active_plans) == 1
    end

    test "a modified entry moves the limit" do
      entry = put_in(Entitlements.for_tier(:pro).limits.active_plans, 2)
      assert Entitlements.limit(entry, :active_plans) == 2
    end
  end

  test "team_content/0 is the Pro entry" do
    assert Entitlements.team_content() == Entitlements.for_tier(:pro)
  end

  describe "the Free table (recorded, applies to nobody)" do
    test "has the Free values" do
      free = Entitlements.for_tier(:free)

      assert free.limits == %{
               exercises: 30,
               plans: 3,
               active_plans: 1,
               clips_per_exercise: 3,
               audio_links_per_exercise: 0,
               tablatures_per_exercise: 1,
               kept_takes_per_exercise: 1,
               history_weeks: 4
             }
    end

    test "leaves out the editing, speed and trainer capability groups" do
      free = Entitlements.for_tier(:free)

      for capability <- [
            :clip_speed,
            :audio_speed,
            :add_backing_audio,
            :speed_trainer,
            :note_reader,
            :edit_fretboard_regions,
            :edit_caged,
            :edit_drawings
          ] do
        refute Entitlements.capability?(free, capability)
      end
    end

    test "viewing regions, CAGED and drawings stays included in both tiers" do
      for tier <- [:free, :pro],
          capability <- [:view_fretboard_regions, :view_caged, :view_drawings] do
        assert Entitlements.capability?(Entitlements.for_tier(tier), capability)
      end
    end

    test "tiers/0 shows both tiers side by side" do
      assert %{free: %{tier: :free}, pro: %{tier: :pro}} = Entitlements.tiers()
    end

    test "no real account is on Free: a new account is Pro" do
      assert Entitlements.for_user(user_fixture()).tier == :pro
    end
  end

  describe "growth_allowed?/3" do
    test "is always true when the limit is unlimited" do
      assert Entitlements.growth_allowed?(0, 0, :unlimited)
      assert Entitlements.growth_allowed?(500, 501, :unlimited)
    end

    test "allows growth while the new count is under the limit" do
      assert Entitlements.growth_allowed?(0, 1, 3)
      assert Entitlements.growth_allowed?(1, 2, 3)
    end

    test "allows growth up to and including the limit" do
      assert Entitlements.growth_allowed?(2, 3, 3)
    end

    test "refuses growth past the limit" do
      refute Entitlements.growth_allowed?(3, 4, 3)
      refute Entitlements.growth_allowed?(2, 4, 3)
    end

    test "allows shrinking while over the limit" do
      assert Entitlements.growth_allowed?(5, 4, 3)
      assert Entitlements.growth_allowed?(5, 0, 3)
    end

    test "refuses growing while over the limit" do
      refute Entitlements.growth_allowed?(5, 6, 3)
    end

    test "allows staying equal while over the limit" do
      assert Entitlements.growth_allowed?(5, 5, 3)
    end

    test "a zero limit refuses growth from empty" do
      refute Entitlements.growth_allowed?(0, 1, 0)
      assert Entitlements.growth_allowed?(0, 0, 0)
    end
  end

  describe "safety/1" do
    @safety_keys [
      :blocks_per_day,
      :measures_per_tablature,
      :take_ms,
      :publications_per_window,
      :publication_window_s
    ]

    test "is an integer for every key, never :unlimited" do
      for key <- @safety_keys do
        value = Entitlements.safety(key)
        assert value in 1..1_000_000
      end
    end

    test "does not depend on the tier" do
      # safety/1 takes no subject; the limit tables of both tiers hold none of its keys.
      for key <- @safety_keys, tier <- [:free, :pro] do
        refute Map.has_key?(Entitlements.for_tier(tier).limits, key)
      end
    end
  end

  describe "prices and comparison (spec 070)" do
    test "the test config sets all four prices" do
      assert Entitlements.prices_set?()
      assert Entitlements.price(:usd, :monthly) == {:ok, 500}
      assert Entitlements.price(:usd, :yearly) == {:ok, 3900}
      assert Entitlements.price(:brl, :monthly) == {:ok, 1990}
      assert Entitlements.price(:brl, :yearly) == {:ok, 14_900}

      assert Entitlements.prices() == %{
               {:usd, :monthly} => 500,
               {:usd, :yearly} => 3900,
               {:brl, :monthly} => 1990,
               {:brl, :yearly} => 14_900
             }
    end

    test "an unknown currency or plan is unset" do
      assert Entitlements.price(:eur, :monthly) == :unset
      assert Entitlements.price(:usd, :weekly) == :unset
    end

    test "the minimum purchase age is 18" do
      assert Entitlements.minimum_purchase_age() == 18
    end

    test "the comparison is the two tiers and the tools Free lacks" do
      comparison = Entitlements.comparison()

      assert comparison.free == Entitlements.for_tier(:free)
      assert comparison.pro == Entitlements.for_tier(:pro)
      assert comparison.pro_tools == Entitlements.locked_tools(Entitlements.for_tier(:free))
      assert comparison.pro_tools != []
    end
  end

  test "no function of the module writes the tier" do
    {:ok, source} = File.read("lib/fretmonk/entitlements.ex")

    refute source =~ ~r/Repo\.(update|insert|delete)/
    refute source =~ "Ecto.Changeset"
  end

  describe "device constants equal the safety limits (R-08)" do
    defp ts_constant(path, name) do
      source = File.read!(path)
      [_, value] = Regex.run(~r/export const #{name}\s*=\s*([\d_]+)/, source)
      value |> String.replace("_", "") |> String.to_integer()
    end

    test "blocks per day" do
      assert ts_constant("assets/js/plan/model.ts", "MAX_BLOCKS_PER_DAY") ==
               Entitlements.safety(:blocks_per_day)
    end

    test "measures per tablature" do
      assert ts_constant("assets/js/tablature/model.ts", "MAX_MEASURES") ==
               Entitlements.safety(:measures_per_tablature)
    end

    test "take length" do
      assert ts_constant("assets/js/practice/recorder_model.ts", "MAX_TAKE_MS") ==
               Entitlements.safety(:take_ms)
    end
  end

  describe "trial values (spec 072, data-model.md § 4)" do
    test "carry the documented defaults" do
      assert Entitlements.trial_days() == 14
      assert Entitlements.trial_notice_hours() == 72
      assert Entitlements.session_bound_ms() == 14_400_000
      assert Entitlements.conversion_window_days() == 7
      assert Entitlements.email_retry_window_hours() == 24
    end
  end

  describe "for_session/3 (spec 072, R-13)" do
    @mounted ~U[2027-03-10 12:00:00Z]

    setup do
      user = user_fixture()
      %{user: user, scope: %Scope{user: user}}
    end

    test "holds the mount-time entry inside the bound, whatever the account is now", ctx do
      %{user: user, scope: scope} = ctx
      assert scope.user.tier == :pro
      set_tier(user, :free)

      inside = DateTime.add(@mounted, Entitlements.session_bound_ms() - 1, :millisecond)

      assert Entitlements.for_session(scope, @mounted, @mounted) == Entitlements.for_tier(:pro)
      assert Entitlements.for_session(scope, @mounted, inside) == Entitlements.for_tier(:pro)
    end

    test "reads the tier again once the bound has passed", %{user: user, scope: scope} do
      set_tier(user, :free)
      at_bound = DateTime.add(@mounted, Entitlements.session_bound_ms(), :millisecond)

      assert Entitlements.for_session(scope, @mounted, at_bound) == Entitlements.for_tier(:free)
    end

    test "past the bound an account that is still Pro stays Pro", %{scope: scope} do
      late = DateTime.add(@mounted, Entitlements.session_bound_ms() + 1, :millisecond)
      assert Entitlements.for_session(scope, @mounted, late) == Entitlements.for_tier(:pro)
    end
  end

  describe "sign-in method" do
    test "an email account gets the same tier and limits as a Google account" do
      google = user_fixture()
      email = email_user_fixture()

      assert email.provider == :email and google.provider == :google
      assert email.tier == google.tier
      assert Entitlements.for_user(email) == Entitlements.for_user(google)

      set_tier(email, :pro)
      assert Entitlements.for_user(Repo.reload!(email)) == Entitlements.for_tier(:pro)
    end
  end
end
