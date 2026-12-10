defmodule GuitarRitualWeb.ExercisesLive do
  @moduledoc """
  The user's exercise library: ordered, searchable and filterable (contracts/ui-screens.md § 1).

  The search and the category live in the address (`q`, `category`), so a reload, a link or the
  browser's back button restores the same view. Links to the editor are plain `href`s and carry
  the same query, so "Back to list" returns to it.
  """
  use GuitarRitualWeb, :live_view

  require Logger

  import GuitarRitualWeb.ExerciseComponents
  import GuitarRitualWeb.StateComponents, only: [load_failed: 1]

  alias GuitarRitual.{Exercises, Plans}
  alias GuitarRitual.Exercises.{Category, FaultInjection}

  @max_query_length 200

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.exercises"))
     |> assign(q: "", category: nil, shown_count: 0, total_count: 0, own_count: 0)
     |> assign(load_failed?: false)
     |> stream(:exercises, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.slice(0, @max_query_length)
    category = params |> Map.get("category") |> Category.parse()

    {:noreply, socket |> assign(q: q, category: category) |> load_exercises() |> push_loaded()}
  end

  # Reruns the query for the current `q` and `category`; the client's "Try again" lands here.
  @impl true
  def handle_event("retry_load", _params, socket),
    do: {:noreply, socket |> load_exercises() |> push_loaded()}

  # The search field keeps the chosen category: only `q` comes from the form.
  def handle_event("filter", params, socket) do
    patch_list(socket, Map.get(params, "q", ""), socket.assigns.category)
  end

  # Pressing the selected chip, or "All" (an empty category), leaves no category.
  def handle_event("filter_category", %{"category" => value}, socket) do
    category = Category.parse(value)
    category = if category == socket.assigns.category, do: nil, else: category
    patch_list(socket, socket.assigns.q, category)
  end

  def handle_event("clear_filters", _params, socket), do: patch_list(socket, "", nil)

  # The block count is read when the button is armed, so it reflects the plan as it is now. An
  # exercise the user does not own (or that no block uses) has no impact to show.
  def handle_event("delete_impact", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope

    count =
      if Exercises.get_exercise(scope, id),
        do: Plans.count_blocks_using_exercise(scope, id),
        else: 0

    impact =
      if count > 0,
        do: ngettext("plan.used_in_blocks.one", "plan.used_in_blocks.other", count),
        else: nil

    {:reply, %{impact: impact}, socket}
  end

  # An exercise that is already gone counts as deleted: the row must leave the list either way.
  def handle_event("delete_exercise", %{"id" => id}, socket) do
    FaultInjection.maybe_fail!(:exercise_delete, socket.assigns.current_scope.user.id)

    case Exercises.delete_exercise(socket.assigns.current_scope, id) do
      result when result in [:ok, {:error, :not_found}] ->
        socket =
          socket
          |> stream_delete_by_dom_id(:exercises, "exercises-#{id}")
          |> recount()

        {:reply, %{status: "deleted", message: gettext("exercise.deleted")}, socket}

      {:error, :template} ->
        {:reply, %{status: "refused"}, socket}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("exercise.delete_failed #{inspect(error.__struct__)}")
      {:reply, %{status: "failed", message: gettext("exercises.delete_failed")}, socket}
  end

  defp recount(socket) do
    %{own: own, templates: templates} = Exercises.library_counts(socket.assigns.current_scope)

    assign(socket,
      own_count: own,
      total_count: own + templates,
      shown_count: max(socket.assigns.shown_count - 1, 0)
    )
  end

  defp patch_list(socket, q, category),
    do:
      {:noreply, push_patch(socket, to: ~p"/exercises?#{list_query(q, category)}", replace: true)}

  # A database failure keeps the last counts and rows and shows the failure block instead (R-04).
  # The load seams apply only to the connected load, so the first paint never consumes them.
  defp load_exercises(socket) do
    scope = socket.assigns.current_scope

    if connected?(socket) do
      FaultInjection.maybe_delay!({:load, "exercises"}, scope.user.id)
      FaultInjection.maybe_fail!({:load, "exercises"}, scope.user.id)
    end

    exercises =
      Exercises.list_library(scope, q: socket.assigns.q, category: socket.assigns.category)

    %{own: own, templates: templates} = Exercises.library_counts(scope)

    socket
    |> assign(load_failed?: false)
    |> assign(shown_count: length(exercises), total_count: own + templates, own_count: own)
    |> stream(:exercises, exercises, reset: true)
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      assign(socket, load_failed?: true)
  end

  defp push_loaded(socket) do
    if connected?(socket) do
      status = if socket.assigns.load_failed?, do: "failed", else: "ok"
      push_event(socket, "exercises:loaded", %{status: status})
    else
      socket
    end
  end

  # Only the non-default parts go into the address.
  defp list_query(q, category) do
    q = q |> to_string() |> String.slice(0, @max_query_length)
    category = Category.parse(category)

    %{}
    |> then(&if(String.trim(q) == "", do: &1, else: Map.put(&1, "q", q)))
    |> then(&if(category, do: Map.put(&1, "category", Atom.to_string(category)), else: &1))
  end

  @impl true
  def render(assigns) do
    list_query = list_query(assigns.q, assigns.category)

    assigns =
      assign(assigns, new_path: ~p"/exercises/new?#{list_query}", list_query: list_query)

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.page_header id="exercises-header">
        <:title>
          <h1 id="exercises-heading" tabindex="-1">{gettext("exercises.heading")}</h1>
        </:title>
        <:subtitle>
          <p id="exercises-intro">{gettext("exercises.intro")}</p>
        </:subtitle>
        <:aside>
          <a id="new-exercise" href={@new_path} class="primary-button action-link">
            <.icon name="hero-plus" />
            {gettext("exercises.new")}
          </a>
        </:aside>
      </.page_header>

      <%= if @total_count > 0 do %>
        <div id="exercise-toolbar" class="exercise-toolbar">
          <.form
            for={%{}}
            as={:filter}
            id="exercise-filter-form"
            role="search"
            class="exercise-filter"
            phx-change="filter"
            phx-submit="filter"
          >
            <div class="field">
              <label for="exercise-search" class="sr-only">{gettext("exercises.search.label")}</label>
              <div class="search-field">
                <.icon name="hero-magnifying-glass" class="search-field-icon" />
                <input
                  type="search"
                  id="exercise-search"
                  name="q"
                  value={@q}
                  placeholder={gettext("exercises.search.placeholder")}
                  autocomplete="off"
                  phx-debounce="200"
                />
              </div>
            </div>
            <div class="field">
              <div
                id="exercise-category-chips"
                role="group"
                aria-label={gettext("exercises.category.label")}
              >
                <.category_chip
                  id="category-chip-all"
                  marker={false}
                  pressed={is_nil(@category)}
                  phx-click="filter_category"
                  phx-value-category=""
                />
                <.category_chip
                  :for={category <- Category.all()}
                  id={"category-chip-#{category}"}
                  marker={false}
                  category={category}
                  pressed={@category == category}
                  phx-click="filter_category"
                  phx-value-category={category}
                />
              </div>
            </div>
          </.form>

          <p id="exercises-count" role="status" aria-live="polite" class="exercise-count">
            {ngettext("exercises.count.one", "exercises.count.other", @total_count,
              shown: @shown_count
            )}
          </p>
        </div>
      <% end %>

      <p id="exercises-announcer" class="sr-only" role="status" aria-live="polite"></p>

      <div
        id="exercises-region"
        phx-hook="ExerciseList"
        data-failed-message={gettext("exercises.delete_failed")}
      >
        <.load_failed
          :if={@load_failed?}
          screen="exercises"
          title={gettext("state.load_failed.exercises.title")}
          retry="retry_load"
        />
        <ul
          id="exercises"
          phx-update="stream"
          class={["exercise-list", @load_failed? && "hidden"]}
        >
          <.exercise_row
            :for={{id, exercise} <- @streams.exercises}
            id={id}
            exercise={exercise}
            list_query={@list_query}
          />
        </ul>
      </div>

      <.invitation
        :if={@own_count == 0 and @total_count > 0 and not @load_failed?}
        new_path={@new_path}
      />

      <section
        :if={@total_count == 0 and not @load_failed?}
        id="exercises-empty"
        class="exercise-panel"
      >
        <h2>{gettext("exercises.empty.title")}</h2>
        <p>{gettext("exercises.empty.body")}</p>
        <a id="empty-new-exercise" href={@new_path} class="outline-button">
          {gettext("exercises.new")}
        </a>
      </section>

      <section
        :if={@total_count > 0 and @shown_count == 0 and not @load_failed?}
        id="exercises-no-results"
        class="exercise-panel"
      >
        <p>{gettext("exercises.empty")}</p>
        <button
          type="button"
          id="clear-filters"
          class="outline-button"
          phx-click="clear_filters"
        >
          {gettext("common.clear")}
        </button>
      </section>
    </Layouts.frame>
    """
  end
end
