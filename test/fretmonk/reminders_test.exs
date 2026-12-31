defmodule Fretmonk.RemindersTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Reminders
  alias Fretmonk.Reminders.Settings
  alias FretmonkWeb.TestSupport.FixedClock

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, scope_fixture: 1]

  setup do
    FixedClock.set(~U[2026-12-29 10:00:00Z])
    on_exit(fn -> FixedClock.set(nil) end)
    %{scope: scope_fixture()}
  end

  test "no saved setting means reminders off", %{scope: scope} do
    assert Reminders.get_settings(scope) == nil
    assert Reminders.change_settings(scope).data.time_of_day == ~T[19:00:00]
  end

  test "the first save stores the device zone", %{scope: scope} do
    assert {:ok, settings} =
             Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "07:30"}, "Asia/Tokyo")

    assert settings.time_zone == "Asia/Tokyo"
    assert settings.enabled
    assert settings.time_of_day == ~T[07:30:00]
    assert settings.armed_at == ~U[2026-12-29 10:00:00Z]
    assert Reminders.get_settings(scope).id == settings.id
  end

  test "an unknown or missing device zone falls back to America/Sao_Paulo", %{scope: scope} do
    assert Reminders.valid_zone("Mars/Base") == "America/Sao_Paulo"
    assert Reminders.valid_zone("") == "America/Sao_Paulo"
    assert Reminders.valid_zone(nil) == "America/Sao_Paulo"

    {:ok, settings} = Reminders.save(scope, %{"enabled" => "true"}, "Mars/Base")
    assert settings.time_zone == "America/Sao_Paulo"
    assert settings.time_of_day == ~T[19:00:00]
  end

  test "a later save never changes the zone", %{scope: scope} do
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true"}, "Asia/Tokyo")
    {:ok, settings} = Reminders.save(scope, %{"enabled" => "true"}, "Europe/Lisbon")
    assert settings.time_zone == "Asia/Tokyo"
  end

  test "saving sends nothing", %{scope: scope} do
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true"}, "America/Sao_Paulo")
    refute_received {:email, _}
    refute Repo.exists?(Fretmonk.Reminders.Day)
  end

  test "armed_at is set on turning on and on a time change while on, not on turning off", %{
    scope: scope
  } do
    {:ok, on} = Reminders.save(scope, %{"enabled" => "true"}, "America/Sao_Paulo")
    assert on.armed_at == ~U[2026-12-29 10:00:00Z]

    FixedClock.set(~U[2026-12-29 11:00:00Z])
    {:ok, same} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)
    assert same.armed_at == ~U[2026-12-29 10:00:00Z]

    {:ok, moved} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "20:00"}, nil)
    assert moved.armed_at == ~U[2026-12-29 11:00:00Z]

    FixedClock.set(~U[2026-12-29 12:00:00Z])
    {:ok, off} = Reminders.save(scope, %{"enabled" => "false", "time_of_day" => "20:00"}, nil)
    refute off.enabled
    assert off.armed_at == ~U[2026-12-29 11:00:00Z]
  end

  test "turning off keeps the time and zone", %{scope: scope} do
    {:ok, _} =
      Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "06:45"}, "Asia/Tokyo")

    {:ok, off} =
      Reminders.save(scope, %{"enabled" => "false", "time_of_day" => "06:45"}, "Asia/Tokyo")

    refute off.enabled
    assert off.time_of_day == ~T[06:45:00]
    assert off.time_zone == "Asia/Tokyo"
  end

  test "times that are not a multiple of 15 minutes are rejected", %{scope: scope} do
    assert {:error, changeset} =
             Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:10"}, nil)

    assert %{time_of_day: [_]} = errors_on(changeset)
    assert Reminders.get_settings(scope) == nil
  end

  test "the unsubscribe token is created once and stays", %{scope: scope} do
    {:ok, first} = Reminders.save(scope, %{"enabled" => "true"}, nil)
    {:ok, second} = Reminders.save(scope, %{"enabled" => "false"}, nil)

    assert byte_size(first.unsubscribe_token) == 32
    assert first.unsubscribe_token == second.unsubscribe_token
    assert %Settings{} = second
    assert Reminders.unsubscribe_url(second) =~ "/reminders/off/"

    assert Reminders.unsubscribe_url(second) =~
             Base.url_encode64(second.unsubscribe_token, padding: false)
  end

  describe "turn_off_by_token/1" do
    setup %{scope: scope} do
      {:ok, settings} =
        Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "07:30"}, "Asia/Tokyo")

      %{settings: settings, token: Base.url_encode64(settings.unsubscribe_token, padding: false)}
    end

    test "turns reminders off and returns the account language", %{
      scope: scope,
      token: token
    } do
      assert {:ok, locale} = Reminders.turn_off_by_token(token)
      assert locale == scope.user.locale
      refute Reminders.get_settings(scope).enabled
    end

    test "is idempotent and changes nothing but the switch", %{
      scope: scope,
      settings: settings,
      token: token
    } do
      assert {:ok, _} = Reminders.turn_off_by_token(token)
      assert {:ok, _} = Reminders.turn_off_by_token(token)

      off = Reminders.get_settings(scope)
      refute off.enabled
      assert off.time_of_day == settings.time_of_day
      assert off.time_zone == settings.time_zone
      assert off.armed_at == settings.armed_at
      assert off.unsubscribe_token == settings.unsubscribe_token
    end

    test "still matches after the switch was turned on again", %{scope: scope, token: token} do
      {:ok, _} = Reminders.turn_off_by_token(token)
      {:ok, _} = Reminders.save(scope, %{"enabled" => "true"}, nil)

      assert {:ok, _} = Reminders.turn_off_by_token(token)
      refute Reminders.get_settings(scope).enabled
    end

    test "leaves the stopped state as it was", %{scope: scope, token: token} do
      Repo.update_all(Settings, set: [stopped_reason: :rejected, rejection_count: 2])

      assert {:ok, _} = Reminders.turn_off_by_token(token)

      settings = Reminders.get_settings(scope)
      assert settings.stopped_reason == :rejected
      assert settings.rejection_count == 2
    end

    test "is :error for a malformed token or one matching no row", %{scope: scope} do
      assert Reminders.turn_off_by_token("not a token") == :error
      assert Reminders.turn_off_by_token("") == :error
      assert Reminders.turn_off_by_token(Base.url_encode64("short", padding: false)) == :error

      unknown = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
      assert Reminders.turn_off_by_token(unknown) == :error
      assert Reminders.get_settings(scope).enabled
    end
  end

  describe "use_zone/2" do
    test "replaces the zone, re-arms, and keeps the switch and time", %{scope: scope} do
      {:ok, _} =
        Reminders.save(
          scope,
          %{"enabled" => "true", "time_of_day" => "06:45"},
          "America/Sao_Paulo"
        )

      FixedClock.set(~U[2026-12-29 12:00:00Z])

      assert {:ok, settings} = Reminders.use_zone(scope, "Asia/Tokyo")
      assert settings.time_zone == "Asia/Tokyo"
      assert settings.enabled
      assert settings.time_of_day == ~T[06:45:00]
      assert settings.armed_at == ~U[2026-12-29 12:00:00Z]
      assert Reminders.get_settings(scope).time_zone == "Asia/Tokyo"
    end

    test "rejects an unknown zone and an account without a setting", %{scope: scope} do
      assert {:error, :no_settings} = Reminders.use_zone(scope, "Asia/Tokyo")

      {:ok, _} = Reminders.save(scope, %{"enabled" => "true"}, "America/Sao_Paulo")
      assert {:error, :invalid_zone} = Reminders.use_zone(scope, "Mars/Base")
      assert {:error, :invalid_zone} = Reminders.use_zone(scope, nil)
      assert Reminders.get_settings(scope).time_zone == "America/Sao_Paulo"
    end
  end

  describe "account deletion" do
    test "erases the setting and the day rows", %{scope: scope} do
      {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)

      Repo.insert!(%Fretmonk.Reminders.Day{
        user_id: scope.user.id,
        date: ~D[2026-12-29],
        status: :sent,
        due_at: ~U[2026-12-29 22:00:00Z]
      })

      other = scope_fixture()
      {:ok, _} = Reminders.save(other, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)

      assert {:ok, _} = Fretmonk.Accounts.delete_own_account(scope)

      assert Repo.all(from(s in Settings, where: s.user_id == ^scope.user.id)) == []

      assert Repo.all(from(d in Fretmonk.Reminders.Day, where: d.user_id == ^scope.user.id)) ==
               []

      assert Reminders.get_settings(other)
    end
  end

  describe "export/1" do
    test "is nil when the setting was never saved", %{scope: scope} do
      assert Reminders.export(scope.user) == nil
    end

    test "holds the four fields only", %{scope: scope} do
      {:ok, _} =
        Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "07:30"}, "Asia/Tokyo")

      assert Reminders.export(scope.user) == %{
               enabled: true,
               time_of_day: "07:30",
               time_zone: "Asia/Tokyo",
               stopped_for_rejections: false
             }
    end
  end

  describe "an email account" do
    test "its reminder goes to the account address" do
      user = Fretmonk.AccountsFixtures.email_user_fixture("ana@example.com")
      summary = %{plans: [%{name: "Warm-up"}], blocks: 2, minutes: 20}

      email =
        Fretmonk.Reminders.Email.build(user, %{}, summary, "https://example.test/reminders/off/x")

      assert email.to == [{"", "ana@example.com"}]
    end

    test "saving settings works as for a Google account" do
      scope = scope_fixture(Fretmonk.AccountsFixtures.email_user_fixture())
      {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)
      assert %Settings{enabled: true} = Reminders.get_settings(scope)
    end
  end
end
