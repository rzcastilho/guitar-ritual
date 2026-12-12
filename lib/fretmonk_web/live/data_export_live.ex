defmodule FretmonkWeb.DataExportLive do
  @moduledoc """
  The export screen (contracts/ui-export-screen.md).

  Opening it generates nothing (FR-003). The `DataExport` hook posts the form, saves the
  response as a file and owns the state attributes of the controls; all texts are rendered
  here, so they follow a language switch.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1, back_link: 1]

  alias Phoenix.LiveView.JS

  @contents ~w(account exercises plans tempo_log sessions)a
  @owned_attributes ["hidden", "disabled", "aria-busy", "aria-disabled", "data-export-state"]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: gettext("account.export.page_title"))}
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:contents, Enum.map(@contents, &{&1, content_text(&1)}))
      |> assign(:owned, @owned_attributes)

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section id="data-export" class="data-export">
        <.page_header id="data-export-header">
          <:back>
            <.back_link id="data-export-back" navigate={~p"/plan"}>
              {gettext("account.export.back")}
            </.back_link>
          </:back>
          <:title>
            <h1 id="data-export-title">{gettext("account.export.title")}</h1>
          </:title>
          <:subtitle>
            <p id="data-export-subtitle">{gettext("account.export.subtitle")}</p>
          </:subtitle>
        </.page_header>

        <div id="data-export-contents" class="card data-export-card">
          <h2 id="data-export-contents-heading" class="data-export-heading">
            {gettext("account.export.contents.heading")}
          </h2>
          <ul class="data-export-list">
            <li :for={{key, text} <- @contents} id={"data-export-includes-#{key}"}>
              <.icon name="hero-check" class="data-export-list-icon" />
              <span>{text}</span>
            </li>
          </ul>
        </div>

        <div id="data-export-exclusions" class="card data-export-card">
          <h2 id="data-export-exclusions-heading" class="data-export-heading">
            {gettext("account.export.exclusions.heading")}
          </h2>
          <ul class="data-export-list">
            <li id="data-export-excludes-recordings">
              <.icon name="hero-minus" class="data-export-list-icon" />
              <span>{gettext("account.export.exclusions.recordings")}</span>
            </li>
            <li id="data-export-excludes-internal">
              <.icon name="hero-minus" class="data-export-list-icon" />
              <span>{gettext("account.export.exclusions.internal")}</span>
            </li>
          </ul>
        </div>

        <.form
          for={%{}}
          id="data-export-form"
          action={~p"/account/export"}
          method="post"
          class="data-export-form"
          phx-hook="DataExport"
          data-export-state="idle"
          data-signin-url={~p"/sign-in?#{[return_to: ~p"/account/export"]}"}
          phx-mounted={JS.ignore_attributes(@owned)}
        >
          <button
            id="data-export-submit"
            type="submit"
            class="primary-button"
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <.icon name="hero-arrow-down-tray" />
            {gettext("account.export.action")}
          </button>

          <p
            id="data-export-status"
            class="data-export-status"
            role="status"
            aria-live="polite"
            data-busy-text={gettext("account.export.busy")}
            data-done-text={gettext("account.export.done")}
          >
          </p>

          <p
            id="data-export-busy"
            class="data-export-busy"
            hidden
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <span class="save-spinner" aria-hidden="true"></span>
            <span>{gettext("account.export.busy")}</span>
          </p>

          <div
            id="data-export-error"
            class="notice notice-error"
            role="alert"
            hidden
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <.icon name="hero-exclamation-triangle" class="notice-icon" />
            <div class="notice-body">
              <p class="notice-title">{gettext("account.export.error.title")}</p>
              <p>{gettext("account.export.error.body")}</p>
              <button id="data-export-retry" type="button" class="outline-button">
                {gettext("account.export.retry")}
              </button>
            </div>
          </div>

          <div
            id="data-export-offline"
            class="notice notice-neutral"
            hidden
            phx-mounted={JS.ignore_attributes(@owned)}
          >
            <.icon name="hero-information-circle" class="notice-icon" />
            <p class="notice-body">{gettext("account.export.offline")}</p>
          </div>
        </.form>
      </section>
    </Layouts.frame>
    """
  end

  defp content_text(:account), do: gettext("account.export.contents.account")
  defp content_text(:exercises), do: gettext("account.export.contents.exercises")
  defp content_text(:plans), do: gettext("account.export.contents.plans")
  defp content_text(:tempo_log), do: gettext("account.export.contents.tempo_log")
  defp content_text(:sessions), do: gettext("account.export.contents.sessions")
end
