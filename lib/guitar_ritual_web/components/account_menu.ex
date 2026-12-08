defmodule GuitarRitualWeb.AccountMenu do
  @moduledoc """
  The account menu of the internal frame (R-12, contracts/ui-screens.md § 5).

  A disclosure: a trigger button showing the photo and name, and a panel with
  the photo, name, email, provider and the sign-out link. Opening and closing
  are client-side `Phoenix.LiveView.JS` commands. This is the only place an
  email is rendered (FR-006).
  """
  use GuitarRitualWeb, :html

  alias GuitarRitual.Accounts
  alias Phoenix.LiveView.JS

  attr :current_scope, GuitarRitual.Accounts.Scope, required: true

  def account_menu(assigns) do
    assigns = assign(assigns, :user, assigns.current_scope.user)
    assigns = assign(assigns, :name, Accounts.display_name(assigns.user))

    ~H"""
    <div
      id="account-menu"
      class="account-menu"
      phx-click-away={close()}
      phx-window-keydown={close() |> JS.focus(to: "#account-menu-trigger")}
      phx-key="Escape"
    >
      <button
        id="account-menu-trigger"
        type="button"
        class="account-menu-trigger"
        aria-expanded="false"
        aria-controls="account-menu-panel"
        aria-label={gettext("account.menu.open", name: @name)}
        phx-click={toggle()}
      >
        <img
          :if={@user.photo_url}
          id="account-menu-avatar"
          class="account-avatar"
          src={@user.photo_url}
          alt=""
          referrerpolicy="no-referrer"
        />
        <span :if={!@user.photo_url} id="account-menu-placeholder">
          <.icon name="hero-user-circle" class="account-avatar account-menu-placeholder" />
        </span>
        <span class="account-menu-name" data-user-data>{@name}</span>
      </button>
      <div
        id="account-menu-panel"
        class="account-menu-panel"
        hidden
      >
        <img
          :if={@user.photo_url}
          id="account-photo"
          class="account-photo"
          src={@user.photo_url}
          alt=""
          referrerpolicy="no-referrer"
        />
        <span :if={!@user.photo_url} id="account-photo-placeholder">
          <.icon name="hero-user-circle" class="account-photo account-photo-placeholder" />
        </span>
        <p id="account-name" class="account-name" data-user-data>{@name}</p>
        <p id="account-email" class="account-email" data-user-data>{@user.email}</p>
        <p id="account-provider" class="account-provider">{gettext("account.provider.google")}</p>
        <.link id="sign-out" href={~p"/sign-out"} method="delete">
          {gettext("account.sign_out")}
        </.link>
      </div>
    </div>
    """
  end

  defp toggle do
    JS.toggle_attribute({"aria-expanded", "true", "false"}, to: "#account-menu-trigger")
    |> JS.toggle_attribute({"hidden", "hidden"}, to: "#account-menu-panel")
  end

  defp close do
    JS.set_attribute({"aria-expanded", "false"}, to: "#account-menu-trigger")
    |> JS.set_attribute({"hidden", "hidden"}, to: "#account-menu-panel")
  end
end
