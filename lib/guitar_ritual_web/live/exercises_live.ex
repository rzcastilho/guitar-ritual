defmodule GuitarRitualWeb.ExercisesLive do
  @moduledoc """
  The user's exercise library: ordered, searchable and filterable (contracts/ui-screens.md § 1).

  The search and the category live in the address (`q`, `category`), so a reload, a link or the
  browser's back button restores the same view. Links to the editor are plain `href`s and carry
  the same query, so "Back to list" returns to it.
  """
  use GuitarRitualWeb, :live_view

  import GuitarRitualWeb.ExerciseComponents
  import GuitarRitualWeb.StateComponents, only: [load_failed: 1]

  alias GuitarRitual.Exercises
  alias GuitarRitual.Exercises.{Category, Exercise, FaultInjection}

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

  def handle_event("filter", params, socket) do
    query = list_query(Map.get(params, "q", ""), Map.get(params, "category"))
    {:noreply, push_patch(socket, to: ~p"/exercises?#{query}", replace: true)}
  end

  # A database failure keeps the last counts and rows and shows the failure block instead (R-04).
  # The load seams apply only to the connected load, so the first paint never consumes them.
  defp load_exercises(socket) do
    scope = socket.assigns.current_scope

    if connected?(socket) do
      FaultInjection.maybe_delay!({:load, "exercises"})
      FaultInjection.maybe_fail!({:load, "exercises"})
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

  defp exercise_path(exercise, q, category),
    do: ~p"/exercises/#{exercise.id}?#{list_query(q, category)}"

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns, :new_path, ~p"/exercises/new?#{list_query(assigns.q, assigns.category)}")

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.page_header id="exercises-header">
        <:title>
          <h1 id="exercises-heading">{gettext("exercises.heading")}</h1>
        </:title>
        <:aside>
          <a id="new-exercise" href={@new_path} class="primary-button action-link">
            {gettext("exercises.new")}
          </a>
        </:aside>
      </.page_header>

      <%= if @total_count > 0 do %>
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
            <label for="exercise-search">{gettext("exercises.search.label")}</label>
            <input
              type="search"
              id="exercise-search"
              name="q"
              value={@q}
              autocomplete="off"
              phx-debounce="200"
            />
          </div>
          <div class="field">
            <label for="exercise-category-filter">{gettext("exercises.category.label")}</label>
            <select id="exercise-category-filter" name="category">
              <option value="" selected={is_nil(@category)}>
                {gettext("exercises.filter.all")}
              </option>
              <option
                :for={category <- Category.all()}
                value={category}
                selected={@category == category}
              >
                {Category.label(category)}
              </option>
            </select>
          </div>
        </.form>

        <p id="exercises-count" role="status" aria-live="polite" class="exercise-count">
          {ngettext("exercises.count.one", "exercises.count.other", @total_count, shown: @shown_count)}
        </p>
      <% end %>

      <div id="exercises-region" phx-hook="ExerciseList">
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
          <li :for={{id, exercise} <- @streams.exercises} id={id} class="exercise-item">
            <a href={exercise_path(exercise, @q, @category)} class="exercise-link">
              <span class="exercise-name">{exercise.name}</span>
              <.origin_badge origin={Exercise.origin(exercise)} />
              <.category_badge category={exercise.category} />
              <span class="exercise-duration">
                {gettext("exercise.duration_minutes", count: exercise.default_duration_minutes)}
              </span>
              <span class="exercise-tempo">
                {gettext("exercise.tempo_range",
                  start: exercise.default_start_bpm,
                  target: exercise.default_target_bpm
                )}
              </span>
              <span class="exercise-material">
                {material_text(exercise.clip_count)}
              </span>
            </a>
          </li>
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
        <a id="empty-new-exercise" href={@new_path} class="primary-button action-link">
          {gettext("exercises.new")}
        </a>
      </section>

      <section
        :if={@total_count > 0 and @shown_count == 0 and not @load_failed?}
        id="exercises-no-results"
        class="exercise-panel"
      >
        <p>{gettext("exercises.no_results")}</p>
        <div class="form-actions">
          <.link patch={~p"/exercises"} id="clear-filters" class="secondary-link">
            {gettext("exercises.clear_filters")}
          </.link>
          <a id="no-results-new-exercise" href={@new_path} class="primary-button action-link">
            {gettext("exercises.new")}
          </a>
        </div>
      </section>
    </Layouts.frame>
    """
  end
end
