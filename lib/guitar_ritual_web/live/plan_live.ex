defmodule GuitarRitualWeb.PlanLive do
  @moduledoc """
  The weekly plan (contracts/ui-plan-screen.md, contracts/plan-sync-protocol.md).

  The server renders the empty state, the header and the exercise library; the week and the
  selected block are drawn by the `PlanBoard` hook, which asks for the stored plan with `load`
  and sends every edit as a `change`. Neither payload is ever logged (R-02, R-19).
  """
  use GuitarRitualWeb, :live_view

  import GuitarRitualWeb.ExerciseComponents, only: [confirm_dialog: 1]
  import GuitarRitualWeb.PlanComponents

  alias GuitarRitual.Exercises
  alias GuitarRitual.Exercises.{Category, FaultInjection}
  alias GuitarRitual.Plans

  @max_query_length 200

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    {:ok,
     socket
     |> assign(plan: Plans.get_plan(scope))
     |> assign(q: "", category: nil, shown_count: 0, total_count: 0, own_count: 0)
     |> stream(:library, [])
     |> load_library()}
  end

  @impl true
  def handle_event("create_plan", _params, socket) do
    case Plans.create_plan(socket.assigns.current_scope) do
      # The library was loaded while hidden, so its stream items were never rendered.
      {:ok, plan} -> {:noreply, socket |> assign(plan: plan) |> load_library()}
      {:error, _changeset} -> {:noreply, socket}
    end
  end

  def handle_event("library_filter", params, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.slice(0, @max_query_length)
    {:noreply, socket |> assign(q: q) |> load_library()}
  end

  def handle_event("library_category", params, socket) do
    category = params |> Map.get("category") |> Category.parse()
    {:noreply, socket |> assign(category: category) |> load_library()}
  end

  def handle_event("clear_filters", _params, socket),
    do: {:noreply, socket |> assign(q: "", category: nil) |> load_library()}

  def handle_event("load", _params, socket),
    do: {:reply, load_reply(socket.assigns.current_scope), socket}

  def handle_event("change", params, socket) do
    {:reply, change_reply(socket.assigns.current_scope, params), socket}
  end

  # A database failure answers `retry`; the board shows its failure block with "Try again" (R-04).
  defp load_reply(scope) do
    FaultInjection.maybe_delay!({:load, "plan"})
    FaultInjection.maybe_fail!({:load, "plan"})

    case Plans.snapshot(scope) do
      nil ->
        %{status: "no_plan"}

      snapshot ->
        %{
          status: "ok",
          plan: %{id: snapshot.plan_id, name: snapshot.name, blocks: snapshot.blocks}
        }
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> %{status: "retry"}
  end

  # A database failure is not the user's fault: the client keeps the change and retries.
  defp change_reply(scope, params) do
    case Plans.apply_change(scope, params) do
      {:ok, payload} ->
        Map.put(payload, :status, "ok")

      {:invalid, errors} ->
        %{status: "invalid", errors: translate_errors(errors)}

      {:full, day} ->
        %{status: "full", day: day, message: dgettext("errors", "plan.error.day_full")}

      {:unavailable, _direction} ->
        %{status: "unavailable", message: gettext("plan.error.generic")}

      :gone ->
        %{status: "gone", message: gettext("plan.status.gone")}
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      %{status: "retry", message: gettext("plan.error.generic")}
  end

  defp translate_errors(errors),
    do:
      Map.new(errors, fn {field, key} ->
        {field, Gettext.dgettext(GuitarRitualWeb.Gettext, "errors", key)}
      end)

  defp load_library(socket) do
    scope = socket.assigns.current_scope

    exercises =
      Exercises.list_library(scope, q: socket.assigns.q, category: socket.assigns.category)

    %{own: own, templates: templates} = Exercises.library_counts(scope)

    socket
    |> assign(shown_count: length(exercises), total_count: own + templates, own_count: own)
    |> stream(:library, exercises, reset: true)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <%= if @plan do %>
        <.page_header id="plan-header">
          <:title>
            <h1 id="plan-heading">{@plan.name}</h1>
          </:title>
          <:subtitle>
            <p id="plan-intro">{gettext("plan.intro")}</p>
          </:subtitle>
          <:aside>
            <div
              id="plan-save-indicator"
              class="save-indicator"
              role="status"
              phx-update="ignore"
            >
            </div>
            <dl id="plan-summary" class="inline-stats">
              <div class="inline-stat">
                <dt>{gettext("plan.week_total")}</dt>
                <dd id="week-total" class="gr-numeral" phx-update="ignore"></dd>
              </div>
              <div class="inline-stat">
                <dt>{gettext("plan.study_days")}</dt>
                <dd id="study-days" class="gr-numeral" phx-update="ignore"></dd>
              </div>
            </dl>
            <.link navigate={~p"/practice"} id="practice-today" class="primary-button action-link">
              {gettext("plan.practice_today")}
            </.link>
          </:aside>
        </.page_header>

        <div class="plan-layout">
          <.library_panel
            streams={@streams}
            q={@q}
            category={@category}
            total_count={@total_count}
            own_count={@own_count}
            shown_count={@shown_count}
          />

          <div id="plan-main" class="plan-main">
            <div id="plan-board" class="plan-board" phx-hook="PlanBoard" phx-update="ignore"></div>
          </div>
        </div>

        <div id="plan-alert" role="alert" class="exercise-alert" phx-update="ignore"></div>

        <.confirm_dialog
          id="plan-leave-dialog"
          title={gettext("plan.leave.title")}
          body={gettext("plan.leave.body")}
        >
          <:actions>
            <button type="button" id="plan-leave-stay" class="primary-button">
              {gettext("plan.leave.stay")}
            </button>
            <button type="button" id="plan-leave-discard" class="secondary-button">
              {gettext("plan.leave.discard")}
            </button>
          </:actions>
        </.confirm_dialog>
      <% else %>
        <.page_header id="plan-header">
          <:title>
            <h1 id="plan-heading">{gettext("page_title.plan")}</h1>
          </:title>
        </.page_header>
        <.empty_state />
      <% end %>
    </Layouts.frame>
    """
  end
end
