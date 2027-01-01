defmodule FretmonkWeb.ProReminderOffControllerTest do
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]

  alias Fretmonk.Billing
  alias Fretmonk.Billing.{ProEntitlement, Sales}
  alias Fretmonk.{Repo}

  setup do
    user = user_fixture()
    paid_until = DateTime.add(DateTime.utc_now(:second), 3, :day)

    Repo.insert!(%ProEntitlement{
      user_id: user.id,
      paid_until: paid_until,
      source: :pix,
      pix_reminders_on_at: DateTime.utc_now(:second)
    })

    "/pro/reminders/off/" <> token = URI.parse(Billing.pix_reminder_stop_url(user.id)).path
    %{user: user, token: token, path: "/pro/reminders/off/" <> token}
  end

  defp element?(conn, selector) do
    conn.resp_body |> LazyHTML.from_document() |> LazyHTML.query(selector) |> Enum.any?()
  end

  defp entitlement(user), do: Repo.get!(ProEntitlement, user.id)

  test "GET shows the confirmation button and changes nothing", %{
    conn: conn,
    user: user,
    path: path
  } do
    conn = get(conn, path)

    assert html_response(conn, 200)
    assert element?(conn, "#pro-reminders-off-title")
    assert element?(conn, ~s|#pro-reminders-off-form[action="#{path}"]|)
    assert element?(conn, "#pro-reminders-off-confirm")
    assert entitlement(user).pix_reminders_off_at == nil
  end

  test "POST stops the reminders and leaves Pro as it is", %{conn: conn, user: user, path: path} do
    before = entitlement(user)
    conn = conn |> get(path) |> recycle() |> post(path, %{})

    assert html_response(conn, 200)
    assert element?(conn, "#pro-reminders-off-done-title")

    after_stop = entitlement(user)
    assert after_stop.pix_reminders_off_at
    assert after_stop.paid_until == before.paid_until
    assert after_stop.source == :pix
    assert Repo.get!(Fretmonk.Accounts.User, user.id).tier == user.tier
  end

  test "a token that matches nothing gets one neutral page, on both routes", %{conn: conn} do
    conn = get(conn, "/pro/reminders/off/nope")
    assert html_response(conn, 200)
    assert element?(conn, "#pro-reminders-off-invalid-title")
    refute element?(conn, "#pro-reminders-off-form")

    conn =
      build_conn()
      |> get("/pro/reminders/off/nope")
      |> recycle()
      |> post("/pro/reminders/off/nope", %{})

    assert element?(conn, "#pro-reminders-off-invalid-title")
  end

  test "the page names no address and no plan", %{conn: conn, user: user, path: path} do
    body = conn |> get(path) |> html_response(200)

    refute body =~ user.email
    refute body =~ "monthly"
  end

  test "works whatever the sales state", %{conn: conn, user: user, path: path} do
    Sales.put(false, "test")
    conn = get(conn, path)
    assert html_response(conn, 200)

    conn = conn |> recycle() |> post(path, %{})
    assert html_response(conn, 200)
    assert entitlement(user).pix_reminders_off_at
  end

  test "the link is the same in every email of the account", %{user: user, path: path} do
    assert "/pro/reminders/off/" <> _ = URI.parse(Billing.pix_reminder_stop_url(user.id)).path
    assert URI.parse(Billing.pix_reminder_stop_url(user.id)).path == path
  end
end
