defmodule FretmonkWeb.PlanLive do
  @moduledoc """
  The weekly plan (contracts/ui-plan-screen.md, contracts/plan-sync-protocol.md).

  The server renders the empty state, the header and the exercise library; the week and the
  selected block are drawn by the `PlanBoard` hook, which asks for the stored plan with `load`
  and sends every edit as a `change`. Neither payload is ever logged (R-02, R-19).
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ExerciseComponents, only: [confirm_dialog: 1]
  import FretmonkWeb.PlanComponents

  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.{Category, FaultInjection}
  alias Fretmonk.{Entitlements, Plans, Publications}
  alias FretmonkWeb.LimitComponents

  @max_query_length 200

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(plan: nil, active_name: nil, active_count: 0, active_plans: [], publish: nil)
     |> assign(read_only?: false, plans_limit: nil)
     |> assign(locked_tools: LimitComponents.locked_tools_attr(socket.assigns.current_scope))
     |> assign(withdraw_confirm?: false, withdraw_request_id: nil)
     |> assign(make_public_confirm?: false, make_public_request_id: nil, public_notice?: false)
     |> assign(request_id: Ecto.UUID.generate(), action_status: nil, next_status: nil)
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
         |> assign(plan: plan, action_status: action_status(socket), next_status: nil)
         |> assign(withdraw_confirm?: false, make_public_confirm?: false)
         |> assign(
           public_notice?: Phoenix.Flash.get(socket.assigns.flash, :publish_public) != nil
         )
         |> consume_publish_status()
         |> load_read_only(plan)
         |> load_plans()
         |> load_publish_state()
         |> load_library()}

      :not_found ->
        {:noreply,
         socket
         |> put_flash(:error, gettext("plan.not_found"))
         |> push_patch(to: ~p"/plan", replace: true)}
    end
  end

  # A status carried by a patch, else the one the publish page left in the flash.
  defp action_status(socket),
    do: socket.assigns.next_status || Phoenix.Flash.get(socket.assigns.flash, :publish_status)

  # The static render keeps the flash for the connected mount, which is where it is consumed.
  defp consume_publish_status(socket),
    do:
      if(connected?(socket),
        do: socket |> clear_flash(:publish_status) |> clear_flash(:publish_public),
        else: socket
      )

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

      {:limit, %{limit: limit}} ->
        {:noreply, put_flash(socket, :error, limit_message(limit))}

      _refusal ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("activate_plan", params, socket),
    do: {:noreply, set_active(socket, params, :activate)}

  def handle_event("deactivate_plan", params, socket),
    do: {:noreply, set_active(socket, params, :deactivate)}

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

  def handle_event("withdraw", _params, %{assigns: %{publish: %{status: :published}}} = socket),
    do:
      {:noreply,
       assign(socket, withdraw_confirm?: true, withdraw_request_id: Ecto.UUID.generate())}

  def handle_event("withdraw_cancel", _params, socket) do
    {:noreply, assign(socket, withdraw_confirm?: false)}
  end

  def handle_event("withdraw_confirm", _params, %{assigns: %{withdraw_confirm?: true}} = socket) do
    scope = socket.assigns.current_scope

    result =
      guarded(fn ->
        Publications.withdraw(scope, socket.assigns.withdraw_request_id, socket.assigns.plan.id)
      end)

    socket = assign(socket, withdraw_confirm?: false)

    case result do
      {:ok, %{already_withdrawn?: true}} ->
        {:noreply, withdrawn(socket, gettext("plan.withdraw.already"))}

      {:ok, _withdrawn} ->
        {:noreply, withdrawn(socket, gettext("plan.withdraw.done"))}

      :not_found ->
        {:noreply, socket |> load_publish_state() |> assign(action_status: nil) |> not_found()}

      _gone_or_failed ->
        {:noreply,
         socket
         |> assign(withdraw_confirm?: true)
         |> put_flash(:error, gettext("plan.withdraw.failed"))}
    end
  end

  def handle_event("withdraw_confirm", _params, socket), do: {:noreply, socket}

  def handle_event(
        "make_public",
        _params,
        %{assigns: %{publish: %{status: :published, reach: :signed_in}}} = socket
      ),
      do:
        {:noreply,
         assign(socket, make_public_confirm?: true, make_public_request_id: Ecto.UUID.generate())}

  def handle_event("make_public", _params, socket), do: {:noreply, socket}

  def handle_event("make_public_cancel", _params, socket),
    do: {:noreply, assign(socket, make_public_confirm?: false)}

  def handle_event(
        "make_public_confirm",
        _params,
        %{assigns: %{make_public_confirm?: true}} = socket
      ) do
    scope = socket.assigns.current_scope

    result =
      guarded(fn ->
        Publications.make_public(
          scope,
          socket.assigns.make_public_request_id,
          socket.assigns.plan.id
        )
      end)

    socket = assign(socket, make_public_confirm?: false)

    case result do
      {:ok, %{already_public?: true}} ->
        {:noreply, made_public(socket, gettext("plan.make_public.already"))}

      {:ok, _public} ->
        {:noreply,
         socket |> made_public(gettext("plan.make_public.done")) |> assign(public_notice?: true)}

      :not_found ->
        {:noreply, socket |> load_publish_state() |> assign(action_status: nil) |> not_found()}

      _gone_or_failed ->
        {:noreply,
         socket
         |> assign(make_public_confirm?: true)
         |> put_flash(:error, gettext("plan.make_public.failed"))}
    end
  end

  def handle_event("make_public_confirm", _params, socket), do: {:noreply, socket}

  def handle_event("load", %{"plan_id" => plan_id}, socket),
    do: {:reply, load_reply(socket.assigns.current_scope, plan_id), socket}

  def handle_event("load", _params, socket), do: {:reply, plan_gone_reply(), socket}

  def handle_event("change", params, socket) do
    reply = change_reply(socket.assigns.current_scope, params)

    socket =
      if reply[:status] == "ok",
        do: socket |> load_publish_state() |> push_event("kept-week-stale", %{}),
        else: socket

    {:reply, reply, socket}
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

      # The plan went read-only after the screen opened (a delete elsewhere, a tier change):
      # the board reloads and the next render shows it read-only.
      {:read_only, :plan, _limit} ->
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
    |> push_patch(to: ~p"/plan/#{plan.id}")
  end

  # The header's activate/deactivate buttons: the same outcomes as on `/plans`.
  defp set_active(%{assigns: %{plan: nil}} = socket, _params, _action), do: socket

  defp set_active(socket, params, action) do
    scope = socket.assigns.current_scope
    plan = socket.assigns.plan
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    result =
      guarded(fn ->
        case action do
          :activate -> Plans.activate_plan(scope, request_id, plan.id)
          :deactivate -> Plans.deactivate_plan(scope, request_id, plan.id)
        end
      end)

    case result do
      {:ok, _} ->
        status =
          case action do
            :activate -> gettext("plan.status.activated")
            :deactivate -> gettext("plan.status.deactivated")
          end

        socket
        |> assign(plan: Plans.get_plan(scope, plan.id) || plan, action_status: status)
        |> assign(request_id: Ecto.UUID.generate())
        |> load_plans()
        |> push_event("kept-week-stale", %{})

      {:limit, :active_plans} ->
        put_flash(
          socket,
          :error,
          gettext("plans.error.active_limit",
            count: Plans.max_active_plans(socket.assigns.current_scope)
          )
        )

      :gone ->
        not_found(socket)

      _failure ->
        put_flash(socket, :error, gettext("plan.error.action_failed"))
    end
  end

  defp limit_message(limit) do
    dngettext("errors", "plan.error.limit", "plan.error.limit.other", limit, limit: limit)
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

  # Free keeps a bounded set of plans editable; the others open read-only (FR-009, FR-010).
  defp load_read_only(socket, nil), do: assign(socket, read_only?: false)

  defp load_read_only(socket, plan) do
    scope = socket.assigns.current_scope

    assign(socket,
      read_only?: Plans.read_only?(scope, plan),
      plans_limit: Entitlements.limit(scope, :plans)
    )
  end

  # "Practice today" is labelled by how many plans are active; with exactly one active plan
  # that is not the selected one, by its name.
  defp load_plans(socket) do
    active = Plans.list_active_plans(socket.assigns.current_scope)

    active_name =
      case active do
        [%{name: name}] -> name
        _ -> nil
      end

    assign(socket, active_name: active_name, active_count: length(active), active_plans: active)
  end

  # Whether the plan can be published (it has blocks) and whether it already is.
  defp load_publish_state(%{assigns: %{plan: nil}} = socket), do: socket

  defp load_publish_state(socket) do
    case Publications.publish_state(socket.assigns.current_scope, socket.assigns.plan.id) do
      {:ok, state} -> assign(socket, publish: state)
      :not_found -> assign(socket, publish: nil)
    end
  end

  defp made_public(socket, status) do
    socket |> load_publish_state() |> assign(action_status: status)
  end

  defp withdrawn(socket, status) do
    socket |> load_publish_state() |> assign(action_status: status)
  end

  defp plan_gone_reply,
    do: %{status: "plan_gone", message: gettext("plan.status.plan_deleted")}

  defp translate_errors(errors),
    do:
      Map.new(errors, fn {field, key} ->
        {field, Gettext.dgettext(FretmonkWeb.Gettext, error_domain(key), key)}
      end)

  # Pro refusals (feature 069) live in their own catalog; every other key is in `errors`.
  defp error_domain("pro." <> _), do: "pro"
  defp error_domain(_key), do: "errors"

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
          <div class="plan-content">
            <.plan_header
              plan={@plan}
              active_name={@active_name}
              active_count={@active_count}
              active_plans={@active_plans}
              request_id={@request_id}
              publish={@publish}
              read_only?={@read_only?}
            />

            <.limit_notice
              :if={@read_only?}
              id="plan-read-only-notice"
              kind={:read_only_plan}
              limit={@plans_limit}
            />

            <.withdraw_panel :if={@withdraw_confirm?} plan={@plan} />
            <.make_public_panel :if={@make_public_confirm?} plan={@plan} />

            <p
              :if={@action_status}
              id="plan-action-status"
              role="status"
              class="plan-notice"
            >
              {@action_status}
            </p>

            <p :if={@public_notice?} id="publish-success-public" role="status" class="plan-notice">
              {gettext("publish.success_public")}
            </p>

            <div class="plan-layout">
              <.library_panel
                :if={!@read_only?}
                streams={@streams}
                q={@q}
                category={@category}
                total_count={@total_count}
                own_count={@own_count}
                shown_count={@shown_count}
              />

              <div id="plan-main" class="plan-main">
                <div
                  id={"plan-board-#{@plan.id}"}
                  class="plan-board"
                  data-plan-id={@plan.id}
                  data-read-only={to_string(@read_only?)}
                  data-locked-tools={@locked_tools}
                  phx-hook="PlanBoard"
                  phx-update="ignore"
                >
                </div>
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
