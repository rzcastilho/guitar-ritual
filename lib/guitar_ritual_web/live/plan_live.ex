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
  alias GuitarRitual.Plans.Plan

  @max_query_length 200

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(plan: nil, active_id: nil, active_name: nil, no_active?: false)
     |> assign(request_id: Ecto.UUID.generate(), action_status: nil, next_status: nil)
     |> assign(open_rename: nil)
     |> assign(name_form: nil, name_mode: nil, name_error: nil)
     |> stream_configure(:plans, dom_id: &"plans-#{&1.id}")
     |> stream(:plans, [])
     |> assign(q: "", category: nil, shown_count: 0, total_count: 0, own_count: 0)
     |> stream(:library, [])
     |> load_library()}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    scope = socket.assigns.current_scope

    case select_plan(scope, params) do
      {:ok, plan} ->
        {:noreply,
         socket
         |> assign(plan: plan, action_status: socket.assigns.next_status, next_status: nil)
         |> close_name_form()
         |> open_rename_for_copy(plan)
         |> load_plans()
         |> load_library()}

      :not_found ->
        {:noreply,
         socket
         |> put_flash(:error, gettext("plan.not_found"))
         |> push_patch(to: ~p"/plan", replace: true)}
    end
  end

  # `/plan/:id` selects that plan; `/plan` the default one (possibly none).
  defp select_plan(scope, %{"id" => id}) do
    case Plans.get_plan(scope, id) do
      nil -> :not_found
      plan -> {:ok, plan}
    end
  end

  defp select_plan(scope, _params), do: {:ok, Plans.default_plan(scope)}

  @impl true
  def handle_event("create_plan", params, socket) do
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn ->
           Plans.create_plan(socket.assigns.current_scope, request_id, :default)
         end) do
      {:ok, %{plan: plan}} ->
        {:noreply, created(socket, plan)}

      {:limit, limit} ->
        {:noreply, put_flash(socket, :error, limit_message(limit))}

      _refusal ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("new_plan", _params, socket),
    do: {:noreply, open_name_form(socket, :new, "")}

  def handle_event("rename_plan", _params, %{assigns: %{plan: plan}} = socket) when plan != nil,
    do: {:noreply, open_name_form(socket, :rename, plan.name)}

  def handle_event("rename_plan", _params, socket), do: {:noreply, socket}

  def handle_event("duplicate_plan", params, %{assigns: %{plan: plan}} = socket)
      when plan != nil do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.duplicate_plan(scope, request_id, plan.id) end) do
      {:ok, %{plan: copy}} ->
        {:noreply,
         socket
         |> assign(
           request_id: Ecto.UUID.generate(),
           next_status: gettext("plan.status.duplicated"),
           open_rename: copy.id
         )
         |> push_patch(to: ~p"/plan/#{copy.id}")}

      {:limit, limit} ->
        {:noreply, put_flash(socket, :error, limit_message(limit))}

      :gone ->
        {:noreply, not_found(socket)}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("duplicate_plan", _params, socket), do: {:noreply, socket}

  def handle_event("ask_delete", _params, socket),
    do: {:noreply, assign(socket, request_id: Ecto.UUID.generate())}

  def handle_event("cancel_delete", _params, socket), do: {:noreply, socket}

  def handle_event("confirm_delete", %{"plan_id" => plan_id} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.delete_plan(scope, request_id, plan_id) end) do
      {:ok, _deleted} ->
        {:noreply,
         socket
         |> assign(request_id: Ecto.UUID.generate(), next_status: gettext("plan.status.deleted"))
         |> push_patch(to: ~p"/plan")}

      :gone ->
        {:noreply, not_found(socket)}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("close_plan_form", _params, socket), do: {:noreply, close_name_form(socket)}

  def handle_event("validate_plan_name", %{"plan" => %{"name" => name}}, socket) do
    {:noreply,
     assign(socket, name_form: build_name_form(name), name_error: name_error(to_string(name)))}
  end

  def handle_event("save_new_plan", %{"plan" => %{"name" => name}} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.create_plan(scope, request_id, to_string(name)) end) do
      {:ok, %{plan: plan}} ->
        {:noreply, created(socket, plan)}

      {:invalid, errors} ->
        {:noreply, invalid_name(socket, name, errors)}

      {:limit, limit} ->
        {:noreply, put_flash(socket, :error, limit_message(limit))}

      _refusal ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("save_rename", %{"plan" => %{"name" => name}} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case socket.assigns.plan &&
           guarded(fn ->
             Plans.rename_plan(scope, request_id, socket.assigns.plan.id, to_string(name))
           end) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(
           request_id: Ecto.UUID.generate(),
           action_status: gettext("plan.status.renamed")
         )
         |> close_name_form()
         |> reload_selected()
         |> load_plans()}

      {:invalid, errors} ->
        {:noreply, invalid_name(socket, name, errors)}

      :gone ->
        {:noreply, not_found(socket)}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("activate_plan", %{"plan_id" => plan_id, "request_id" => request_id}, socket) do
    scope = socket.assigns.current_scope

    case guarded(fn -> Plans.activate_plan(scope, request_id, plan_id) end) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(
           request_id: Ecto.UUID.generate(),
           action_status: gettext("plan.status.activated")
         )
         |> reload_selected()
         |> load_plans()}

      :gone ->
        {:noreply, not_found(socket)}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("refresh_plans", _params, socket) do
    scope = socket.assigns.current_scope
    selected = socket.assigns.plan

    if selected && Plans.get_plan(scope, selected.id) do
      {:noreply, load_plans(socket)}
    else
      {:noreply, not_found(socket)}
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

  def handle_event("load", %{"plan_id" => plan_id}, socket),
    do: {:reply, load_reply(socket.assigns.current_scope, plan_id), socket}

  def handle_event("load", _params, socket), do: {:reply, plan_gone_reply(), socket}

  def handle_event("change", params, socket) do
    {:reply, change_reply(socket.assigns.current_scope, params), socket}
  end

  # A database failure answers `retry`; the board shows its failure block with "Try again" (R-04).
  defp load_reply(scope, plan_id) do
    FaultInjection.maybe_delay!({:load, "plan"}, scope.user.id)
    FaultInjection.maybe_fail!({:load, "plan"}, scope.user.id)

    case Plans.snapshot(scope, plan_id) do
      nil ->
        plan_gone_reply()

      snapshot ->
        %{
          status: "ok",
          plan: %{
            id: snapshot.plan_id,
            name: snapshot.name,
            active: snapshot.active,
            blocks: snapshot.blocks
          }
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

      :plan_gone ->
        plan_gone_reply()
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      %{status: "retry", message: gettext("plan.error.generic")}
  end

  # A database failure is not the user's fault: nothing changed, say so.
  defp guarded(fun) do
    fun.()
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> :failed
  end

  # A created plan is selected; the status survives the patch to its page.
  defp created(socket, plan) do
    socket
    |> assign(request_id: Ecto.UUID.generate(), next_status: gettext("plan.status.created"))
    |> close_name_form()
    |> push_patch(to: ~p"/plan/#{plan.id}")
  end

  # After a duplicate the copy opens in the rename form with its name selected.
  defp open_rename_for_copy(%{assigns: %{open_rename: id}} = socket, %Plan{id: id} = plan),
    do: socket |> assign(open_rename: nil) |> open_name_form(:rename, plan.name)

  defp open_rename_for_copy(socket, _plan), do: assign(socket, open_rename: nil)

  defp limit_message(limit) do
    dngettext("errors", "plan.error.limit", "plan.error.limit.other", limit, limit: limit)
  end

  defp open_name_form(socket, mode, name) do
    assign(socket,
      name_mode: mode,
      name_form: build_name_form(name),
      name_error: nil,
      request_id: Ecto.UUID.generate()
    )
  end

  defp close_name_form(socket),
    do: assign(socket, name_mode: nil, name_form: nil, name_error: nil)

  defp build_name_form(name), do: to_form(%{"name" => name}, as: :plan)

  defp invalid_name(socket, name, errors) do
    key = Map.get(errors, :name)
    message = key && name_error(to_string(name))

    assign(socket,
      name_form: build_name_form(name),
      name_error: message || dgettext("errors", "plan.error.name_invalid")
    )
  end

  # The first validation message for `name`, translated, or `nil` when it is acceptable.
  defp name_error(name) do
    case Plan.name_changeset(%Plan{}, %{name: name}).errors do
      [{:name, error} | _] -> GuitarRitualWeb.CoreComponents.translate_error(error)
      [] -> nil
    end
  end

  # The selected plan's own state (active flag) after a management action.
  defp reload_selected(%{assigns: %{plan: nil}} = socket), do: socket

  defp reload_selected(socket) do
    assign(socket, plan: Plans.get_plan(socket.assigns.current_scope, socket.assigns.plan.id))
  end

  # Not-found flow: flash, refreshed list, default selection when the selected plan is gone.
  defp not_found(socket) do
    socket = put_flash(socket, :error, gettext("plan.not_found"))
    selected = socket.assigns.plan

    if selected && Plans.get_plan(socket.assigns.current_scope, selected.id) do
      load_plans(socket)
    else
      socket |> load_plans() |> push_patch(to: ~p"/plan", replace: true)
    end
  end

  defp load_plans(socket) do
    plans = Plans.list_plans(socket.assigns.current_scope)
    active = Enum.find(plans, & &1.active)

    socket
    |> assign(
      active_id: active && active.id,
      active_name: active && active.name,
      no_active?: plans != [] and is_nil(active)
    )
    |> stream(:plans, plans, reset: true)
  end

  defp plan_gone_reply,
    do: %{status: "plan_gone", message: gettext("plan.status.plan_deleted")}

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
        <div class="plan-screen">
          <.plan_list
            plans={@streams.plans}
            selected_id={@plan.id}
            active_id={@active_id}
            request_id={@request_id}
            no_active?={@no_active?}
            name_form={@name_form}
            name_mode={@name_mode}
            name_error={@name_error}
          />

          <div class="plan-content">
            <.plan_header
              plan={@plan}
              active_name={@active_name}
              request_id={@request_id}
              name_form={@name_form}
              name_mode={@name_mode}
              name_error={@name_error}
            />

            <p
              :if={@action_status}
              id="plan-action-status"
              role="status"
              class="plan-notice"
            >
              {@action_status}
            </p>

            <div class="plan-layout">
              <div id="plan-main" class="plan-main">
                <div
                  id={"plan-board-#{@plan.id}"}
                  class="plan-board"
                  data-plan-id={@plan.id}
                  phx-hook="PlanBoard"
                  phx-update="ignore"
                >
                </div>
              </div>

              <.library_panel
                streams={@streams}
                q={@q}
                category={@category}
                total_count={@total_count}
                own_count={@own_count}
                shown_count={@shown_count}
              />
            </div>

            <div id="plan-alert" role="alert" class="exercise-alert" phx-update="ignore"></div>

            <.confirm_dialog
              id="plan-delete-dialog"
              title={gettext("plan.delete.title")}
              body={gettext("plan.delete.body", name: @plan.name)}
            >
              <:extra :if={@plan.active}>
                <span id="plan-delete-active-note">{gettext("plan.delete.active_note")}</span>
              </:extra>
              <:actions>
                <button
                  type="button"
                  id="plan-delete-cancel"
                  class="primary-button"
                  autofocus
                  phx-click={
                    JS.push("cancel_delete")
                    |> JS.dispatch("gr:close-dialog", to: "#plan-delete-dialog")
                  }
                >
                  {gettext("plan.delete.cancel")}
                </button>
                <button
                  type="button"
                  id="plan-delete-confirm"
                  class="secondary-button"
                  phx-click={
                    JS.push("confirm_delete",
                      value: %{plan_id: @plan.id, request_id: @request_id}
                    )
                    |> JS.dispatch("gr:close-dialog", to: "#plan-delete-dialog")
                  }
                >
                  {gettext("plan.delete.confirm")}
                </button>
              </:actions>
            </.confirm_dialog>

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
          </div>
        </div>
      <% else %>
        <.page_header id="plan-header">
          <:title>
            <h1 id="plan-heading">{gettext("page_title.plan")}</h1>
          </:title>
        </.page_header>
        <.empty_state request_id={@request_id} />
      <% end %>
    </Layouts.frame>
    """
  end
end
