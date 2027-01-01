defmodule FretmonkWeb.AccountDeleteLive do
  @moduledoc """
  The delete-account screen (contracts/ui-delete-screen.md).

  Opening it writes nothing (FR-001). The `AccountDelete` hook arms the button when the typed
  word matches, posts the form and owns the state attributes of the controls; all texts are
  rendered here, so they follow a language switch.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1, back_link: 1]

  alias Fretmonk.Billing
  alias FretmonkWeb.{AccountDeletion, PublicPages}
  alias Phoenix.LiveView.JS

  @erased ~w(exercises plans blocks tempo_log sessions publications)a
  @owned_attributes [
    "hidden",
    "disabled",
    "aria-busy",
    "aria-disabled",
    "aria-invalid",
    "data-armed",
    "data-delete-state"
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("account.delete.page_title"))
     |> assign(:delete_notice, Billing.delete_notice(socket.assigns.current_scope))}
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:erased, Enum.map(@erased, &{&1, erased_text(&1)}))
      |> assign(:owned, @owned_attributes)
      |> assign(:word, AccountDeletion.confirmation_word(assigns.current_scope.user.locale))
      |> assign(:terms_path, PublicPages.path(:terms, notice_locale(assigns.current_scope.user)))

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section id="account-delete" class="account-delete">
        <.page_header id="account-delete-header">
          <:back>
            <.back_link id="account-delete-back" navigate={~p"/plan"}>
              {gettext("account.delete.back")}
            </.back_link>
          </:back>
          <:title>
            <h1 id="account-delete-title">{gettext("account.delete.title")}</h1>
          </:title>
          <:subtitle>
            <p id="account-delete-subtitle">{gettext("account.delete.subtitle")}</p>
          </:subtitle>
        </.page_header>

        <div id="account-delete-erased" class="card account-delete-card">
          <h2 id="account-delete-erased-heading" class="account-delete-heading">
            {gettext("account.delete.erased.heading")}
          </h2>
          <ul class="account-delete-list">
            <li :for={{key, text} <- @erased} id={"account-delete-erases-#{key}"}>
              <.icon name="hero-minus" class="account-delete-list-icon" />
              <span>{text}</span>
            </li>
          </ul>
        </div>

        <div id="account-delete-export" class="card account-delete-card">
          <h2 id="account-delete-export-heading" class="account-delete-heading">
            {gettext("account.delete.export.heading")}
          </h2>
          <p class="account-delete-text">{gettext("account.delete.export.text")}</p>
          <.link
            id="account-delete-export-link"
            navigate={~p"/account/export"}
            class="outline-button"
          >
            <.icon name="hero-arrow-down-tray" />
            {gettext("account.delete.export.link")}
          </.link>
        </div>

        <div id="account-delete-recordings" class="notice notice-neutral">
          <.icon name="hero-information-circle" class="notice-icon" />
          <p class="notice-body">{gettext("account.delete.recordings")}</p>
        </div>

        <div
          :if={@delete_notice == :subscription_ends}
          id="delete-subscription-notice"
          class="notice notice-neutral"
        >
          <.icon name="hero-information-circle" class="notice-icon" />
          <p class="notice-body">
            {gettext("account.delete.subscription.notice")}
            <.link id="delete-subscription-terms" href={@terms_path}>
              {gettext("account.delete.subscription.terms")}
            </.link>
          </p>
        </div>

        <.form
          for={%{}}
          id="account-delete-form"
          action={~p"/account/delete"}
          method="post"
          class="account-delete-form"
          phx-hook="AccountDelete"
          data-confirm-word={@word}
          data-delete-state="idle"
          data-signin-url={~p"/sign-in"}
          phx-mounted={JS.ignore_attributes(@owned)}
        >
          <div class="field">
            <label
              id="account-delete-confirmation-label"
              for="account-delete-confirmation"
              class="field-label"
            >
              {gettext("account.delete.confirm_label", word: @word)}
            </label>
            <input
              type="text"
              id="account-delete-confirmation"
              class="block-input"
              name="confirmation"
              autocomplete="off"
              autocapitalize="characters"
              spellcheck="false"
              aria-describedby="account-delete-confirmation-hint"
              phx-mounted={JS.ignore_attributes(@owned)}
            />
            <p id="account-delete-confirmation-hint" class="account-delete-hint">
              {gettext("account.delete.confirm_hint")}
            </p>
            <p
              id="account-delete-mismatch"
              class="field-error"
              data-mismatch-text={gettext("account.delete.mismatch")}
            >
            </p>
          </div>

          <div class="account-delete-actions">
            <.link id="account-delete-cancel" navigate={~p"/plan"} class="outline-button">
              {gettext("account.delete.cancel")}
            </.link>
            <button
              id="account-delete-submit"
              type="submit"
              class="outline-button"
              disabled
              aria-disabled="true"
              phx-mounted={JS.ignore_attributes(@owned)}
            >
              <.icon name="hero-trash" />
              {gettext("account.delete.action")}
            </button>
          </div>

          <p
            id="account-delete-status"
            class="account-delete-status"
            role="status"
            aria-live="polite"
            data-armed-text={gettext("account.delete.armed")}
            data-busy-text={gettext("account.delete.busy")}
            data-offline-text={gettext("account.delete.offline")}
          >
          </p>

          <p
            id="account-delete-busy"
            class="account-delete-busy"
            hidden
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <span class="save-spinner" aria-hidden="true"></span>
            <span>{gettext("account.delete.busy")}</span>
          </p>

          <div
            id="account-delete-error"
            class="notice notice-error"
            role="alert"
            hidden
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <.icon name="hero-exclamation-triangle" class="notice-icon" />
            <div class="notice-body">
              <p class="notice-title">{gettext("account.delete.error.title")}</p>
              <p>{gettext("account.delete.error.body")}</p>
              <button id="account-delete-retry" type="button" class="outline-button">
                {gettext("account.delete.retry")}
              </button>
            </div>
          </div>

          <div
            id="account-delete-offline"
            class="notice notice-neutral"
            hidden
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <.icon name="hero-information-circle" class="notice-icon" />
            <p class="notice-body">{gettext("account.delete.offline")}</p>
          </div>
        </.form>
      </section>
    </Layouts.frame>
    """
  end

  # A pseudo locale (tests) names no language; the link then follows the default one.
  defp notice_locale(%{locale: locale}),
    do: if(Fretmonk.Languages.supported?(locale), do: locale, else: Fretmonk.Languages.default())

  defp erased_text(:exercises), do: gettext("account.delete.erased.exercises")
  defp erased_text(:plans), do: gettext("account.delete.erased.plans")
  defp erased_text(:blocks), do: gettext("account.delete.erased.blocks")
  defp erased_text(:tempo_log), do: gettext("account.delete.erased.tempo_log")
  defp erased_text(:sessions), do: gettext("account.delete.erased.sessions")
  defp erased_text(:publications), do: gettext("account.delete.erased.publications")
end
