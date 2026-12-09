defmodule GuitarRitualWeb.GalleryPlanLive do
  @moduledoc """
  One ready-made plan in full, and one of its exercises, read-only (contracts/ui-gallery.md
  § 3–5). The plan is addressed by its team key and the exercise by its template key; the list
  filters ride along in the address so the back links restore the list. There is nothing to
  edit here: no event is handled, and any event a client invents is ignored (FR-011).
  """
  use GuitarRitualWeb, :live_view

  import GuitarRitualWeb.GalleryComponents

  alias GuitarRitual.Gallery

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.gallery_plan"))
     |> assign(filters: Gallery.parse_filters(%{}), plan: nil, exercise: nil)}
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
    end
  end

  @impl true
  def handle_event(_event, _params, socket), do: {:noreply, socket}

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
            back_href={@list_path}
            open_href={&~p"/gallery/plans/#{@plan.key}/exercises/#{&1}?#{query(@filters)}"}
          />
        <% @exercise -> %>
          <.exercise_view
            view={@exercise}
            back_href={~p"/gallery/plans/#{@exercise.plan.key}?#{query(@filters)}"}
          />
        <% true -> %>
          <.unavailable back_href={@list_path} />
      <% end %>
    </Layouts.frame>
    """
  end
end
