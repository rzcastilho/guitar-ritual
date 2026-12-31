defmodule FretmonkWeb.ExercisesLive do
  @moduledoc """
  The user's exercise library: ordered, searchable and filterable (contracts/ui-screens.md § 1),
  in two groups, "My exercises" and "Team templates" (03-domain-components.md § 16, #64).

  The search, the category and the origin live in the address (`q`, `category`, `origin`), so a
  reload, a link or the browser's back button restores the same view. Links to the editor are
  plain `href`s and carry the same query, so "Back to list" returns to it.
  """
  use FretmonkWeb, :live_view

  require Logger

  import FretmonkWeb.ExerciseComponents
  import FretmonkWeb.StateComponents, only: [load_failed: 1]

  alias Fretmonk.{Exercises, Plans}
  alias Fretmonk.Exercises.{Category, FaultInjection}

  @max_query_length 200
  @origins [:all, :mine, :templates]
  @empty_counts %{own: 0, templates: 0}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.exercises"))
     |> assign(q: "", category: nil, origin: :all)
     |> assign(counts: @empty_counts, totals: @empty_counts)
     |> assign(load_failed?: false)
     |> stream_configure(:mine, dom_id: &"exercises-#{&1.id}")
     |> stream_configure(:templates, dom_id: &"exercises-#{&1.id}")
     |> stream(:mine, [])
     |> stream(:templates, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.slice(0, @max_query_length)
    category = params |> Map.get("category") |> Category.parse()
    origin = params |> Map.get("origin") |> parse_origin()

    {:noreply,
     socket
     |> assign(q: q, category: category, origin: origin)
     |> load_exercises()
     |> push_loaded()}
  end

  # Reruns the query for the current filters; the client's "Try again" lands here.
  @impl true
  def handle_event("retry_load", _params, socket),
    do: {:noreply, socket |> load_exercises() |> push_loaded()}

  # The search field keeps the chosen category and origin: only `q` comes from the form.
  def handle_event("filter", params, socket) do
    patch_list(socket, Map.get(params, "q", ""), socket.assigns.category, socket.assigns.origin)
  end

  # Pressing the selected chip, or "All" (an empty category), leaves no category.
  def handle_event("filter_category", %{"category" => value}, socket) do
    category = Category.parse(value)
    category = if category == socket.assigns.category, do: nil, else: category
    patch_list(socket, socket.assigns.q, category, socket.assigns.origin)
  end

  def handle_event("filter_origin", %{"origin" => value}, socket) do
    patch_list(socket, socket.assigns.q, socket.assigns.category, parse_origin(value))
  end

  def handle_event("clear_filters", _params, socket), do: patch_list(socket, "", nil, :all)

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
  # Deleting reloads the list: a template row's "own version" note may go, and the read-only set moves.
  def handle_event("delete_exercise", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope
    FaultInjection.maybe_fail!(:exercise_delete, scope.user.id)

    case Exercises.delete_exercise(scope, id) do
      result when result in [:ok, {:error, :not_found}] ->
        socket =
          socket
          |> stream_delete_by_dom_id(:mine, "exercises-#{id}")
          |> reload_read_only()

        {:reply, %{status: "deleted", message: gettext("exercise.deleted")}, socket}

      {:error, :template} ->
        {:reply, %{status: "refused"}, socket}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("exercise.delete_failed #{inspect(error.__struct__)}")
      {:reply, %{status: "failed", message: gettext("exercises.delete_failed")}, socket}
  end

  # Deleting an editable exercise promotes the next read-only one (FR-012): the rows are loaded
  # and marked again.
  defp reload_read_only(socket), do: load_exercises(socket)

  defp recount(socket) do
    scope = socket.assigns.current_scope

    assign(socket,
      counts:
        Exercises.library_counts(scope, q: socket.assigns.q, category: socket.assigns.category),
      totals: Exercises.library_counts(scope)
    )
  end

  defp patch_list(socket, q, category, origin),
    do:
      {:noreply,
       push_patch(socket, to: ~p"/exercises?#{list_query(q, category, origin)}", replace: true)}

  # A database failure keeps the last counts and rows and shows the failure block instead (R-04).
  # The load seams apply only to the connected load, so the first paint never consumes them.
  defp load_exercises(socket) do
    scope = socket.assigns.current_scope

    if connected?(socket) do
      FaultInjection.maybe_delay!({:load, "exercises"}, scope.user.id)
      FaultInjection.maybe_fail!({:load, "exercises"}, scope.user.id)
    end

    %{q: q, category: category, origin: origin} = socket.assigns

    editable = Exercises.editable_exercise_ids(scope)

    {mine, templates} =
      scope
      |> Exercises.list_library(q: q, category: category, origin: origin)
      |> Enum.split_with(&(not is_nil(&1.user_id)))

    mine = Enum.map(mine, &mark_read_only(&1, editable))

    socket
    |> assign(load_failed?: false)
    |> stream(:mine, mine, reset: true)
    |> stream(:templates, templates, reset: true)
    |> recount()
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      assign(socket, load_failed?: true)
  end

  # Own exercises outside the editable set carry the read-only Tag; copied ones never do.
  defp mark_read_only(%{source_key: nil} = exercise, editable),
    do: %{exercise | read_only?: Exercises.read_only_id?(editable, exercise.id)}

  defp mark_read_only(exercise, _editable), do: exercise

  defp push_loaded(socket) do
    if connected?(socket) do
      status = if socket.assigns.load_failed?, do: "failed", else: "ok"
      push_event(socket, "exercises:loaded", %{status: status})
    else
      socket
    end
  end

  defp parse_origin("mine"), do: :mine
  defp parse_origin("templates"), do: :templates
  defp parse_origin(origin) when origin in @origins, do: origin
  defp parse_origin(_), do: :all

  defp show_mine?(origin), do: origin in [:all, :mine]
  defp show_templates?(origin), do: origin in [:all, :templates]

  # Only the non-default parts go into the address.
  defp list_query(q, category, origin) do
    q = q |> to_string() |> String.slice(0, @max_query_length)
    category = Category.parse(category)

    %{}
    |> then(&if(String.trim(q) == "", do: &1, else: Map.put(&1, "q", q)))
    |> then(&if(category, do: Map.put(&1, "category", Atom.to_string(category)), else: &1))
    |> then(&if(origin == :all, do: &1, else: Map.put(&1, "origin", Atom.to_string(origin))))
  end

  defp filtered?(assigns),
    do: String.trim(assigns.q) != "" or not is_nil(assigns.category) or assigns.origin != :all

  # "13 exercises: 2 yours, 11 templates"; with one origin chosen, only that one.
  defp count_text(%{own: own, templates: templates}, origin) do
    mine_part = ngettext("exercises.count_mine.one", "exercises.count_mine.other", own)

    templates_part =
      ngettext("exercises.count_templates.one", "exercises.count_templates.other", templates)

    case origin do
      :all ->
        gettext("exercises.count_split",
          total: total_text(own + templates),
          mine: mine_part,
          templates: templates_part
        )

      :mine ->
        gettext("exercises.count_single", total: total_text(own), part: mine_part)

      :templates ->
        gettext("exercises.count_single", total: total_text(templates), part: templates_part)
    end
  end

  defp total_text(count),
    do: ngettext("exercises.count_total.one", "exercises.count_total.other", count)

  defp origin_label(:all), do: gettext("exercises.filter.origin.all")
  defp origin_label(:mine), do: gettext("exercises.filter.origin.mine")
  defp origin_label(:templates), do: gettext("exercises.filter.origin.templates")

  defp origin_count(%{own: own, templates: templates}, :all), do: own + templates
  defp origin_count(%{own: own}, :mine), do: own
  defp origin_count(%{templates: templates}, :templates), do: templates

  @impl true
  def render(assigns) do
    list_query = list_query(assigns.q, assigns.category, assigns.origin)

    assigns =
      assign(assigns,
        new_path: ~p"/exercises/new?#{list_query}",
        list_query: list_query,
        library_empty?: assigns.totals.own + assigns.totals.templates == 0,
        filtered?: filtered?(assigns),
        origins: @origins
      )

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

      <%= if not @library_empty? do %>
        <div id="exercise-toolbar" class="exercise-toolbar">
          <div class="exercise-origin">
            <p id="exercise-origin-label" class="field-label">
              {gettext("exercises.filter.origin.label")}
            </p>
            <div
              id="exercise-origin-filter"
              class="segmented segmented-rect"
              role="group"
              aria-labelledby="exercise-origin-label"
            >
              <button
                :for={origin <- @origins}
                type="button"
                id={"origin-option-#{origin}"}
                class="segmented-option"
                aria-pressed={to_string(@origin == origin)}
                phx-click="filter_origin"
                phx-value-origin={origin}
              >
                {origin_label(origin)}
                <span class="segmented-count fm-numeral">{origin_count(@counts, origin)}</span>
              </button>
            </div>
          </div>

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
              <label for="exercise-search" class="field-label">
                {gettext("exercises.search.label")}
              </label>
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

          <div class="exercise-status">
            <p id="exercises-count" role="status" aria-live="polite" class="exercise-count">
              {count_text(@counts, @origin)}
            </p>
            <button
              :if={@filtered?}
              type="button"
              id="clear-filters"
              class="outline-button button-compact"
              phx-click="clear_filters"
            >
              {gettext("exercises.clear_filters")}
            </button>
          </div>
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
        <div
          :if={!@load_failed?}
          id="exercises"
          class={["exercise-groups", @library_empty? && "hidden"]}
        >
          <.exercise_group
            :if={show_mine?(@origin)}
            id="exercises-mine"
            title={gettext("exercises.group.mine.title")}
            text={gettext("exercises.group.mine.text")}
            empty={
              if(@totals.own == 0,
                do: gettext("exercises.group.mine.empty"),
                else: gettext("exercises.group.mine.empty_filtered")
              )
            }
            empty?={@counts.own == 0}
          >
            <ul id="exercises-mine-list" phx-update="stream" class="exercise-list">
              <.exercise_row
                :for={{id, exercise} <- @streams.mine}
                id={id}
                exercise={exercise}
                list_query={@list_query}
              />
            </ul>
          </.exercise_group>

          <.exercise_group
            :if={show_templates?(@origin)}
            id="exercises-templates"
            title={gettext("exercises.group.templates.title")}
            text={gettext("exercises.group.templates.text")}
            empty={gettext("exercises.group.templates.empty_filtered")}
            empty?={@counts.templates == 0}
          >
            <ul id="exercises-templates-list" phx-update="stream" class="exercise-list">
              <.exercise_row
                :for={{id, exercise} <- @streams.templates}
                id={id}
                exercise={exercise}
                list_query={@list_query}
              />
            </ul>
          </.exercise_group>
        </div>
      </div>

      <section
        :if={@library_empty? and not @load_failed?}
        id="exercises-empty"
        class="exercise-panel"
      >
        <h2>{gettext("exercises.empty.title")}</h2>
        <p>{gettext("exercises.empty.body")}</p>
        <a id="empty-new-exercise" href={@new_path} class="outline-button">
          {gettext("exercises.new")}
        </a>
      </section>
    </Layouts.frame>
    """
  end
end
