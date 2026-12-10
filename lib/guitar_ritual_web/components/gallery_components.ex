defmodule GuitarRitualWeb.GalleryComponents do
  @moduledoc """
  Building blocks of the gallery list (contracts/ui-gallery.md § 2). Plan text is untrusted and
  is only ever rendered through HEEx escaping, marked `data-user-data`.
  """
  use GuitarRitualWeb, :html

  import GuitarRitualWeb.ExerciseComponents, only: [category_badge: 1, confirm_dialog: 1]

  alias GuitarRitual.Gallery.{Level, Topic}
  alias GuitarRitual.Plans.Day
  alias GuitarRitualWeb.Duration

  attr :q, :string, default: ""
  attr :level, :string, default: nil
  attr :topic, :string, default: nil

  @doc "The level and topic filter controls (the form events are handled by the LiveView)."
  def filters(assigns) do
    ~H"""
    <.form
      for={%{}}
      as={:filter}
      id="gallery-filters"
      role="search"
      class="gallery-filters"
      phx-change="filter"
      phx-submit="filter"
    >
      <div class="field">
        <label for="gallery-q">{gettext("gallery.search.label")}</label>
        <input
          id="gallery-q"
          type="search"
          name="q"
          value={@q}
          maxlength="200"
          autocomplete="off"
          placeholder={gettext("gallery.search.placeholder")}
          phx-debounce="300"
        />
      </div>
      <div class="field">
        <label for="gallery-level">{gettext("gallery.filter.level")}</label>
        <select id="gallery-level" name="level">
          <option value="" selected={is_nil(@level)}>{gettext("gallery.filter.all")}</option>
          <option :for={level <- Level.values()} value={level} selected={@level == level}>
            {Level.label(level)}
          </option>
        </select>
      </div>
      <div class="field">
        <label for="gallery-topic">{gettext("gallery.filter.topic")}</label>
        <select id="gallery-topic" name="topic">
          <option value="" selected={is_nil(@topic)}>{gettext("gallery.filter.all")}</option>
          <option :for={topic <- Topic.values()} value={topic} selected={@topic == topic}>
            {Topic.label(topic)}
          </option>
        </select>
      </div>
    </.form>
    """
  end

  attr :id, :string, required: true
  attr :card, :map, required: true
  attr :href, :string, required: true

  @doc "One plan card: a single link whose accessible name is its visible content (label in name)."
  def plan_card(assigns) do
    ~H"""
    <li id={@id} class="gallery-card">
      <a
        id={"gallery-plan-link-#{@card.key}"}
        href={@href}
        class="gallery-card-link"
      >
        <h3 data-role="title" data-user-data class="gallery-card-title">{@card.title}</h3>
        <p data-role="author" class="gallery-card-author">{gettext("gallery.author.team")}</p>
        <p data-role="level" class="gallery-card-level">{Level.label(@card.level)}</p>
        <ul data-role="topics" class="gallery-card-topics">
          <li :for={topic <- @card.topics}>{Topic.label(topic)}</li>
        </ul>
        <p data-role="totals" class="gallery-card-totals">
          {gettext("gallery.card.totals",
            days:
              ngettext(
                "gallery.card.days_per_week.one",
                "gallery.card.days_per_week.other",
                @card.study_days,
                count: @card.study_days
              ),
            minutes:
              ngettext(
                "gallery.card.minutes_per_week.one",
                "gallery.card.minutes_per_week.other",
                @card.weekly_minutes,
                count: @card.weekly_minutes
              )
          )}
        </p>
      </a>
    </li>
    """
  end

  @doc "Shown when the team has not published any plan yet."
  def empty_state(assigns) do
    ~H"""
    <section id="gallery-empty" class="empty-state">
      <.icon name="hero-squares-2x2" class="empty-state-icon" />
      <h2>{gettext("gallery.empty.heading")}</h2>
      <p>{gettext("gallery.empty.body")}</p>
      <.link navigate="/plan" id="gallery-empty-back" class="outline-button">
        {gettext("gallery.empty.action")}
      </.link>
    </section>
    """
  end

  @doc "Shown when the plans could not be read; `retry_href` is the same address."
  attr :retry_href, :string, required: true

  def load_error(assigns) do
    ~H"""
    <div id="gallery-load-error" role="alert" class="gallery-panel">
      <p>{gettext("gallery.load_error")}</p>
      <a id="gallery-retry" href={@retry_href} class="secondary-button action-link">
        {gettext("gallery.retry")}
      </a>
    </div>
    """
  end

  attr :plan, :map, required: true
  attr :copy, :map, default: nil, doc: "the just-made copy (`id`, `name`), once there is one"
  attr :warn_again, :boolean, default: false, doc: "the user already has a copy of this plan"

  attr :copy_error, :string,
    default: nil,
    doc: "why the last copy was refused or did not complete"

  attr :back_href, :string, required: true
  attr :open_href, :any, required: true, doc: "function from a template key to its exercise path"

  @doc "A whole plan, read-only: header, totals and the week from Monday to Sunday (§ 3)."
  def week(assigns) do
    ~H"""
    <nav aria-label={gettext("gallery.back")}>
      <a id="gallery-back" href={@back_href} class="gallery-back action-link">
        {gettext("gallery.back")}
      </a>
    </nav>

    <article id="gallery-plan" class="gallery-plan">
      <h1 id="gallery-plan-title" data-user-data class="gallery-plan-title">{@plan.title}</h1>
      <p id="gallery-plan-author" class="gallery-card-author">{gettext("gallery.author.team")}</p>
      <p id="gallery-plan-level" class="gallery-card-level">{Level.label(@plan.level)}</p>
      <ul id="gallery-plan-topics" class="gallery-card-topics">
        <li :for={topic <- @plan.topics}>{Topic.label(topic)}</li>
      </ul>
      <p
        :if={String.trim(@plan.description) != ""}
        id="gallery-plan-description"
        data-user-data
        class="gallery-plan-description"
      >
        {@plan.description}
      </p>
      <.copy_control plan={@plan} copy={@copy} warn_again={@warn_again} copy_error={@copy_error} />
      <p id="gallery-plan-totals" class="gallery-plan-totals">
        {ngettext(
          "gallery.plan.study_days.one",
          "gallery.plan.study_days.other",
          @plan.totals.study_days,
          count: @plan.totals.study_days
        )}
        <span aria-hidden="true">·</span>
        {gettext("gallery.plan.week_total", total: Duration.format_minutes(@plan.totals.week_minutes))}
      </p>

      <ol id="gallery-week" class="gallery-week">
        <li
          :for={day <- Day.all()}
          id={"gallery-day-#{day}"}
          class="gallery-day"
          aria-labelledby={"gallery-day-#{day}-heading"}
        >
          <h2 id={"gallery-day-#{day}-heading"} class="gallery-day-heading">{Day.label(day)}</h2>
          <% blocks = Enum.filter(@plan.blocks, &(&1.day == day)) %>
          <%= if blocks == [] do %>
            <p id={"gallery-day-#{day}-rest"} class="gallery-day-rest">
              {gettext("gallery.plan.rest")}
            </p>
          <% else %>
            <p id={"gallery-day-#{day}-total"} class="gallery-day-total">
              {Duration.format_minutes(@plan.totals.days[day])}
            </p>
            <ol class="gallery-blocks">
              <li
                :for={block <- blocks}
                id={"gallery-block-#{day}-#{block.position}"}
                class="gallery-block"
              >
                <a
                  id={"gallery-block-#{day}-#{block.position}-open"}
                  href={@open_href.(block.template.key)}
                  class="gallery-block-link"
                >
                  <span data-user-data class="gallery-block-name">{block.template.name}</span>
                  <.category_badge category={block.template.category} />
                  <span class="gallery-block-meta">
                    {Duration.format_minutes(block.duration_minutes)}
                  </span>
                  <span class="gallery-block-meta">
                    {gettext("exercise.tempo_range", start: block.start_bpm, target: block.target_bpm)}
                  </span>
                  <span :if={"metronome" in block.tools} class="gallery-block-meta">
                    {gettext("gallery.plan.metronome")}
                  </span>
                </a>
              </li>
            </ol>
          <% end %>
        </li>
      </ol>
    </article>
    """
  end

  attr :plan, :map, required: true
  attr :copy, :map, default: nil
  attr :warn_again, :boolean, default: false
  attr :copy_error, :string, default: nil

  # The copy button, its status region and the "make it active?" question (ui-copy.md §§ 2–3).
  defp copy_control(assigns) do
    ~H"""
    <div class="gallery-copy">
      <button
        id="gallery-copy"
        type="button"
        class="primary-button gallery-copy-button"
        phx-hook=".CopyRequest"
        data-plan-key={@plan.key}
        data-idle-text={gettext("gallery.copy.button")}
        data-busy-text={gettext("gallery.copy.in_progress")}
      >
        {gettext("gallery.copy.button")}
      </button>
      <div id="gallery-copy-status" role="status" aria-live="polite" class="gallery-copy-status">
        <p :if={@copy_error} id="gallery-copy-error" role="alert">{@copy_error}</p>
      </div>
    </div>

    <.confirm_dialog
      :if={@warn_again}
      id="gallery-copy-again"
      close_click="#gallery-copy-again-cancel"
      title={gettext("plan.copy.again_title")}
      body={gettext("plan.copy.again_body")}
    >
      <:actions>
        <button
          type="button"
          id="gallery-copy-again-confirm"
          class="primary-button"
          data-copy-again
        >
          {gettext("plan.copy.again_confirm")}
        </button>
        <button
          type="button"
          id="gallery-copy-again-cancel"
          class="secondary-button"
          autofocus
          phx-click={
            JS.push("cancel_copy") |> JS.dispatch("gr:close-dialog", to: "#gallery-copy-again")
          }
        >
          {gettext("plan.copy.again_cancel")}
        </button>
      </:actions>
    </.confirm_dialog>

    <.confirm_dialog
      :if={@copy}
      id="gallery-copy-question"
      close_click="#gallery-copy-not-now"
      title={gettext("plan.copy.activate_title", name: @copy.name)}
      body={gettext("plan.copy.activate_body")}
    >
      <:actions>
        <button
          type="button"
          id="gallery-copy-yes"
          class="primary-button"
          autofocus
          phx-click="activate_copy"
        >
          {gettext("plan.copy.yes")}
        </button>
        <button type="button" id="gallery-copy-not-now" class="secondary-button" phx-click="not_now">
          {gettext("plan.copy.not_now")}
        </button>
      </:actions>
    </.confirm_dialog>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyRequest">
      export default {
        mounted() {
          this.el.addEventListener("click", () => this.request("copy"))
          this.onAgain = event => {
            if (event.target.closest("[data-copy-again]")) this.request("copy_again")
          }
          document.addEventListener("click", this.onAgain)
        },
        destroyed() {
          document.removeEventListener("click", this.onAgain)
        },
        request(event) {
          if (this.el.getAttribute("aria-disabled") === "true") return
          const storeKey = "gr:copy:" + this.el.dataset.planKey
          let requestId = sessionStorage.getItem(storeKey)
          if (!requestId) {
            requestId = crypto.randomUUID()
            sessionStorage.setItem(storeKey, requestId)
          }
          this.setBusy(true)
          this.pushEvent(event, {request_id: requestId}, reply => {
            this.setBusy(false)
            if (["copied", "refused", "cancelled"].includes(reply.outcome)) {
              sessionStorage.removeItem(storeKey)
            }
            const open = id => {
              const dialog = document.getElementById(id)
              if (dialog) dialog.dispatchEvent(new CustomEvent("gr:open-dialog", {bubbles: true}))
            }
            if (reply.outcome === "copied") open("gallery-copy-question")
            if (reply.outcome === "warning") open("gallery-copy-again")
          })
        },
        setBusy(busy) {
          this.el.setAttribute("aria-disabled", busy ? "true" : "false")
          this.el.textContent = busy ? this.el.dataset.busyText : this.el.dataset.idleText
        },
      }
    </script>
    """
  end

  attr :view, :map, required: true
  attr :back_href, :string, required: true

  @doc "One block's exercise, read-only: no clips, no customize, no editing (§ 4)."
  def exercise_view(assigns) do
    ~H"""
    <article id="gallery-exercise" class="gallery-exercise" aria-labelledby="gallery-exercise-name">
      <h1 id="gallery-exercise-name" data-user-data>{@view.template.name}</h1>
      <p id="gallery-exercise-category">
        <.category_badge category={@view.template.category} />
      </p>
      <p id="gallery-exercise-duration">
        {gettext("exercise.duration_minutes", count: @view.template.default_duration_minutes)}
      </p>
      <p id="gallery-exercise-tempos">
        {gettext("exercise.tempo_range",
          start: @view.template.default_start_bpm,
          target: @view.template.default_target_bpm
        )}
      </p>
      <p id="gallery-exercise-material">{gettext("exercise.material.instructions_only")}</p>
      <h2 id="gallery-exercise-instructions-heading">
        {gettext("exercise.template.instructions_heading")}
      </h2>
      <div
        id="gallery-exercise-instructions"
        class="whitespace-pre-line"
        data-user-data
        aria-labelledby="gallery-exercise-instructions-heading"
      >
        <%= if String.trim(@view.template.instructions || "") == "" do %>
          {gettext("exercise.template.no_instructions")}
        <% else %>
          {@view.template.instructions}
        <% end %>
      </div>
      <p>
        <a id="gallery-exercise-back" href={@back_href} class="gallery-back action-link">
          {gettext("gallery.exercise.back")}
        </a>
      </p>
    </article>
    """
  end

  attr :back_href, :string, required: true

  @doc "Shown for an unknown, malformed or unlisted plan address (§ 5)."
  def unavailable(assigns) do
    ~H"""
    <section id="gallery-unavailable" role="status" class="gallery-panel">
      <h1>{gettext("gallery.unavailable.heading")}</h1>
      <p>{gettext("gallery.unavailable.body")}</p>
      <a id="gallery-unavailable-back" href={@back_href} class="secondary-button action-link">
        {gettext("gallery.unavailable.back")}
      </a>
    </section>
    """
  end
end
