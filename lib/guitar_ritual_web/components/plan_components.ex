defmodule GuitarRitualWeb.PlanComponents do
  @moduledoc """
  Server-rendered parts of the Plan screen: the empty state and the exercise library
  (contracts/ui-plan-screen.md §§ 1, 5). The week itself is drawn by the `PlanBoard` hook.
  """
  use Phoenix.Component
  use Gettext, backend: GuitarRitualWeb.Gettext

  alias Phoenix.LiveView.JS

  import GuitarRitualWeb.ExerciseComponents,
    only: [category_chip: 1, invitation: 1, team_origin: 1]

  import GuitarRitualWeb.CoreComponents, only: [icon: 1]
  import GuitarRitualWeb.ShellComponents, only: [page_header: 1]

  alias GuitarRitual.Exercises.{Category, Exercise}

  @doc """
  The user's plans, active first. The selected one carries `aria-current`; every inactive
  one offers "Make active" (contracts/ui-plan-list.md §§ 2, 7). The active state is text,
  never colour only.
  """
  attr :plans, :any, required: true
  attr :selected_id, :string, default: nil
  attr :active_id, :string, default: nil
  attr :request_id, :string, required: true
  attr :no_active?, :boolean, default: false
  attr :name_form, :any, default: nil
  attr :name_mode, :atom, default: nil
  attr :name_error, :string, default: nil

  def plan_list(assigns) do
    ~H"""
    <section id="plan-list" class="plan-list" aria-labelledby="plan-list-heading">
      <h2 id="plan-list-heading">{gettext("plan.list.title")}</h2>

      <button
        :if={@name_mode != :new}
        type="button"
        id="plan-new"
        class="secondary-button plan-new"
        phx-click="new_plan"
      >
        {gettext("plan.list.new")}
      </button>

      <.name_form
        :if={@name_mode == :new}
        id="plan-new-form"
        form={@name_form}
        error={@name_error}
        request_id={@request_id}
        submit="save_new_plan"
        save_label={gettext("plan.new.save")}
        cancel_label={gettext("plan.new.cancel")}
      />

      <p :if={@no_active?} id="plan-no-active-notice" role="status" class="plan-notice">
        {gettext("plan.list.no_active_notice")}
      </p>

      <ul id="plan-items" class="plan-list-items" phx-update="stream">
        <li :for={{id, plan} <- @plans} id={id} class="plan-list-item">
          <.link
            patch={"/plan/#{plan.id}"}
            id={"plan-select-#{plan.id}"}
            class="plan-list-select"
            aria-current={if(plan.id == @selected_id, do: "page")}
          >
            <span class="plan-list-name" data-user-data>{plan.name}</span>
            <span
              :if={plan.id == @active_id}
              id={"plan-active-badge-#{plan.id}"}
              class="plan-active-badge"
            >
              {gettext("plan.active_badge")}
            </span>
          </.link>
          <button
            :if={plan.id != @active_id}
            type="button"
            id={"plan-activate-#{plan.id}"}
            class="secondary-button plan-list-activate"
            aria-label={gettext("plan.make_active_named", name: plan.name)}
            phx-click="activate_plan"
            phx-value-plan_id={plan.id}
            phx-value-request_id={@request_id}
          >
            {gettext("plan.make_active")}
          </button>
        </li>
      </ul>
    </section>
    """
  end

  @doc """
  The selected plan's header: its heading, whether it is active, "Make active" when it is
  not, and the "Practice today" link labelled per the active plan (contracts/ui-plan-list.md § 5).
  """
  attr :plan, :map, required: true
  attr :active_name, :string, default: nil
  attr :request_id, :string, required: true
  attr :name_form, :any, default: nil
  attr :name_mode, :atom, default: nil
  attr :name_error, :string, default: nil

  def plan_header(assigns) do
    ~H"""
    <.page_header id="plan-header">
      <:title>
        <h1 id="plan-heading" data-user-data>{@plan.name}</h1>
      </:title>
      <:subtitle>
        <p id="plan-intro">{gettext("plan.intro")}</p>
        <p :if={@plan.origin == :gallery} id="plan-origin" class="plan-origin" data-user-data>
          {gettext("plan.origin.copied_from",
            title: @plan.source_title,
            author: gettext("gallery.author.team")
          )}
        </p>
        <div class="plan-header-bar">
          <p id="plan-active-state" class="plan-active-state">
            {if @plan.active, do: gettext("plan.state.active"), else: gettext("plan.state.inactive")}
          </p>
          <button
            :if={!@plan.active}
            type="button"
            id="plan-make-active"
            class="secondary-button plan-make-active"
            phx-click="activate_plan"
            phx-value-plan_id={@plan.id}
            phx-value-request_id={@request_id}
          >
            {gettext("plan.make_active")}
          </button>
          <button
            :if={@name_mode != :rename}
            type="button"
            id="plan-rename"
            class="secondary-button"
            phx-click="rename_plan"
          >
            {gettext("plan.rename")}
          </button>
          <button
            type="button"
            id="plan-duplicate"
            class="secondary-button"
            phx-click="duplicate_plan"
            phx-value-request_id={@request_id}
          >
            {gettext("plan.duplicate")}
          </button>
          <button
            type="button"
            id="plan-delete"
            class="secondary-button"
            phx-click={
              JS.push("ask_delete") |> JS.dispatch("gr:open-dialog", to: "#plan-delete-dialog")
            }
          >
            {gettext("plan.delete")}
          </button>
        </div>
        <.name_form
          :if={@name_mode == :rename}
          id="plan-rename-form"
          form={@name_form}
          error={@name_error}
          request_id={@request_id}
          submit="save_rename"
          save_label={gettext("plan.rename.save")}
          cancel_label={gettext("plan.rename.cancel")}
        />
      </:subtitle>
      <:aside>
        <div id="plan-save-indicator" class="save-indicator" role="status" phx-update="ignore"></div>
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
        <.link navigate="/practice" id="practice-today" class="primary-button action-link">
          <span :if={@plan.active}>{gettext("plan.practice_today")}</span>
          <span :if={!@plan.active and @active_name} data-user-data>
            {gettext("plan.practice_today_active", name: @active_name)}
          </span>
          <span :if={!@plan.active and is_nil(@active_name)}>
            {gettext("plan.practice_today_choose")}
          </span>
        </.link>
      </:aside>
    </.page_header>
    """
  end

  @doc """
  The inline plan-name form shared by "new plan" and "rename" (contracts/ui-plan-list.md § 3).
  Validation messages come from the server; Escape closes the form.
  """
  attr :id, :string, required: true
  attr :form, :any, required: true
  attr :error, :string, default: nil
  attr :request_id, :string, required: true
  attr :submit, :string, required: true
  attr :save_label, :string, required: true
  attr :cancel_label, :string, required: true

  def name_form(assigns) do
    ~H"""
    <.form
      for={@form}
      id={@id}
      class="plan-name-form"
      phx-change="validate_plan_name"
      phx-submit={@submit}
      phx-window-keydown="close_plan_form"
      phx-key="Escape"
    >
      <input type="hidden" name="request_id" value={@request_id} />
      <div class="field">
        <label for={"#{@id}-name"}>{gettext("plan.name.label")}</label>
        <input
          type="text"
          id={"#{@id}-name"}
          name={@form[:name].name}
          value={@form[:name].value}
          autocomplete="off"
          maxlength="200"
          aria-invalid={if(@error, do: "true")}
          aria-describedby={if(@error, do: "#{@id}-error")}
          phx-hook=".SelectName"
        />
        <script :type={Phoenix.LiveView.ColocatedHook} name=".SelectName">
          export default {
            mounted() {
              this.el.focus()
              this.el.select()
            }
          }
        </script>
        <p :if={@error} id={"#{@id}-error"} class="field-error" role="alert">{@error}</p>
      </div>
      <div class="plan-name-actions">
        <button type="submit" class="primary-button">{@save_label}</button>
        <button type="button" class="secondary-button" phx-click="close_plan_form">
          {@cancel_label}
        </button>
      </div>
    </.form>
    """
  end

  @doc "Shown while the user has no plan; creating one is idempotent."
  attr :request_id, :string, required: true

  def empty_state(assigns) do
    ~H"""
    <section id="plan-empty" class="card" aria-labelledby="plan-empty-heading">
      <h2 id="plan-empty-heading">{gettext("plan.empty.heading")}</h2>
      <p>{gettext("plan.empty.body")}</p>
      <.link
        href="/gallery#gallery-team"
        id="plan-empty-gallery"
        class="primary-button"
      >
        {gettext("plan.empty.pick_ready_made")}
      </.link>
      <button
        type="button"
        id="create-plan"
        class="secondary-button"
        phx-click="create_plan"
        phx-value-request_id={@request_id}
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
    <section id="plan-library" class="plan-library card" aria-labelledby="plan-library-heading">
      <h2 id="plan-library-heading">{gettext("plan.library.title")}</h2>
      <p id="library-add-to" class="library-add-to" phx-update="ignore"></p>

      <a id="library-new-exercise" href="/exercises/new?from=plan" class="outline-button">
        {gettext("plan.library.new_exercise")}
      </a>

      <%= if @total_count > 0 do %>
        <.form
          for={%{}}
          as={:filter}
          id="library-filter"
          role="search"
          class="library-filter"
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
              placeholder={gettext("plan.library.search_placeholder")}
              autocomplete="off"
              phx-debounce="200"
            />
          </div>
        </.form>

        <div
          id="library-categories"
          class="library-categories"
          role="group"
          aria-label={gettext("plan.library.filter_label")}
        >
          <.category_chip
            id="library-category-all"
            compact
            pressed={is_nil(@category)}
            phx-click="library_category"
            phx-value-category=""
          />
          <.category_chip
            :for={category <- Category.all()}
            id={"library-category-#{category}"}
            compact
            category={category}
            pressed={@category == category}
            phx-click="library_category"
            phx-value-category={category}
          />
        </div>
      <% end %>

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
            <span
              class="category-marker"
              aria-hidden="true"
              style={"background: var(#{Category.css_token(exercise.category)})"}
            ></span>
            <span class="library-item-text">
              <span class="library-item-name" data-user-data>{exercise.name}</span>
              <span class="library-item-meta">
                {gettext("plan.library.item_meta",
                  category: Category.label(exercise.category),
                  minutes: exercise.default_duration_minutes
                )}
              </span>
              <.team_origin exercise={exercise} class="library-item-team-origin" />
            </span>
            <.icon name="hero-plus" class="library-item-icon" />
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
          class="outline-button"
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
    </section>
    """
  end
end
