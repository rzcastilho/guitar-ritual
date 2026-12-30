defmodule FretmonkWeb.EmailWebhookControllerTest do
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Reminders
  alias Fretmonk.Reminders.{Day, Settings}
  alias Fretmonk.Repo

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]

  @path "/webhooks/email/postmark"
  @secret "s3cret-webhook"

  setup do
    original = Application.get_env(:fretmonk, Reminders)

    Application.put_env(
      :fretmonk,
      Reminders,
      Keyword.put(original || [], :webhook_secret, @secret)
    )

    on_exit(fn -> Application.put_env(:fretmonk, Reminders, original) end)

    scope = scope_fixture(user_fixture())
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true"}, "America/Sao_Paulo")

    %{scope: scope, day: sent_day(scope.user.id, ~D[2026-12-29], "msg-1")}
  end

  defp sent_day(user_id, date, message_id) do
    %Day{user_id: user_id}
    |> Day.changeset(%{
      date: date,
      status: :sent,
      due_at: ~U[2026-12-29 22:00:00Z],
      provider_message_id: message_id
    })
    |> Repo.insert!()
  end

  defp settings(scope), do: Repo.get_by!(Settings, user_id: scope.user.id)

  defp authed(conn, password \\ @secret) do
    put_req_header(conn, "authorization", "Basic " <> Base.encode64("postmark:" <> password))
  end

  defp report(conn, payload), do: conn |> authed() |> post(@path, payload)

  defp bounce(conn, message_id, type \\ "HardBounce"),
    do: report(conn, %{"RecordType" => "Bounce", "Type" => type, "MessageID" => message_id})

  describe "authentication" do
    test "answers 404 when no secret is configured", %{conn: conn} do
      original = Application.get_env(:fretmonk, Reminders)
      Application.put_env(:fretmonk, Reminders, Keyword.delete(original, :webhook_secret))

      assert conn |> authed() |> post(@path, %{}) |> response(404)
    end

    test "answers 401 without credentials", %{conn: conn} do
      assert conn |> post(@path, %{}) |> response(401)
    end

    test "answers 401 with the wrong password", %{conn: conn, scope: scope} do
      payload = %{"RecordType" => "Bounce", "Type" => "HardBounce", "MessageID" => "msg-1"}

      assert conn |> authed("wrong") |> post(@path, payload) |> response(401)
      assert settings(scope).rejection_count == 0
    end

    test "refuses a body over 64 KB", %{conn: conn} do
      big = %{"RecordType" => "Other", "Pad" => String.duplicate("x", 70_000)}
      body = Jason.encode!(big)

      assert conn
             |> authed()
             |> put_req_header("content-type", "application/json")
             |> put_req_header("content-length", Integer.to_string(byte_size(body)))
             |> post(@path, body)
             |> response(413)
    end

    test "answers 400 for malformed JSON", %{conn: conn} do
      assert_error_sent 400, fn ->
        conn
        |> authed()
        |> put_req_header("accept", "application/json")
        |> put_req_header("content-type", "application/json")
        |> post(@path, "{not json")
      end
    end
  end

  describe "reports" do
    test "a permanent bounce counts once and marks the day", %{conn: conn, scope: scope, day: day} do
      assert json_response(bounce(conn, "msg-1"), 200) == %{}

      assert settings(scope).rejection_count == 1
      assert %DateTime{} = Repo.get!(Day, day.id).rejected_at
    end

    test "a repeated report is counted once", %{conn: conn, scope: scope} do
      bounce(conn, "msg-1")
      bounce(build_conn(), "msg-1")

      assert settings(scope).rejection_count == 1
    end

    test "every permanent bounce type and a spam complaint count", %{conn: conn, scope: scope} do
      for {type, n} <- Enum.with_index(~w(HardBounce BadEmailAddress ManuallyDeactivated), 1) do
        sent_day(scope.user.id, Date.add(~D[2026-12-29], n), "msg-#{type}")
        bounce(build_conn(), "msg-#{type}", type)
      end

      assert settings(scope).rejection_count == 3

      sent_day(scope.user.id, ~D[2027-01-10], "msg-spam")
      report(conn, %{"RecordType" => "SpamComplaint", "MessageID" => "msg-spam"})
      assert settings(scope).rejection_count == 4
    end

    test "the third rejection stops the reminders", %{conn: conn, scope: scope} do
      for n <- 2..3, do: sent_day(scope.user.id, Date.add(~D[2026-12-29], n), "msg-#{n}")

      for id <- ["msg-1", "msg-2", "msg-3"], do: bounce(build_conn(), id)

      assert %{enabled: false, stopped_reason: :rejected, rejection_count: 3} = settings(scope)
      assert conn |> bounce("msg-1") |> json_response(200)
    end

    test "soft bounces and other records are ignored", %{conn: conn, scope: scope} do
      for type <- ~w(Transient SoftBounce DnsError) do
        assert json_response(bounce(build_conn(), "msg-1", type), 200)
      end

      assert report(conn, %{"RecordType" => "Open", "MessageID" => "msg-1"}) |> json_response(200)
      assert settings(scope).rejection_count == 0
    end

    test "a delivery resets the count", %{conn: conn, scope: scope} do
      Repo.update_all(Settings, set: [rejection_count: 2])

      assert report(conn, %{"RecordType" => "Delivery", "MessageID" => "msg-1"})
             |> json_response(200)

      assert settings(scope).rejection_count == 0
    end

    test "an unknown message id is accepted and changes nothing", %{conn: conn, scope: scope} do
      assert json_response(bounce(conn, "nobody"), 200) == %{}
      assert settings(scope).rejection_count == 0
    end

    test "a payload without the fields is accepted and ignored", %{conn: conn} do
      assert report(conn, %{"hello" => "world"}) |> json_response(200) == %{}
    end
  end
end
