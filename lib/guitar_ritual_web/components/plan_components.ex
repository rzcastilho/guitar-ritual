defmodule GuitarRitualWeb.PlanComponents do
  @moduledoc """
  Server-rendered parts of the Plan screen: the empty state and the exercise library
  (contracts/ui-plan-screen.md §§ 1, 5). The week itself is drawn by the `PlanBoard` hook.
  """
  use Phoenix.Component
  use Gettext, backend: GuitarRitualWeb.Gettext

  import GuitarRitualWeb.ExerciseComponents,
    only: [category_badge: 1, invitation: 1, origin_badge: 1]

  alias GuitarRitual.Exercises.{Category, Exercise}

  @doc "Shown while the user has no plan; creating one is idempotent."
  def empty_state(assigns) do
    ~H"""
    <section id="plan-empty" class="exercise-panel" aria-labelledby="plan-empty-heading">
      <h2 id="plan-empty-heading">{gettext("plan.empty.heading")}</h2>
      <p>{gettext("plan.empty.body")}</p>
      <button
        type="button"
        id="create-plan"
        class="primary-button"
        phx-click="create_plan"
        phx-disable-with={gettext("plan.creating")}
      >
        {gettext("plan.create")}
      </button>
    </section>
    """
  end

  @doc """
  The user's exercises, filtered like the Exercises screen. Each item is a button whose
  `data-*` attributes carry what the board needs to create the block at once; the
  `PlanLibrary` hook labels them with the selected day and relays clicks to the board.
  """
  attr :streams, :any, required: true
  attr :q, :string, required: true
  attr :category, :atom, default: nil
  attr :total_count, :integer, required: true
  attr :own_count, :integer, default: 0
  attr :shown_count, :integer, required: true

  def library_panel(assigns) do
    ~H"""
    <section id="plan-library" class="plan-library" aria-labelledby="plan-library-heading">
      <h2 id="plan-library-heading">{gettext("plan.library.title")}</h2>

      <.form
        :if={@total_count > 0}
        for={%{}}
        as={:filter}
        id="library-filter"
        role="search"
        class="exercise-filter"
        phx-change="library_filter"
        phx-submit="library_filter"
      >
        <div class="field">
          <label for="library-q">{gettext("plan.library.search_label")}</label>
          <input
            type="search"
            id="library-q"
            name="q"
            value={@q}
            autocomplete="off"
            phx-debounce="200"
          />
        </div>
        <div class="field">
          <label for="library-category">{gettext("exercises.category.label")}</label>
          <select id="library-category" name="category">
            <option value="" selected={is_nil(@category)}>
              {gettext("plan.library.category_all")}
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

      <ul id="library-items" class="library-items" phx-update="stream" phx-hook="PlanLibrary">
        <li :for={{id, exercise} <- @streams.library} id={id} class="library-item">
          <button
            type="button"
            id={"library-exercise-#{exercise.id}"}
            class="library-add"
            data-exercise-id={exercise.id}
            data-name={exercise.name}
            data-category={exercise.category}
            data-origin={Exercise.origin(exercise)}
            data-duration={exercise.default_duration_minutes}
            data-start-bpm={exercise.default_start_bpm}
            data-target-bpm={exercise.default_target_bpm}
          >
            <span class="exercise-name" data-user-data>{exercise.name}</span>
            <.origin_badge origin={Exercise.origin(exercise)} />
            <.category_badge category={exercise.category} />
            <span class="exercise-duration gr-numeral">
              {gettext("exercise.duration_minutes", count: exercise.default_duration_minutes)}
            </span>
            <span class="exercise-tempo gr-numeral">
              {gettext("exercise.tempo_range",
                start: exercise.default_start_bpm,
                target: exercise.default_target_bpm
              )}
            </span>
          </button>
        </li>
      </ul>

      <p :if={@total_count == 0} id="library-empty" class="muted">
        {gettext("plan.library.empty")}
      </p>

      <div :if={@total_count > 0 and @shown_count == 0} id="library-no-results">
        <p>{gettext("plan.library.no_results")}</p>
        <button
          type="button"
          id="library-clear-filters"
          class="secondary-button"
          phx-click="clear_filters"
        >
          {gettext("plan.library.clear_filters")}
        </button>
      </div>

      <.invitation
        :if={@own_count == 0 and @total_count > 0}
        id="library-invitation"
        new_path="/exercises/new?from=plan"
        new_id="library-invitation-new-exercise"
      />

      <a id="library-new-exercise" href="/exercises/new?from=plan" class="secondary-link">
        {gettext("plan.library.new_exercise")}
      </a>
    </section>
    """
  end
end
