defmodule FretmonkWeb.SignInMethodsLiveTest do
  use FretmonkWeb.ConnCase, async: true

  use Oban.Testing, repo: Fretmonk.Repo

  import Phoenix.LiveViewTest

  alias Fretmonk.Accounts.{EmailSignInLink, User}
  alias Fretmonk.Accounts.Workers.DeliverSignInLink
  alias Fretmonk.Repo

  @path "/account/sign-in-methods"

  defp open(conn, user) do
    {:ok, view, html} = conn |> log_in_user(user) |> live(@path)
    {view, html}
  end

  describe "the screen shell" do
    test "has the heading, the back link and the two regions", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:google))

      for id <- ~w(sign-in-methods sign-in-methods-title sign-in-methods-back
                   sign-in-methods-status sign-in-methods-error sign-in-method-google
                   sign-in-method-email) do
        assert has_element?(view, "##{id}")
      end

      assert has_element?(view, "#sign-in-methods-back[href='/plan']")
      assert has_element?(view, "#sign-in-methods-status[role='status']")
      assert has_element?(view, "#sign-in-methods-error[role='alert']")
    end

    test "has the only h1", %{conn: conn} do
      html =
        conn
        |> log_in_user(user_with_methods(:both))
        |> get(@path)
        |> html_response(200)

      assert html |> LazyHTML.from_document() |> LazyHTML.query("h1") |> Enum.count() == 1
    end

    test "a Google-only account: Google connected, Email not connected, Remove unavailable",
         %{conn: conn} do
      user = user_with_methods(:google, google_email: "ana@gmail.example")
      {view, _html} = open(conn, user)

      assert has_element?(view, "#sign-in-method-google[data-connected='true']")
      assert has_element?(view, "#sign-in-method-google-address", "ana@gmail.example")
      assert has_element?(view, "#sign-in-method-google-added")
      refute has_element?(view, "#sign-in-method-google-missing")

      assert has_element?(view, "#sign-in-method-email[data-connected='false']")
      assert has_element?(view, "#sign-in-method-email-missing")
      refute has_element?(view, "#sign-in-method-email-address")
      assert has_element?(view, "#sign-in-method-email-add")
      refute has_element?(view, "#sign-in-method-email-remove")

      assert has_element?(view, "#sign-in-methods-last-hint")

      assert has_element?(
               view,
               "#sign-in-method-google-remove[aria-disabled='true'][aria-describedby='sign-in-methods-last-hint']"
             )

      refute has_element?(view, "#sign-in-method-google-remove[disabled]")
    end

    test "an email-only account: Email connected, Google not connected", %{conn: conn} do
      user = user_with_methods(:email, email: "ana@example.com")
      {view, _html} = open(conn, user)

      assert has_element?(view, "#sign-in-method-email[data-connected='true']")
      assert has_element?(view, "#sign-in-method-email-address", "ana@example.com")
      assert has_element?(view, "#sign-in-method-google[data-connected='false']")
      assert has_element?(view, "#sign-in-method-google-missing")
      assert has_element?(view, "#sign-in-method-google-add")
      refute has_element?(view, "#sign-in-method-google-remove")

      assert has_element?(view, "#sign-in-methods-last-hint")
      assert has_element?(view, "#sign-in-method-email-remove[aria-disabled='true']")
    end

    test "a two-method account: both connected, Remove available, no hint", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:both))

      for kind <- ~w(google email) do
        assert has_element?(view, "#sign-in-method-#{kind}[data-connected='true']")
        assert has_element?(view, "#sign-in-method-#{kind}-address")
        assert has_element?(view, "#sign-in-method-#{kind}-remove")
        refute has_element?(view, "#sign-in-method-#{kind}-remove[aria-disabled]")
        refute has_element?(view, "#sign-in-method-#{kind}-missing")
        refute has_element?(view, "#sign-in-method-#{kind}-add")
      end

      refute has_element?(view, "#sign-in-methods-last-hint")
    end

    test "the rows are in the fixed order Google, Email", %{conn: conn} do
      {_view, html} = open(conn, user_with_methods(:both, created_with: :email))

      ids =
        html
        |> LazyHTML.from_document()
        |> LazyHTML.query("#sign-in-methods-list > li")
        |> LazyHTML.attribute("id")

      assert ids == ["sign-in-method-google", "sign-in-method-email"]
    end

    test "the address is marked as user data", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:google))
      assert has_element?(view, "#sign-in-method-google-address[data-user-data]")
    end
  end

  describe "the date added (FR-005)" do
    test "an account that existed before is dated by its creation, in the account's language",
         %{conn: conn} do
      user =
        user_with_methods(:google, created_at: ~U[2026-03-05 10:00:00Z], locale: "en-US")

      {view, _html} = open(conn, user)
      assert view |> element("#sign-in-method-google-added") |> render() =~ "March 5, 2026"
    end

    test "the date follows the account language", %{conn: conn} do
      user =
        user_with_methods(:google, created_at: ~U[2026-03-05 10:00:00Z], locale: "pt-BR")

      {view, _html} = open(conn, user)
      assert view |> element("#sign-in-method-google-added") |> render() =~ "5 de março de 2026"
    end

    test "each method has its own date", %{conn: conn} do
      user =
        user_with_methods(:both,
          created_at: ~U[2026-03-05 10:00:00Z],
          added_at: ~U[2026-06-20 08:00:00Z]
        )

      {view, _html} = open(conn, user)
      assert view |> element("#sign-in-method-google-added") |> render() =~ "March 5, 2026"
      assert view |> element("#sign-in-method-email-added") |> render() =~ "June 20, 2026"
    end

    test "an account created by sign-in is dated by the sign-in", %{conn: conn} do
      user = user_fixture()
      {view, _html} = open(conn, user)

      assert view |> element("#sign-in-method-google-added") |> render() =~
               Integer.to_string(DateTime.utc_now().year)
    end
  end

  describe "access" do
    test "a visitor is sent to sign in with the restricted-area notice", %{conn: conn} do
      conn = get(conn, @path)

      assert redirected_to(conn) == "/sign-in?return_to=%2Faccount%2Fsign-in-methods"
      assert Phoenix.Flash.get(conn.assigns.flash, :restricted)
    end

    test "a visitor opening the live route is sent to sign in", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, @path)
      assert to == "/sign-in?return_to=%2Faccount%2Fsign-in-methods"
    end

    test "an account with a pending display name goes to the name step first", %{conn: conn} do
      user = email_user_fixture("new@example.com", name: nil)

      assert {:error, {:redirect, %{to: to}}} = conn |> log_in_user(user) |> live(@path)
      assert to == "/account/name?return_to=%2Faccount%2Fsign-in-methods"

      assert is_nil(Repo.get!(User, user.id).name)
    end

    test "the page is never cached", %{conn: conn} do
      conn = conn |> log_in_user(user_with_methods(:google)) |> get(@path)
      assert get_resp_header(conn, "cache-control") == ["no-store, private"]
    end
  end

  describe "offline (FR-041)" do
    test "the notice is hidden until the socket drops and takes the actions out of use",
         %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:google))

      assert has_element?(view, "#sign-in-methods-offline[hidden]", "connection")
      assert has_element?(view, "#sign-in-methods-offline[phx-disconnected][phx-connected]")

      # The last method's Remove is inert already and stays so: the reconnect must not free it.
      assert has_element?(view, "#sign-in-method-google-remove[aria-disabled='true']")
      refute has_element?(view, "#sign-in-method-google-remove[phx-click]")
    end

    test "the change that follows an account menu removal shows the new own address",
         %{conn: conn} do
      user = user_with_methods(:both, google_email: "g@example.com", email: "e@example.com")
      {view, _html} = open(conn, user)

      assert has_element?(view, "#account-email", "g@example.com")

      view |> element("#sign-in-method-google-remove") |> render_click()
      view |> element("#remove-method-confirm") |> render_click()

      assert has_element?(view, "#account-email", "e@example.com")
      refute has_element?(view, "#account-email", "g@example.com")
    end
  end

  test "lists only the signed-in account's own methods", %{conn: conn} do
    _other = user_with_methods(:both, google_email: "other@gmail.example")
    {view, html} = open(conn, user_with_methods(:google, google_email: "mine@gmail.example"))

    assert has_element?(view, "#sign-in-method-google-address", "mine@gmail.example")
    refute html =~ "other@gmail.example"
  end

  describe "adding an email address" do
    defp open_form(conn, user) do
      {view, _html} = open(conn, user)
      view |> element("#sign-in-method-email-add") |> render_click()
      view
    end

    defp submit_address(view, address),
      do: view |> form("#add-email-form", add_email: %{address: address}) |> render_submit()

    test "the Add button opens the form with a labelled email field", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:google))
      refute has_element?(view, "#add-email-form")

      view |> element("#sign-in-method-email-add") |> render_click()

      assert has_element?(view, "#add-email-form")
      assert has_element?(view, "#add-email-address[type='email'][autocomplete='email']")
      assert has_element?(view, "label[for='add-email-address']")
      assert has_element?(view, "#add-email-submit")
      refute has_element?(view, "#add-email-sent")
    end

    test "an invalid address shows a field error and sends nothing", %{conn: conn} do
      view = open_form(conn, user_with_methods(:google))

      submit_address(view, "not-an-address")

      assert has_element?(view, "#add-email-error")
      assert has_element?(view, "#add-email-address[value='not-an-address'][aria-invalid='true']")
      refute has_element?(view, "#add-email-sent")
      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert all_enqueued(worker: DeliverSignInLink) == []
    end

    test "a valid address shows the neutral answer and queues one message", %{conn: conn} do
      user = user_with_methods(:google)
      view = open_form(conn, user)

      submit_address(view, " New@Example.com ")

      assert has_element?(view, "#add-email-sent[role='status']")
      assert has_element?(view, "#add-email-address[value=' New@Example.com ']")

      link = Repo.get_by!(EmailSignInLink, email: "new@example.com")
      assert link.purpose == :add_method
      assert link.user_id == user.id
      assert [_job] = all_enqueued(worker: DeliverSignInLink, args: %{"link_id" => link.id})
      assert is_nil(Fretmonk.AccountsFixtures.method_of(user, :email))
    end

    test "the answer is identical for an address held by another account and a free one",
         %{conn: conn} do
      email_user_fixture("held@example.com")
      _google_holder = user_with_methods(:google, google_email: "gheld@example.com")
      user = user_with_methods(:google)

      answer = fn address ->
        view = open_form(conn, user)
        submit_address(view, address)
        view |> element("#add-email-sent") |> render()
      end

      free = answer.("free@example.com")
      held = answer.("held@example.com")
      google_held = answer.("gheld@example.com")

      assert free == held
      assert free == google_held
      assert Repo.aggregate(EmailSignInLink, :count) == 3
    end

    test "a throttled request is refused in the error region and keeps the typed address",
         %{conn: conn} do
      view = open_form(conn, user_with_methods(:google))
      submit_address(view, "new@example.com")

      submit_address(view, "new@example.com")

      assert has_element?(view, "#sign-in-methods-error", "Too many links")
      assert has_element?(view, "#add-email-address[value='new@example.com']")
      refute has_element?(view, "#add-email-sent")
      assert Repo.aggregate(EmailSignInLink, :count) == 1
    end

    test "the Add button is not offered when an email is connected", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:both))

      refute has_element?(view, "#sign-in-method-email-add")
      refute has_element?(view, "#add-email-form")
    end
  end

  describe "the result of an opened link" do
    defp open_with_flash(conn, user, value) do
      conn =
        conn
        |> log_in_user(user)
        |> Plug.Conn.put_session("phoenix_flash", %{"sign_in_methods" => value})

      {:ok, view, _html} = live(conn, @path)
      view
    end

    test "email_added fills the status region", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:both), "email_added")

      assert has_element?(view, "#sign-in-methods-status", "Email added")
      assert render(element(view, "#sign-in-methods-error")) =~ ~r/>\s*<\/div>/
    end

    test "email_already fills the status region", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:both), "email_already")

      assert has_element?(view, "#sign-in-methods-status", "already has an email")
    end

    test "email_taken and email_taken_google fill the error region", %{conn: conn} do
      taken = open_with_flash(conn, user_with_methods(:google), "email_taken")
      assert has_element?(taken, "#sign-in-methods-error", "another account")

      google = open_with_flash(conn, user_with_methods(:google), "email_taken_google")
      assert has_element?(google, "#sign-in-methods-error", "Google account")
      assert has_element?(google, "#sign-in-methods-error", "sign-in link")
    end

    test "a value outside the list is ignored", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:google), "<b>nope</b>")

      refute render(view) =~ "nope"
      assert render(element(view, "#sign-in-methods-status")) =~ ~r/>\s*<\/p>/
    end
  end

  describe "adding Google" do
    test "the control is the Google button, pointing at the popup flow", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:email))

      assert has_element?(
               view,
               "#sign-in-method-google-add.google-button[href='/auth/google?intent=add'][phx-hook='AddGoogle']"
             )
    end

    test "there is no control once Google is connected", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:both))
      refute has_element?(view, "#sign-in-method-google-add")
    end

    test "google_added fills the status region", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:both), "google_added")

      assert has_element?(view, "#sign-in-methods-status", "Google added")
      assert render(element(view, "#sign-in-methods-error")) =~ ~r/>\s*<\/div>/
    end

    test "google_cancelled says nothing was added, in the status region", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:email), "google_cancelled")

      assert has_element?(view, "#sign-in-methods-status", "Nothing was added")
    end

    test "google_already fills the status region", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:both), "google_already")

      assert has_element?(view, "#sign-in-methods-status", "already has Google")
    end

    test "google_taken fills the error region without naming an account", %{conn: conn} do
      view = open_with_flash(conn, user_with_methods(:email), "google_taken")

      assert has_element?(view, "#sign-in-methods-error", "another Fretmonk account")
    end
  end

  describe "removing a method" do
    test "Remove on one of two methods asks first, naming the method", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:both))

      assert has_element?(view, "#remove-method-dialog")
      refute has_element?(view, "#sign-in-method-email-remove[aria-disabled]")

      view |> element("#sign-in-method-email-remove") |> render_click()

      assert_push_event(view, "sign-in-methods:open-remove", %{})
      assert has_element?(view, "#remove-method-title", "Email")
      assert has_element?(view, "#remove-method-confirm")
      assert has_element?(view, "#remove-method-cancel")
      assert has_element?(view, "#remove-method-dialog", "other devices")
    end

    test "the dialog names Google when Google is asked", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:both))

      view |> element("#sign-in-method-google-remove") |> render_click()

      assert has_element?(view, "#remove-method-title", "Google")
    end

    test "confirm removes the method, re-reads the list and announces it", %{conn: conn} do
      user = user_with_methods(:both)
      {view, _html} = open(conn, user)

      view |> element("#sign-in-method-email-remove") |> render_click()
      view |> element("#remove-method-confirm") |> render_click()

      assert has_element?(view, "#sign-in-method-email[data-connected='false']")
      assert has_element?(view, "#sign-in-method-google[data-connected='true']")
      assert has_element?(view, "#sign-in-methods-status", "removed")
      assert has_element?(view, "#sign-in-method-google-remove[aria-disabled='true']")
      assert has_element?(view, "#sign-in-methods-last-hint")
      assert is_nil(method_of(user, :email))
    end

    test "the result announces the change only, even when its notice is never delivered (FR-031)",
         %{conn: conn} do
      user = user_with_methods(:both)
      {view, _html} = open(conn, user)

      view |> element("#sign-in-method-email-remove") |> render_click()
      view |> element("#remove-method-confirm") |> render_click()

      # The notices are queued, not waited for.
      assert [_ | _] = all_enqueued(worker: Fretmonk.Accounts.Workers.DeliverMethodNotice)

      # Their delivery fails: the rows are old enough that the worker drops them unsent.
      old = DateTime.add(Fretmonk.Clock.utc_now(), -(16 * 60))
      Repo.update_all(Fretmonk.Accounts.SignInMethodNotice, set: [occurred_at: old])

      for %{args: args} <-
            all_enqueued(worker: Fretmonk.Accounts.Workers.DeliverMethodNotice) do
        assert {:cancel, :expired} =
                 perform_job(Fretmonk.Accounts.Workers.DeliverMethodNotice, args)
      end

      html = render(view)
      assert has_element?(view, "#sign-in-methods-status", "removed")
      assert has_element?(view, "#sign-in-method-email[data-connected='false']")

      status =
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#sign-in-methods-status")
        |> LazyHTML.text()

      refute status =~ ~r/message|notice|sent|delivered|mensagem|aviso|enviad/i
    end

    test "the other sessions are closed and the current one stays", %{conn: conn} do
      user = user_with_methods(:both)
      {other_token, _session} = second_session_fixture(user)
      topic = Fretmonk.Accounts.live_socket_id(other_token)
      FretmonkWeb.Endpoint.subscribe(topic)

      {view, _html} = open(conn, user)
      render_click(view, "remove", %{"kind" => "email"})

      assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect"}
      assert has_element?(view, "#sign-in-methods")
    end

    test "with a single method remove answers the alert and changes nothing", %{conn: conn} do
      user = user_with_methods(:google)
      {view, _html} = open(conn, user)

      render_click(view, "remove", %{"kind" => "google"})

      assert has_element?(view, "#sign-in-methods-error", "only way")
      assert method_of(user, :google)
    end

    test "asking to remove the only method opens nothing", %{conn: conn} do
      {view, _html} = open(conn, user_with_methods(:google))

      render_click(view, "ask_remove", %{"kind" => "google"})

      refute_push_event(view, "sign-in-methods:open-remove", %{})
    end

    test "a stale remove re-reads the list and says it was already removed", %{conn: conn} do
      user = user_with_methods(:both)
      {view, _html} = open(conn, user)

      Repo.delete!(method_of(user, :email))
      render_click(view, "remove", %{"kind" => "email"})

      assert has_element?(view, "#sign-in-methods-status", "already removed")
      assert has_element?(view, "#sign-in-method-email[data-connected='false']")
      assert method_of(user, :google)
    end

    test "an unknown kind is ignored", %{conn: conn} do
      user = user_with_methods(:both)
      {view, _html} = open(conn, user)

      render_click(view, "remove", %{"kind" => "sms"})

      assert method_of(user, :google) && method_of(user, :email)
    end
  end
end
