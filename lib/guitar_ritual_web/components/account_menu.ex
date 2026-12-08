defmodule GuitarRitualWeb.AccountMenu do
  @moduledoc """
  The account menu of the top bar (R-07, contracts/ui-shell.md § 2.3).

  A disclosure: a pill trigger showing the avatar and name, and a floating panel
  with the photo, name, email, provider and a sign-out button. Opening and
  closing are client-side `Phoenix.LiveView.JS` commands. This is the only place
  an email is rendered (FR-006).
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
        <.avatar
          id="account-menu-avatar"
          placeholder_id="account-menu-placeholder"
          user={@user}
          size={36}
        />
        <span class="account-menu-name" data-user-data>{@name}</span>
        <.icon name="hero-chevron-down" class="account-menu-chevron" />
      </button>
      <div id="account-menu-panel" class="account-menu-panel" hidden>
        <.avatar
          id="account-photo"
          placeholder_id="account-photo-placeholder"
          user={@user}
          size={48}
        />
        <p id="account-name" class="account-name" data-user-data>{@name}</p>
        <p id="account-email" class="account-email" data-user-data>{@user.email}</p>
        <p id="account-provider" class="account-provider">{gettext("account.provider.google")}</p>
        <.form for={%{}} action={~p"/sign-out"} method="delete" class="account-sign-out">
          <button id="sign-out" type="submit" class="outline-button">
            {gettext("account.sign_out")}
          </button>
        </.form>
      </div>
    </div>
    """
  end

  defp toggle do
    JS.toggle_attribute({"aria-expanded", "true", "false"}, to: "#account-menu-trigger")
    |> JS.toggle_attribute({"hidden", "hidden"}, to: "#account-menu-panel")
    |> JS.focus_first(to: "#account-menu-panel")
  end

  defp close do
    JS.set_attribute({"aria-expanded", "false"}, to: "#account-menu-trigger")
    |> JS.set_attribute({"hidden", "hidden"}, to: "#account-menu-panel")
  end
end
