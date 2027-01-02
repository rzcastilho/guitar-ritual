defmodule FretmonkWeb.AccountMenu do
  @moduledoc """
  The account menu of the top bar (R-07, contracts/ui-shell.md § 2.3).

  A disclosure: a pill trigger showing the avatar and name, and a floating panel
  with the photo, name, email, the connected sign-in methods and a sign-out button. Opening and
  closing are client-side `Phoenix.LiveView.JS` commands. This is the only place
  an email is rendered (FR-006). An account that ever paid gets "Subscription" instead of the
  "Fretmonk Pro" link, whatever the sales state (spec 071, FR-001); others see "Fretmonk Pro" only
  while sales are open (spec 070, FR-017).
  """
  use FretmonkWeb, :html

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.SignInMethods
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Sales, Trials}
  alias Fretmonk.Languages
  alias Phoenix.LiveView.JS

  attr :current_scope, Fretmonk.Accounts.Scope, required: true

  def account_menu(assigns) do
    assigns = assign(assigns, :user, assigns.current_scope.user)
    assigns = assign(assigns, :name, Accounts.display_name(assigns.user))
    assigns = assign(assigns, :methods, SignInMethods.list(assigns.current_scope))
    assigns = assign(assigns, :sales_open?, Sales.open?())
    assigns = assign(assigns, :ever_paid?, Billing.ever_paid?(assigns.current_scope))
    assigns = assign(assigns, :trial, Trials.menu_line(assigns.current_scope))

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
        <p id="account-provider" class="account-provider">{providers_label(@methods)}</p>
        <.language_control language={@user.locale} />
        <.theme_control theme={Accounts.theme(@user)} />
        <.session_end_animation_control enabled={@user.animate_session_end} />
        <%!-- The only trace of paid plans outside their own page; absent while sales are closed (070). --%>
        <.link
          :if={@ever_paid?}
          id="account-menu-subscription"
          navigate={~p"/account/subscription"}
          class="outline-button account-action"
        >
          {gettext("account.subscription.menu")}
        </.link>
        <%!-- While the trial runs, "Fretmonk Pro" becomes the trial line; it links to the same page (072). --%>
        <.link
          :if={@trial}
          id="account-menu-trial"
          navigate={~p"/account/pro"}
          class="outline-button account-action account-trial"
        >
          <span>
            {ngettext("trial.menu.days.one", "trial.menu.days.other", @trial.days_left,
              count: @trial.days_left
            )}
          </span>
          <span :if={@trial.show_end_date?} id="account-menu-trial-end" class="account-trial-end">
            {gettext("trial.menu.ends_on",
              date: FretmonkWeb.Format.day(@trial.ends_at, @user.locale)
            )}
          </span>
        </.link>
        <.link
          :if={@sales_open? and not @ever_paid? and is_nil(@trial)}
          id="account-menu-pro"
          navigate={~p"/account/pro"}
          class="outline-button account-action"
        >
          {gettext("account.pro.menu")}
        </.link>
        <.link
          id="account-reminders-link"
          navigate={~p"/account/reminders"}
          class="outline-button account-action"
        >
          {gettext("account.reminders.menu")}
        </.link>
        <.link
          id="account-sign-in-methods-link"
          navigate={~p"/account/sign-in-methods"}
          class="outline-button account-action"
        >
          {gettext("account.sign_in_methods.menu")}
        </.link>
        <div id="account-install" class="account-install" phx-hook="InstallApp" hidden>
          <button
            id="account-install-button"
            type="button"
            class="outline-button account-action"
            aria-expanded="false"
            aria-controls="account-install-help"
          >
            {gettext("account.install.menu")}
          </button>
          <div id="account-install-help" class="account-install-help" hidden>
            <ol>
              <li>{gettext("account.install.step_menu")}</li>
              <li>{gettext("account.install.step_choose")}</li>
              <li>{gettext("account.install.step_open")}</li>
            </ol>
            <p>{gettext("account.install.other_browser")}</p>
          </div>
        </div>
        <.link
          id="account-export-link"
          navigate={~p"/account/export"}
          class="outline-button account-action"
        >
          {gettext("account.export.menu")}
        </.link>
        <.link
          id="account-delete-link"
          navigate={~p"/account/delete"}
          class="outline-button account-action"
        >
          {gettext("account.delete.menu")}
        </.link>
        <.form
          for={%{}}
          id="sign-out-form"
          action={~p"/sign-out"}
          method="delete"
          class="account-sign-out"
          phx-hook="SignOutGuard"
        >
          <%!-- The hook owns only `hidden` and the warning text: the labels stay the server's, so they
          follow a language switch. --%>
          <button
            id="sign-out"
            type="submit"
            class="outline-button"
            phx-mounted={JS.ignore_attributes("hidden")}
          >
            {gettext("account.sign_out")}
          </button>
          <%!-- Shown by the SignOutGuard hook when facts still wait on this device. --%>
          <div
            id="sign-out-warning"
            class="sign-out-warning"
            phx-mounted={JS.ignore_attributes("hidden")}
            hidden
          >
            <p
              id="sign-out-warning-text"
              class="sign-out-warning-text"
              tabindex="-1"
              role="status"
              phx-update="ignore"
            >
            </p>
            <button id="sign-out-confirm" type="button" class="outline-button sign-out-confirm">
              {gettext("account.sign_out.confirm")}
            </button>
            <button id="sign-out-cancel" type="button" class="outline-button">
              {gettext("account.sign_out.cancel")}
            </button>
          </div>
        </.form>
      </div>
    </div>
    """
  end

  # Every connected method in row order, "Google · Email" (FR-006).
  defp providers_label(methods), do: Enum.map_join(methods, " · ", &method_name(&1.kind))

  defp method_name(:google), do: gettext("sign_in_methods.method.google")
  defp method_name(:email), do: gettext("sign_in_methods.method.email")

  attr :language, :string, required: true

  # Segmented control with one option per supported language, each named in its own language
  # (contracts/ui-language-control.md). The `LanguageControl` hook owns the DOM after mount,
  # hence `phx-update="ignore"`.
  defp language_control(assigns) do
    assigns = assign(assigns, :options, Languages.all())

    ~H"""
    <div
      id="language-control"
      class="theme-preference language-preference"
      role="group"
      aria-labelledby="language-control-label"
      phx-hook="LanguageControl"
      phx-update="ignore"
      data-seq-start="0"
    >
      <p id="language-control-label" class="theme-label">{gettext("account.language.label")}</p>
      <div id="language-options" class="theme-options segmented">
        <button
          :for={option <- @options}
          id={"language-option-#{option.code}"}
          type="button"
          class="theme-option segmented-option"
          data-language-value={option.code}
          lang={option.code}
          aria-pressed={to_string(option.code == @language)}
        >
          {option.native_name}
        </button>
      </div>
      <div id="language-save-status" class="save-indicator theme-save-status"></div>
      <p id="language-announcement" class="theme-announcement" role="status" aria-live="polite"></p>
    </div>
    """
  end

  attr :theme, :atom, required: true

  # Segmented System / Dark / Light control (contracts/ui-theme-control.md § 1). The
  # `ThemeControl` hook owns the DOM after mount, hence `phx-update="ignore"`.
  defp theme_control(assigns) do
    assigns = assign(assigns, :options, [:system, :dark, :light])

    ~H"""
    <div id="theme-preference" class="theme-preference" phx-hook="ThemeControl" phx-update="ignore">
      <p id="theme-label" class="theme-label">{gettext("account.theme.label")}</p>
      <div
        id="theme-options"
        class="theme-options segmented"
        role="group"
        aria-labelledby="theme-label"
      >
        <button
          :for={option <- @options}
          id={"theme-option-#{option}"}
          type="button"
          class="theme-option segmented-option"
          data-theme-value={option}
          aria-pressed={to_string(option == @theme)}
        >
          {option_label(option)}
        </button>
      </div>
      <div id="theme-save-status" class="save-indicator theme-save-status"></div>
      <p id="theme-announcement" class="theme-announcement" role="status"></p>
    </div>
    """
  end

  attr :enabled, :boolean, required: true

  # On / Off control for the session-end logo animation (026, 05-brand.md § 3). The
  # `SessionEndAnimationControl` hook owns the DOM after mount, hence `phx-update="ignore"`.
  defp session_end_animation_control(assigns) do
    assigns = assign(assigns, :options, [true, false])

    ~H"""
    <div
      id="session-end-animation-preference"
      class="theme-preference session-end-animation-preference"
      phx-hook="SessionEndAnimationControl"
      phx-update="ignore"
    >
      <p id="session-end-animation-label" class="theme-label">
        {gettext("account.session_end_animation.label")}
      </p>
      <div
        id="session-end-animation-options"
        class="theme-options segmented"
        role="group"
        aria-labelledby="session-end-animation-label"
      >
        <button
          :for={option <- @options}
          id={"session-end-animation-#{if option, do: "on", else: "off"}"}
          type="button"
          class="theme-option segmented-option"
          data-enabled={to_string(option)}
          aria-pressed={to_string(option == @enabled)}
        >
          {if option,
            do: gettext("account.session_end_animation.on"),
            else: gettext("account.session_end_animation.off")}
        </button>
      </div>
      <p id="session-end-animation-status" class="theme-announcement" role="status"></p>
    </div>
    """
  end

  defp option_label(:system), do: gettext("account.theme.option.system")
  defp option_label(:dark), do: gettext("account.theme.option.dark")
  defp option_label(:light), do: gettext("account.theme.option.light")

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
