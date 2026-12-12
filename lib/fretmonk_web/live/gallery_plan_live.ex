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

  alias Fretmonk.{Gallery, Plans}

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
       warn_again: false
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = Gallery.parse_filters(params)
    scope = socket.assigns.current_scope
    socket = assign(socket, filters: filters, plan: nil, exercise: nil)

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
          {:ok, plan} -> {:noreply, assign(socket, plan: plan)}
          {:error, :not_found} -> {:noreply, socket}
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
      {:ok, _} -> {:noreply, redirect(socket, to: ~p"/practice")}
      _ -> {:noreply, redirect(socket, to: ~p"/plan/#{copy_id}")}
    end
  end

  def handle_event("not_now", _params, %{assigns: %{copy: %{id: copy_id}}} = socket),
    do: {:noreply, redirect(socket, to: ~p"/plan/#{copy_id}")}

  def handle_event(_event, _params, socket), do: {:noreply, socket}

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
