defmodule FretmonkWeb.GalleryPlanLive do
  @moduledoc """
  One ready-made plan in full, and one of its exercises, read-only (contracts/ui-gallery.md
  § 3–5). The plan is addressed by its team key and the exercise by its template key; the list
  filters ride along in the address so the back links restore the list. There is nothing to
  edit here: the only events are the copy ones (`copy`, `copy_again`, `cancel_copy`, `activate_copy`, `not_now`), which act on the
  scope user's own account, and any other event a client invents is ignored (FR-011).
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.GalleryComponents

  alias Fretmonk.{Gallery, Plans, Reports}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.gallery_plan"))
     |> assign(
       filters: Gallery.parse_filters(%{}),
       plan: nil,
       exercise: nil,
       copy: nil,
       copy_error: nil,
       warn_again: false,
       report: :closed,
       report_form: nil,
       report_notice: nil,
       report_error: nil
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = Gallery.parse_filters(params)
    scope = socket.assigns.current_scope

    socket =
      assign(socket,
        filters: filters,
        plan: nil,
        exercise: nil,
        report: :closed,
        report_form: nil,
        report_notice: nil,
        report_error: nil
      )

    case socket.assigns.live_action do
      :show ->
        case Gallery.get_plan(scope, params["key"]) do
          {:ok, plan} -> {:noreply, assign(socket, plan: plan)}
          {:error, :not_found} -> {:noreply, socket}
        end

      :exercise ->
        case Gallery.get_plan_exercise(scope, params["key"], params["template_key"]) do
          {:ok, view} -> {:noreply, assign(socket, exercise: view)}
          {:error, :not_found} -> {:noreply, socket}
        end

      :publication ->
        case Gallery.get_publication(scope, params["id"]) do
          {:ok, plan} ->
            report = if Reports.reported?(scope, plan.id), do: :sent, else: :closed
            {:noreply, assign(socket, plan: plan, report: report)}

          {:error, :not_found} ->
            {:noreply, socket}
        end

      :publication_exercise ->
        case Gallery.get_publication_exercise(scope, params["id"], params["ref"]) do
          {:ok, view} -> {:noreply, assign(socket, exercise: view)}
          {:error, :not_found} -> {:noreply, socket}
        end
    end
  end

  @impl true
  def handle_event("copy", %{"request_id" => request_id}, socket),
    do: run_copy(socket, request_id, false)

  def handle_event("copy_again", %{"request_id" => request_id}, socket),
    do: run_copy(socket, request_id, true)

  def handle_event("cancel_copy", _params, %{assigns: %{plan: %{}}} = socket),
    do: {:reply, %{outcome: "cancelled"}, assign(socket, warn_again: false)}

  def handle_event("activate_copy", _params, %{assigns: %{copy: %{id: copy_id}}} = socket) do
    case Plans.activate_plan(socket.assigns.current_scope, Ecto.UUID.generate(), copy_id) do
      {:ok, _} ->
        {:noreply, redirect(socket, to: ~p"/practice")}

      # The copy stays saved, inactive: close the question and say why it was not activated.
      {:limit, :active_plans} ->
        message =
          gettext("plans.error.active_limit",
            count: Plans.max_active_plans(socket.assigns.current_scope)
          )

        {:noreply, assign(socket, copy: nil, copy_error: message)}

      _ ->
        {:noreply, redirect(socket, to: ~p"/plan/#{copy_id}")}
    end
  end

  def handle_event("not_now", _params, %{assigns: %{copy: %{id: copy_id}}} = socket),
    do: {:noreply, redirect(socket, to: ~p"/plan/#{copy_id}")}

  def handle_event("open_report", _params, socket) do
    with_reportable(socket, fn socket ->
      assign(socket,
        report: :open,
        report_form: to_form(Reports.change_form(%{})),
        report_error: nil
      )
    end)
  end

  def handle_event("cancel_report", _params, socket) do
    with_reportable(socket, &assign(&1, report: :closed, report_form: nil, report_error: nil))
  end

  def handle_event("validate_report", %{"report_form" => params}, socket) do
    with_reportable(socket, fn socket ->
      # Errors show only after a send attempt: keep the action the form already has.
      assign(socket, report_form: to_form(Reports.change_form(params)))
    end)
  end

  def handle_event("send_report", %{"report_form" => params}, socket) do
    with_reportable(socket, &send_report(&1, params))
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # Report events act only on a community plan of another author that is not yet reported.
  defp with_reportable(
         %{assigns: %{plan: %{kind: :community, own?: false}, report: state}} = socket,
         fun
       )
       when state in [:closed, :open],
       do: {:noreply, fun.(socket)}

  defp with_reportable(socket, _fun), do: {:noreply, socket}

  defp send_report(%{assigns: %{plan: plan, current_scope: scope}} = socket, params) do
    case Reports.submit(scope, plan.id, params, url: url(~p"/gallery/publications/#{plan.id}")) do
      {:ok, _report_or_already_reported} ->
        assign(socket,
          report: :sent,
          report_form: nil,
          report_error: nil,
          report_notice: :received
        )

      {:error, %Ecto.Changeset{} = changeset} ->
        assign(socket,
          report_form: to_form(changeset, action: :validate),
          report_error: nil
        )

      {:rate_limited, wait} ->
        assign(socket,
          report_form: to_form(Reports.change_form(params)),
          report_error: rate_limited_message(wait)
        )

      {:error, :not_found} ->
        assign(socket, report: :closed, report_form: nil, report_error: nil)

      {:error, :unavailable} ->
        assign(socket, plan: nil, report: :closed, report_form: nil, report_error: nil)

      _failed ->
        assign(socket, report_error: gettext("report.error.failed"))
    end
  end

  defp rate_limited_message({:minutes, n}) do
    ngettext("report.error.rate_limited_minutes", "report.error.rate_limited_minutes.other", n,
      count: n,
      limit: 10
    )
  end

  defp rate_limited_message({:hours, n}) do
    ngettext("report.error.rate_limited_hours", "report.error.rate_limited_hours.other", n,
      count: n,
      limit: 10
    )
  end

  defp run_copy(%{assigns: %{plan: %{key: key} = plan}} = socket, request_id, again?) do
    scope = socket.assigns.current_scope
    socket = assign(socket, copy_error: nil)

    result =
      if Map.get(plan, :kind) == :community,
        do: Plans.copy_publication(scope, request_id, key, again: again?),
        else: Plans.copy_ready_plan(scope, request_id, key, again: again?)

    case result do
      {:ok, %{plan: copy}} ->
        {:reply, %{outcome: "copied"},
         assign(socket, copy: %{id: copy.id, name: copy.name}, warn_again: false)}

      {:already_copied, _} ->
        {:reply, %{outcome: "warning"}, assign(socket, warn_again: true)}

      {:error, :not_found} ->
        {:reply, %{outcome: "refused"}, assign(socket, plan: nil, copy: nil, warn_again: false)}

      :gone ->
        {:reply, %{outcome: "refused"}, assign(socket, plan: nil, copy: nil, warn_again: false)}

      {:rate_limited, minutes} ->
        message =
          ngettext("plan.copy.rate_limited", "plan.copy.rate_limited.other", minutes,
            count: minutes
          )

        {:reply, %{outcome: "refused"}, assign(socket, copy_error: message)}

      {:limit, limit} ->
        {:reply, %{outcome: "refused"}, assign(socket, copy_error: limit_message(limit))}

      _failed_or_invalid ->
        {:reply, %{outcome: "refused"}, assign(socket, copy_error: gettext("plan.copy.failed"))}
    end
  end

  defp run_copy(socket, _request_id, _again?), do: {:noreply, socket}

  defp limit_message(limit),
    do: dngettext("errors", "plan.error.limit", "plan.error.limit.other", limit, limit: limit)

  defp open_href(%{kind: :community, id: id}, filters),
    do: &~p"/gallery/publications/#{id}/exercises/#{&1}?#{query(filters)}"

  defp open_href(%{key: key}, filters),
    do: &~p"/gallery/plans/#{key}/exercises/#{&1}?#{query(filters)}"

  defp exercise_back(%{key: key}, filters), do: ~p"/gallery/plans/#{key}?#{query(filters)}"

  defp exercise_back(%{id: id}, filters), do: ~p"/gallery/publications/#{id}?#{query(filters)}"

  defp query(filters), do: Gallery.filters_to_params(filters)

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :list_path, ~p"/gallery?#{query(assigns.filters)}")

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <%= cond do %>
        <% @plan -> %>
          <.week
            plan={@plan}
            copy={@copy}
            warn_again={@warn_again}
            copy_error={@copy_error}
            report={@report}
            report_form={@report_form}
            report_notice={@report_notice}
            report_error={@report_error}
            back_href={@list_path}
            open_href={open_href(@plan, @filters)}
          />
        <% @exercise -> %>
          <.exercise_view
            view={@exercise}
            back_href={exercise_back(@exercise.plan, @filters)}
          />
        <% true -> %>
          <.unavailable back_href={@list_path} />
      <% end %>
    </Layouts.frame>
    """
  end
end
