defmodule FretmonkWeb.PlanComponents do
  @moduledoc """
  Server-rendered parts of the Plan screen: the empty state and the exercise library
  (contracts/ui-plan-screen.md §§ 1, 5). The week itself is drawn by the `PlanBoard` hook.
  """
  use Phoenix.Component
  alias Phoenix.LiveView.JS
  use Gettext, backend: FretmonkWeb.Gettext

  import FretmonkWeb.ExerciseComponents,
    only: [category_chip: 1, invitation: 1, origin_note: 1, origin_tag: 1]

  import FretmonkWeb.CoreComponents, only: [icon: 1]
  import FretmonkWeb.ShellComponents, only: [page_header: 1]
  import FretmonkWeb.StateComponents, only: [notice: 1]

  alias Fretmonk.Exercises.{Category, Exercise}

  # "Publish to gallery" is offered for an unpublished plan and for a team-withdrawn one once a
  # counted change lifted the block (contracts/ui.md § 1).
  defp publish_action?(nil), do: false
  defp publish_action?(%{status: status}) when status in [nil, :withdrawn_by_author], do: true
  defp publish_action?(%{status: :withdrawn_by_team, changed?: changed?}), do: changed?
  defp publish_action?(_publish), do: false

  @doc """
  The switcher of the Plan screen (contracts/ui-plans-order.md): the active plans in plan
  order as toggle chips that navigate to `/plan/:id`; the shown plan carries `aria-current`
  and a visible "Current" mark. Rendered only when some active plan differs from the shown one.
  """
  attr :plans, :list, required: true, doc: "active plans in effective order"
  attr :shown_id, :string, required: true

  def plan_switcher(assigns) do
    ~H"""
    <nav
      :if={Enum.any?(@plans, &(&1.id != @shown_id))}
      id="plan-switcher"
      class="plan-switcher"
      aria-label={gettext("plan.switcher.label")}
    >
      <ul id="plan-switcher-list" class="plan-switcher-list">
        <li :for={plan <- @plans}>
          <.link
            id={"plan-switcher-#{plan.id}"}
            navigate={"/plan/#{plan.id}"}
            class="chip plan-switcher-chip"
            aria-current={if(plan.id == @shown_id, do: "page")}
          >
            <span class="plan-switcher-name" data-user-data>{plan.name}</span>
            <span :if={plan.id == @shown_id} id="plan-switcher-current" class="tag">
              {gettext("plan.switcher.current")}
            </span>
          </.link>
        </li>
      </ul>
    </nav>
    """
  end

  @doc """
  The "Move up" / "Move down" controls of an active row on "Meus planos"
  (contracts/ui-plans-order.md). At the first and last row the matching control is
  `aria-disabled` and described by a hidden hint; rendered only by the caller with two or more
  active plans.
  """
  attr :plan_id, :string, required: true
  attr :name, :string, required: true
  attr :request_id, :string, required: true
  attr :first?, :boolean, default: false
  attr :last?, :boolean, default: false

  def move_controls(assigns) do
    ~H"""
    <button
      type="button"
      id={"plans-move-up-#{@plan_id}"}
      class="secondary-button"
      aria-label={gettext("plans.move_up.label", name: @name)}
      aria-disabled={if(@first?, do: "true")}
      aria-describedby={if(@first?, do: "plans-move-up-hint-#{@plan_id}")}
      phx-click="move_plan"
      phx-value-plan_id={@plan_id}
      phx-value-direction="up"
      phx-value-request_id={@request_id}
    >
      {gettext("plans.move_up")}
    </button>
    <span :if={@first?} id={"plans-move-up-hint-#{@plan_id}"} class="sr-only">
      {gettext("plans.move.first")}
    </span>
    <button
      type="button"
      id={"plans-move-down-#{@plan_id}"}
      class="secondary-button"
      aria-label={gettext("plans.move_down.label", name: @name)}
      aria-disabled={if(@last?, do: "true")}
      aria-describedby={if(@last?, do: "plans-move-down-hint-#{@plan_id}")}
      phx-click="move_plan"
      phx-value-plan_id={@plan_id}
      phx-value-direction="down"
      phx-value-request_id={@request_id}
    >
      {gettext("plans.move_down")}
    </button>
    <span :if={@last?} id={"plans-move-down-hint-#{@plan_id}"} class="sr-only">
      {gettext("plans.move.last")}
    </span>
    """
  end

  @doc """
  The selected plan's header: its heading, the link to "Meus planos" and the "Practice today"
  link labelled per the active plan. Plan management lives on `/plans`.
  """
  attr :plan, :map, required: true
  attr :active_name, :string, default: nil
  attr :active_count, :integer, default: 0
  attr :active_plans, :list, default: []
  attr :request_id, :string, default: nil
  attr :read_only?, :boolean, default: false

  attr :publish, :map,
    default: nil,
    doc:
      "`%{block_count: n, publication_id: id | nil, status: atom | nil, reach: atom | nil, changed?: boolean}` from `Publications.publish_state/2`"

  def plan_header(assigns) do
    ~H"""
    <.page_header id="plan-header">
      <:title>
        <h1 id="plan-heading" data-user-data>{@plan.name}</h1>
      </:title>
      <:subtitle>
        <p id="plan-intro">{gettext("plan.intro")}</p>
        <p :if={@plan.origin in [:gallery, :community]} class="plan-origin">
          <span id="plan-origin" class="tag" data-user-data>
            <%= cond do %>
              <% @plan.origin == :gallery -> %>
                {gettext("plan.origin.copied_from_team")}
              <% true -> %>
                {gettext("plan.origin.copied_from",
                  title: @plan.source_title,
                  author: @plan.source_author
                )}
            <% end %>
          </span>
        </p>
        <FretmonkWeb.LimitComponents.read_only_tag :if={@read_only?} id="plan-read-only-tag" />
        <.link navigate="/plans" id="plan-my-plans" class="text-link">
          {gettext("plan.my_plans")}
        </.link>
        <.plan_switcher plans={@active_plans} shown_id={@plan.id} />
      </:subtitle>
      <:aside>
        <div id="plan-save-indicator" class="save-indicator" role="status" phx-update="ignore"></div>
        <dl id="plan-summary" class="plan-stats">
          <div class="plan-stat">
            <dt>{gettext("plan.week_total")}</dt>
            <dd id="week-total" class="fm-numeral" phx-update="ignore"></dd>
          </div>
          <div class="plan-stat">
            <dt>{gettext("plan.study_days")}</dt>
            <dd id="study-days" class="fm-numeral" phx-update="ignore"></dd>
          </div>
        </dl>
        <.notice
          :if={@publish && @publish.status == :withdrawn_by_team}
          id="plan-team-withdrawn"
          kind={:neutral}
          role="status"
        >
          <:title>{gettext("plan.team_withdrawn.title")}</:title>
          {if @publish.changed?,
            do: gettext("plan.team_withdrawn.can_publish"),
            else: gettext("plan.team_withdrawn.change_first")}
        </.notice>
        <%= if @publish && @publish.status == :published do %>
          <.link
            id="plan-published-link"
            navigate={"/gallery/publications/#{@publish.publication_id}"}
            class="text-link"
          >
            {gettext("plan.published_link")}
          </.link>
          <span id="plan-published" class="tag">{gettext("plan.published")}</span>
          <span :if={@publish.changed?} id="plan-unpublished-changes" class="tag">
            {gettext("plan.unpublished_changes")}
          </span>
          <span id="publication-reach" class="tag" data-reach={@publish.reach}>
            {if @publish.reach == :public,
              do: gettext("plan.reach.public"),
              else: gettext("plan.reach.signed_in")}
          </span>
          <button
            :if={@publish.reach == :signed_in}
            type="button"
            id="publication-make-public"
            phx-click="make_public"
            class="secondary-button"
          >
            {gettext("plan.make_public")}
          </button>
          <.link
            id="plan-update-publication"
            navigate={"/plan/#{@plan.id}/publish/update"}
            class="secondary-button"
          >
            {gettext("plan.update_publication")}
          </.link>
          <button
            type="button"
            id="plan-withdraw"
            phx-click="withdraw"
            class="outline-button"
          >
            {gettext("plan.withdraw")}
          </button>
        <% end %>
        <.link
          :if={publish_action?(@publish) && @publish.block_count > 0}
          id="plan-publish"
          navigate={"/plan/#{@plan.id}/publish"}
          class="secondary-button"
        >
          {gettext("plan.publish")}
        </.link>
        <button
          :if={publish_action?(@publish) && @publish.block_count == 0}
          type="button"
          id="plan-publish"
          disabled
          aria-describedby="plan-publish-hint"
          class="secondary-button"
        >
          {gettext("plan.publish")}
        </button>
        <p
          :if={publish_action?(@publish) && @publish.block_count == 0}
          id="plan-publish-hint"
          class="muted"
        >
          {gettext("plan.publish_hint")}
        </p>
        <p id="plan-active-state" class="tag" data-active={to_string(@plan.active)}>
          {if @plan.active, do: gettext("plan.state.active"), else: gettext("plan.state.inactive")}
        </p>
        <button
          :if={!@plan.active}
          type="button"
          id="plan-activate"
          class="secondary-button"
          phx-click="activate_plan"
          phx-value-request_id={@request_id}
        >
          {gettext("plan.activate")}
        </button>
        <button
          :if={@plan.active}
          type="button"
          id="plan-deactivate"
          class="outline-button"
          phx-click="deactivate_plan"
          phx-value-request_id={@request_id}
        >
          {gettext("plan.deactivate")}
        </button>
        <.link navigate="/practice" id="practice-today" class="primary-button action-link">
          <.icon name="hero-play-solid" />
          <span :if={@active_count >= 2}>
            {ngettext(
              "plan.practice_today_count",
              "plan.practice_today_count.other",
              @active_count,
              count: @active_count
            )}
          </span>
          <span :if={@active_count == 1 and @plan.active}>{gettext("plan.practice_today")}</span>
          <span :if={@active_count == 1 and !@plan.active} data-user-data>
            {gettext("plan.practice_today_active", name: @active_name)}
          </span>
          <span :if={@active_count == 0}>{gettext("plan.practice_today_choose")}</span>
        </.link>
      </:aside>
    </.page_header>
    """
  end

  @doc """
  The inline confirmation of withdrawing the plan's publication (contracts/ui.md § 2). It takes
  focus when it opens; cancelling returns focus to `#plan-withdraw`.
  """
  attr :plan, :map, required: true

  def withdraw_panel(assigns) do
    ~H"""
    <section
      id="plan-withdraw-panel"
      role="region"
      aria-labelledby="plan-withdraw-heading"
      tabindex="-1"
      phx-mounted={JS.focus()}
      class="notice notice-neutral"
    >
      <div class="notice-body">
        <h2 id="plan-withdraw-heading" class="notice-title" data-user-data>
          {gettext("plan.withdraw.heading", title: @plan.name)}
        </h2>
        <p id="plan-withdraw-body">{gettext("plan.withdraw.body")}</p>
        <div class="notice-actions">
          <button
            type="button"
            id="plan-withdraw-cancel"
            class="outline-button"
            phx-click={JS.push("withdraw_cancel") |> JS.focus(to: "#plan-withdraw")}
          >
            {gettext("plan.withdraw.cancel")}
          </button>
          <button
            type="button"
            id="plan-withdraw-confirm"
            class="outline-button withdraw-confirm"
            phx-click="withdraw_confirm"
            phx-disable-with={gettext("plan.withdraw.confirm")}
          >
            {gettext("plan.withdraw.confirm")}
          </button>
        </div>
      </div>
    </section>
    """
  end

  @doc """
  The inline confirmation of making the plan's signed-in-only publication public
  (contracts/ui.md, FR-015, FR-016). It takes focus when it opens; cancelling returns focus to
  `#publication-make-public` and changes nothing.
  """
  attr :plan, :map, required: true

  def make_public_panel(assigns) do
    ~H"""
    <section
      id="publication-make-public-confirmation"
      role="region"
      aria-labelledby="publication-make-public-heading"
      tabindex="-1"
      phx-mounted={JS.focus()}
      class="notice notice-neutral"
    >
      <div class="notice-body">
        <h2 id="publication-make-public-heading" class="notice-title" data-user-data>
          {gettext("plan.make_public.heading", title: @plan.name)}
        </h2>
        <p id="publication-make-public-body" role="status">{gettext("plan.make_public.body")}</p>
        <div class="notice-actions">
          <button
            type="button"
            id="publication-make-public-cancel"
            class="outline-button"
            phx-click={JS.push("make_public_cancel") |> JS.focus(to: "#publication-make-public")}
          >
            {gettext("plan.make_public.cancel")}
          </button>
          <button
            type="button"
            id="publication-make-public-confirm"
            class="primary-button"
            phx-click="make_public_confirm"
            phx-disable-with={gettext("plan.make_public.confirm")}
          >
            {gettext("plan.make_public.confirm")}
          </button>
        </div>
      </div>
    </section>
    """
  end

  @doc "Shown while the user has no plan; creating one is idempotent."
  attr :request_id, :string, required: true

  def empty_state(assigns) do
    ~H"""
    <section id="plan-empty" class="card" aria-labelledby="plan-empty-heading">
      <h2 id="plan-empty-heading">{gettext("plan.empty.heading")}</h2>
      <p class="plan-empty-text">{gettext("plan.empty.body")}</p>
      <div class="plan-empty-actions">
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
      </div>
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
            <label for="library-q" class="field-label">{gettext("plan.library.search_label")}</label>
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
            marker={false}
            pressed={is_nil(@category)}
            phx-click="library_category"
            phx-value-category=""
          />
          <.category_chip
            :for={category <- Category.all()}
            id={"library-category-#{category}"}
            compact
            marker={false}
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
              <span class="library-item-title">
                <span class="library-item-name" data-user-data>{exercise.name}</span>
                <.origin_tag
                  origin={Exercise.origin(exercise)}
                  id={"library-origin-#{exercise.id}"}
                />
              </span>
              <span class="library-item-meta">
                {gettext("plan.library.item_meta",
                  category: Category.label(exercise.category),
                  minutes: exercise.default_duration_minutes
                )}
              </span>
              <.origin_note exercise={exercise} class="library-item-origin-note" />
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
