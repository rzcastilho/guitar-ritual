defmodule FretmonkWeb.RemindersLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Fretmonk.Reminders
  alias Fretmonk.Accounts.Scope

  setup :register_and_sign_in

  test "a visitor without a session is sent to sign in", %{conn: _conn} do
    conn = Phoenix.ConnTest.build_conn()
    assert {:error, {:redirect, %{to: "/sign-in" <> _}}} = live(conn, ~p"/account/reminders")
  end

  test "never saved: off, with the screen elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/reminders")

    for id <- ~w(reminders reminders-back reminders-title reminders-lead reminders-form
                 reminders-enabled reminders-enabled-off reminders-enabled-on reminders-save
                 reminders-status reminders-offline) do
      assert has_element?(view, "##{id}")
    end

    assert has_element?(view, "#reminders[data-state='off-never']")
    assert has_element?(view, "#reminders-enabled-off[aria-pressed='true']")
    refute has_element?(view, "#reminders-time")
    refute has_element?(view, "#reminders-zone")
  end

  test "the only h1", %{conn: conn} do
    html = conn |> get(~p"/account/reminders") |> html_response(200)
    assert html |> LazyHTML.from_document() |> LazyHTML.query("h1") |> Enum.count() == 1
  end

  test "the segmented control changes the form only", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/account/reminders")

    view |> element("#reminders-enabled-on") |> render_click()

    assert has_element?(view, "#reminders-enabled-on[aria-pressed='true']")
    assert has_element?(view, "#reminders-time")
    assert has_element?(view, "#reminders-zone")
    assert Reminders.get_settings(%Scope{user: user}) == nil
  end

  test "the time select has 96 quarter hours with 19:00 preselected", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/reminders")
    view |> element("#reminders-enabled-on") |> render_click()

    options = view |> element("#reminders-time") |> render() |> LazyHTML.from_fragment()
    assert options |> LazyHTML.query("option") |> Enum.count() == 96

    assert options |> LazyHTML.query("option[selected]") |> LazyHTML.attribute("value") == [
             "19:00"
           ]
  end

  test "saving announces the result and moves to on", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/account/reminders")
    view |> element("#reminders-enabled-on") |> render_click()

    view
    |> form("#reminders-form", reminders: %{time_of_day: "07:15"})
    |> render_submit()

    assert has_element?(view, "#reminders[data-state='on']")
    assert has_element?(view, "#reminders-status", "07:15")

    settings = Reminders.get_settings(%Scope{user: user})
    assert settings.enabled
    assert settings.time_of_day == ~T[07:15:00]
    assert settings.time_zone == "America/Sao_Paulo"
  end

  test "turning off keeps the time", %{conn: conn, user: user} do
    {:ok, _} =
      Reminders.save(
        %Scope{user: user},
        %{"enabled" => "true", "time_of_day" => "06:30"},
        "Asia/Tokyo"
      )

    {:ok, view, _html} = live(conn, ~p"/account/reminders")
    assert has_element?(view, "#reminders[data-state='on']")
    assert has_element?(view, "#reminders-zone", "Asia/Tokyo")

    view |> element("#reminders-enabled-off") |> render_click()
    view |> form("#reminders-form") |> render_submit()

    assert has_element?(view, "#reminders[data-state='off']")
    settings = Reminders.get_settings(%Scope{user: user})
    refute settings.enabled
    assert settings.time_of_day == ~T[06:30:00]
  end

  test "the account menu link sits before the install entry and the export link", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/reminders")
    assert has_element?(view, "#account-reminders-link[href='/account/reminders']")

    assert has_element?(
             view,
             "#account-reminders-link + #account-sign-in-methods-link + #account-install + #account-export-link"
           )
  end

  describe "zone offer" do
    defp open_from(conn, zone) do
      conn |> put_connect_params(%{"time_zone" => zone}) |> live(~p"/account/reminders")
    end

    test "is shown when the device zone differs, and accepting replaces the zone", %{
      conn: conn,
      user: user
    } do
      {:ok, _} = Reminders.save(%Scope{user: user}, %{"enabled" => "true"}, "America/Sao_Paulo")

      {:ok, view, _html} = open_from(conn, "Asia/Tokyo")
      assert has_element?(view, "#reminders[data-zone-differs='true']")
      assert has_element?(view, "#reminders-zone", "America/Sao Paulo")
      assert has_element?(view, "#reminders-zone-offer", "Asia/Tokyo")
      assert has_element?(view, "#reminders-use-device-zone", "Asia/Tokyo")

      view |> element("#reminders-use-device-zone") |> render_click()

      refute has_element?(view, "#reminders-zone-offer")
      assert has_element?(view, "#reminders-zone", "Asia/Tokyo")
      assert has_element?(view, "#reminders-status", "Asia/Tokyo")
      assert Reminders.get_settings(%Scope{user: user}).time_zone == "Asia/Tokyo"
    end

    test "is not shown when the zones match, without a saved row, or for an unknown zone", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = open_from(conn, "Asia/Tokyo")
      refute has_element?(view, "#reminders-zone-offer")

      {:ok, _} = Reminders.save(%Scope{user: user}, %{"enabled" => "true"}, "Asia/Tokyo")
      {:ok, view, _html} = open_from(conn, "Asia/Tokyo")
      refute has_element?(view, "#reminders-zone-offer")
      assert has_element?(view, "#reminders[data-zone-differs='false']")

      {:ok, view, _html} = open_from(conn, "Mars/Base")
      refute has_element?(view, "#reminders-zone-offer")
    end

    test "accepting never uses a zone sent with the event", %{conn: conn, user: user} do
      {:ok, _} = Reminders.save(%Scope{user: user}, %{"enabled" => "true"}, "America/Sao_Paulo")
      {:ok, view, _html} = open_from(conn, "Asia/Tokyo")

      render_click(view, "use_device_zone", %{"zone" => "Europe/Lisbon"})
      assert Reminders.get_settings(%Scope{user: user}).time_zone == "Asia/Tokyo"
    end
  end

  describe "stopped after rejections" do
    setup %{user: user} do
      scope = %Scope{user: user}
      {:ok, settings} = Reminders.save(scope, %{"enabled" => "true"}, "America/Sao_Paulo")

      Fretmonk.Repo.update_all(Fretmonk.Reminders.Settings,
        set: [enabled: false, stopped_reason: :rejected, rejection_count: 3]
      )

      %{scope: scope, settings: settings}
    end

    test "shows the notice with Off selected", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/reminders")

      assert has_element?(view, "#reminders[data-state='stopped']")
      assert has_element?(view, "#reminders-stopped")
      assert has_element?(view, "#reminders-enabled-off[aria-pressed='true']")
    end

    test "turning on again and saving clears the notice", %{conn: conn, scope: scope} do
      {:ok, view, _html} = live(conn, ~p"/account/reminders")

      view |> element("#reminders-enabled-on") |> render_click()
      view |> form("#reminders-form") |> render_submit()

      assert %{enabled: true, stopped_reason: nil, rejection_count: 0} =
               Reminders.get_settings(scope)

      refute has_element?(view, "#reminders-stopped")
      assert has_element?(view, "#reminders[data-state='on']")
    end

    test "is not shown for an account that turned reminders off itself", %{conn: conn} do
      Fretmonk.Repo.update_all(Fretmonk.Reminders.Settings, set: [stopped_reason: nil])
      {:ok, view, _html} = live(conn, ~p"/account/reminders")

      refute has_element?(view, "#reminders-stopped")
      assert has_element?(view, "#reminders[data-state='off']")
    end
  end
end
