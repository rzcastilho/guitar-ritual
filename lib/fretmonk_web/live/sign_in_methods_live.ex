defmodule FretmonkWeb.SignInMethodsLive do
  @moduledoc """
  The Sign-in methods screen (spec 067, contracts/http-routes.md § 1).

  Lists the two ways to sign in, Google and Email: a connected row shows its address, the date it
  was added in the person's language and a "Remove" action; a missing row shows "Not connected"
  and an "Add" action. With one method left "Remove" stays focusable but inert and the screen says
  why (FR-004). The list is always read from the database, never kept from an earlier render, so a
  stale screen shows the current state after any event. The rows come from
  `Fretmonk.Accounts.SignInMethods.list/1`.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1, back_link: 1]

  alias Fretmonk.Accounts.{EmailSignIn, SignInMethods}
  alias FretmonkWeb.{ClientAddress, EmailSignInHTML, Endpoint, Format}

  @kinds [:google, :email]

  # The actions the offline state makes inert; the "Remove" of a last method is inert already and
  # has neither a `phx-click` nor an `href`, so it is left alone.
  @live_actions ".sign-in-method-action[phx-click], .sign-in-method-action[href]"

  @impl true
  def mount(_params, session, socket) do
    {:ok,
     socket
     |> assign(:page_title, gettext("sign_in_methods.page_title"))
     |> assign(:client_address, ClientAddress.from_connect_info(session, peer_data(socket)))
     |> assign(adding_email?: false, email_sent?: false, email_error: nil, removing: nil)
     |> assign(:add_email_form, to_form(%{"address" => ""}, as: :add_email))
     |> assign_result(Phoenix.Flash.get(socket.assigns.flash, :sign_in_methods))
     |> assign_methods()}
  end

  # `get_connect_info/2` raises on the dead render, where the session already holds the address.
  defp peer_data(socket), do: if(connected?(socket), do: get_connect_info(socket, :peer_data))

  # The values a controller leaves in the `sign_in_methods` flash, each with the region it fills.
  # A value outside this list is ignored (contracts/http-routes.md § 1).
  defp assign_result(socket, "email_added"),
    do: assign(socket, status: gettext("sign_in_methods.status.email_added"), error: nil)

  defp assign_result(socket, "email_already"),
    do: assign(socket, status: gettext("sign_in_methods.status.email_already"), error: nil)

  defp assign_result(socket, "email_taken"),
    do: assign(socket, status: nil, error: gettext("sign_in_methods.error.email_taken"))

  defp assign_result(socket, "email_taken_google"),
    do: assign(socket, status: nil, error: gettext("sign_in_methods.error.email_taken_google"))

  defp assign_result(socket, "google_added"),
    do: assign(socket, status: gettext("sign_in_methods.status.google_added"), error: nil)

  defp assign_result(socket, "google_cancelled"),
    do: assign(socket, status: gettext("sign_in_methods.status.google_cancelled"), error: nil)

  defp assign_result(socket, "google_already"),
    do: assign(socket, status: gettext("sign_in_methods.status.google_already"), error: nil)

  defp assign_result(socket, "google_taken"),
    do: assign(socket, status: nil, error: gettext("sign_in_methods.error.google_taken"))

  defp assign_result(socket, _other), do: assign(socket, status: nil, error: nil)

  @impl true
  def handle_event("open_add_email", _params, socket) do
    {:noreply, assign(socket, adding_email?: true, email_sent?: false, email_error: nil)}
  end

  def handle_event("request_email", %{"add_email" => %{"address" => address}}, socket)
      when is_binary(address) do
    scope = socket.assigns.current_scope

    opts = [
      purpose: :add_method,
      user_id: scope.user.id,
      locale: scope.user.locale,
      place: place(socket.assigns.client_address)
    ]

    form = to_form(%{"address" => String.slice(address, 0, 300)}, as: :add_email)

    socket =
      case EmailSignIn.request_link(address, opts) do
        {:ok, :queued} ->
          assign(socket, email_sent?: true, email_error: nil, error: nil, status: nil)

        {:error, :invalid_address} ->
          assign(socket,
            email_sent?: false,
            email_error: gettext("sign_in.email.invalid"),
            error: nil
          )

        {:error, {:throttled, seconds}} ->
          wait = EmailSignIn.wait_text_parts(seconds)

          assign(socket,
            email_sent?: false,
            email_error: nil,
            error: EmailSignInHTML.throttled_text(wait)
          )
      end

    {:noreply, assign(socket, :add_email_form, form)}
  end

  def handle_event("request_email", _params, socket), do: {:noreply, socket}

  # Asks before removing: the dialog names the method and is opened by the `.RemoveMethodDialog`
  # hook once it holds the method's name. The list is re-read first, so a stale screen never asks
  # about a method that is gone or is now the only one.
  def handle_event("ask_remove", %{"kind" => kind}, socket) do
    socket = assign_methods(socket)

    case parse_kind(kind) do
      {:ok, kind} -> {:noreply, ask_remove(socket, kind)}
      :error -> {:noreply, socket}
    end
  end

  def handle_event("remove", %{"kind" => kind}, socket) do
    case parse_kind(kind) do
      {:ok, kind} -> {:noreply, remove_method(socket, kind)}
      :error -> {:noreply, socket}
    end
  end

  defp parse_kind("google"), do: {:ok, :google}
  defp parse_kind("email"), do: {:ok, :email}
  defp parse_kind(_other), do: :error

  defp ask_remove(socket, kind) do
    cond do
      not Map.has_key?(socket.assigns.rows, kind) ->
        assign(socket, status: gettext("sign_in_methods.status.already_removed"), error: nil)

      socket.assigns.only_one? ->
        assign(socket, status: nil, error: gettext("sign_in_methods.error.last_method"))

      true ->
        socket
        |> assign(removing: kind, status: nil, error: nil)
        |> push_event("sign-in-methods:open-remove", %{})
    end
  end

  defp remove_method(socket, kind) do
    socket = assign(socket, :removing, nil)

    case SignInMethods.remove(socket.assigns.current_scope, kind) do
      {:ok, %{socket_ids: socket_ids}} ->
        for id <- socket_ids, do: Endpoint.broadcast(id, "disconnect", %{})

        socket
        |> assign(
          status: gettext("sign_in_methods.status.removed", method: method_name(kind)),
          error: nil
        )
        |> refresh_own_address()
        |> assign_methods()

      {:error, :last_method} ->
        socket
        |> assign(status: nil, error: gettext("sign_in_methods.error.last_method"))
        |> assign_methods()

      {:error, :not_connected} ->
        socket
        |> assign(status: gettext("sign_in_methods.status.already_removed"), error: nil)
        |> assign_methods()

      {:error, :failed} ->
        assign(socket, status: nil, error: gettext("sign_in_methods.error.remove_failed"))
    end
  end

  # A removal can change `users.email` (the oldest method's address); the account menu reads it
  # from the scope, so the scope takes the stored row again (FR-006).
  defp refresh_own_address(socket) do
    %{current_scope: scope} = socket.assigns
    assign(socket, :current_scope, %{scope | user: Fretmonk.Repo.reload!(scope.user)})
  end

  defp place(nil), do: "unknown"
  defp place(address), do: address |> :inet.ntoa() |> List.to_string()

  # Re-read on every render path that changes the list; the rows are keyed by kind.
  defp assign_methods(socket) do
    rows = SignInMethods.list(socket.assigns.current_scope)

    socket
    |> assign_new(:status, fn -> nil end)
    |> assign_new(:error, fn -> nil end)
    |> assign(
      rows: Map.new(rows, &{&1.kind, &1}),
      only_one?: length(rows) == 1
    )
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, kinds: @kinds, live_actions: @live_actions)

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section id="sign-in-methods" class="sign-in-methods">
        <.page_header id="sign-in-methods-header">
          <:back>
            <.back_link id="sign-in-methods-back" navigate={~p"/plan"}>
              {gettext("sign_in_methods.back")}
            </.back_link>
          </:back>
          <:title>
            <h1 id="sign-in-methods-title">{gettext("sign_in_methods.title")}</h1>
          </:title>
          <:subtitle>
            <p id="sign-in-methods-subtitle">{gettext("sign_in_methods.subtitle")}</p>
          </:subtitle>
        </.page_header>

        <p id="sign-in-methods-status" class="sign-in-methods-status" role="status">{@status}</p>

        <div id="sign-in-methods-error" class="sign-in-methods-error" role="alert">{@error}</div>

        <%!-- Shown by the client while the socket is down: the changes need the server, so the
        actions go inert and whatever was typed stays where it is (FR-041). --%>
        <div
          id="sign-in-methods-offline"
          class="notice notice-neutral"
          hidden
          phx-disconnected={
            JS.remove_attribute("hidden", to: "#sign-in-methods-offline")
            |> JS.set_attribute({"aria-disabled", "true"}, to: @live_actions)
            |> JS.set_attribute({"aria-disabled", "true"}, to: "#add-email-submit")
          }
          phx-connected={
            JS.set_attribute({"hidden", "hidden"}, to: "#sign-in-methods-offline")
            |> JS.remove_attribute("aria-disabled", to: @live_actions)
            |> JS.remove_attribute("aria-disabled", to: "#add-email-submit")
          }
        >
          <.icon name="hero-information-circle" class="notice-icon" />
          <p class="notice-body">{gettext("sign_in_methods.offline")}</p>
        </div>

        <ul id="sign-in-methods-list" class="sign-in-methods-list">
          <li
            :for={kind <- @kinds}
            id={"sign-in-method-#{kind}"}
            class="card sign-in-method-row"
            data-connected={to_string(Map.has_key?(@rows, kind))}
          >
            <div class="sign-in-method-info">
              <h2 class="sign-in-method-name">{method_name(kind)}</h2>
              <%= if row = @rows[kind] do %>
                <p
                  id={"sign-in-method-#{kind}-address"}
                  class="sign-in-method-address"
                  data-user-data
                >
                  {row.email}
                </p>
                <p id={"sign-in-method-#{kind}-added"} class="sign-in-method-added">
                  {gettext("sign_in_methods.added_on",
                    date: Format.day(row.added_at, @current_scope.user.locale)
                  )}
                </p>
              <% else %>
                <p id={"sign-in-method-#{kind}-missing"} class="sign-in-method-missing">
                  {gettext("sign_in_methods.not_connected")}
                </p>
              <% end %>
            </div>

            <%= if @rows[kind] do %>
              <%= if @only_one? do %>
                <button
                  id={"sign-in-method-#{kind}-remove"}
                  type="button"
                  class="outline-button sign-in-method-action"
                  aria-disabled="true"
                  aria-describedby="sign-in-methods-last-hint"
                >
                  {gettext("sign_in_methods.remove")}
                </button>
              <% else %>
                <button
                  id={"sign-in-method-#{kind}-remove"}
                  type="button"
                  class="outline-button sign-in-method-action"
                  phx-click="ask_remove"
                  phx-value-kind={kind}
                >
                  {gettext("sign_in_methods.remove")}
                </button>
              <% end %>
            <% else %>
              <%= if kind == :google do %>
                <a
                  id="sign-in-method-google-add"
                  href={~p"/auth/google?intent=add"}
                  class="google-button sign-in-method-action"
                  phx-hook="AddGoogle"
                >
                  <img src={~p"/images/google-g.svg"} alt="" width="20" height="20" />
                  <span>{gettext("sign_in_methods.google.add")}</span>
                </a>
              <% else %>
                <button
                  id="sign-in-method-email-add"
                  type="button"
                  class="outline-button sign-in-method-action"
                  phx-click="open_add_email"
                  aria-expanded={to_string(@adding_email?)}
                  aria-controls="add-email-form"
                >
                  {gettext("sign_in_methods.add")}
                </button>
              <% end %>
            <% end %>

            <.form
              :if={kind == :email and @adding_email? and not Map.has_key?(@rows, :email)}
              for={@add_email_form}
              id="add-email-form"
              class="add-email-form"
              phx-submit="request_email"
            >
              <label for="add-email-address" class="field-label">
                {gettext("sign_in_methods.email.add.label")}
              </label>
              <input
                id="add-email-address"
                name={@add_email_form[:address].name}
                value={@add_email_form[:address].value}
                type="email"
                class="text-input"
                autocomplete="email"
                aria-invalid={@email_error && "true"}
                aria-describedby={@email_error && "add-email-error"}
                required
              />
              <p :if={@email_error} id="add-email-error" class="field-error" role="alert">
                {@email_error}
              </p>
              <button id="add-email-submit" type="submit" class="primary-button">
                {gettext("sign_in_methods.email.add.submit")}
              </button>
              <p :if={@email_sent?} id="add-email-sent" class="add-email-sent" role="status">
                {gettext("sign_in_methods.email.add.sent")}
              </p>
            </.form>
          </li>
        </ul>

        <p :if={@only_one?} id="sign-in-methods-last-hint" class="sign-in-methods-hint">
          {gettext("sign_in_methods.last_hint")}
        </p>

        <dialog
          id="remove-method-dialog"
          class="confirm-dialog"
          phx-hook=".RemoveMethodDialog"
          phx-mounted={JS.ignore_attributes(["open"])}
          aria-labelledby="remove-method-title"
          aria-describedby="remove-method-body"
        >
          <h2 id="remove-method-title" class="confirm-dialog-title">
            <%= if @removing do %>
              {gettext("sign_in_methods.remove.title", method: method_name(@removing))}
            <% end %>
          </h2>
          <p id="remove-method-body" class="confirm-dialog-text">
            <%= if @removing do %>
              {gettext("sign_in_methods.remove.body", method: method_name(@removing))}
            <% end %>
          </p>
          <div class="confirm-dialog-actions">
            <button
              :if={@removing}
              id="remove-method-confirm"
              type="button"
              class="outline-button remove-method-confirm"
              phx-click={
                JS.push("remove", value: %{kind: @removing})
                |> JS.dispatch("gr:close-dialog", to: "#remove-method-dialog")
              }
            >
              {gettext("sign_in_methods.remove")}
            </button>
            <button
              id="remove-method-cancel"
              type="button"
              class="secondary-button"
              autofocus
              phx-click={JS.dispatch("gr:close-dialog", to: "#remove-method-dialog")}
            >
              {gettext("sign_in_methods.remove.cancel")}
            </button>
          </div>
        </dialog>

        <script :type={Phoenix.LiveView.ColocatedHook} name=".RemoveMethodDialog">
          // Opens the dialog once the server has filled in the method's name. `dialog.ts` shows it
          // as a modal, remembers the opener and gives focus back on Cancel, close or Escape.
          export default {
            mounted() {
              this.handleEvent("sign-in-methods:open-remove", () => {
                this.el.dispatchEvent(new CustomEvent("gr:open-dialog", {bubbles: true}))
              })
            }
          }
        </script>
      </section>
    </Layouts.frame>
    """
  end

  defp method_name(:google), do: gettext("sign_in_methods.method.google")
  defp method_name(:email), do: gettext("sign_in_methods.method.email")
end
