defmodule FretmonkWeb.GalleryComponents do
  @moduledoc """
  Building blocks of the gallery list (contracts/ui-gallery.md § 2). Plan text is untrusted and
  is only ever rendered through HEEx escaping, marked `data-user-data`.
  """
  use FretmonkWeb, :html

  import FretmonkWeb.ExerciseComponents, only: [category_badge: 1, confirm_dialog: 1]

  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.Category
  alias Fretmonk.Gallery.{Level, Topic}
  alias Fretmonk.Plans.Day
  alias FretmonkWeb.{Duration, ExerciseComponents}

  attr :q, :string, default: ""
  attr :level, :string, default: nil
  attr :topic, :string, default: nil
  attr :source, :string, default: nil

  @doc """
  The filter row (03 § 20): the search field, then the level and topic groups of toggle chips.
  Each chip is a radio inside a label, so the form's change event carries `q`, `level` and
  `topic` as before.
  """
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
      <div class="field gallery-search">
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
      <.chip_group
        id="gallery-source"
        name="source"
        legend={gettext("gallery.source.label")}
        value={@source}
        all_label={gettext("gallery.source.all")}
        segmented
        options={[
          {"team", gettext("gallery.source.team")},
          {"community", gettext("gallery.source.community")}
        ]}
      />
      <.chip_group
        id="gallery-level"
        name="level"
        legend={gettext("gallery.filter.level")}
        value={@level}
        options={Enum.map(Level.values(), &{&1, Level.label(&1)})}
      />
      <.chip_group
        id="gallery-topic"
        name="topic"
        legend={gettext("gallery.filter.topic")}
        value={@topic}
        options={Enum.map(Topic.values(), &{&1, Topic.label(&1)})}
      />
    </.form>
    """
  end

  attr :id, :string, required: true
  attr :name, :string, required: true
  attr :legend, :string, required: true
  attr :value, :string, default: nil
  attr :options, :list, required: true
  attr :all_label, :string, default: nil
  attr :segmented, :boolean, default: false, doc: "the rectangular segmented control (02 § 2.3)"

  # One group of single-choice toggle chips with "All" first (02 § 2.1), or the same radios in a
  # rectangular segmented control, the markup of the origin filter of Exercises.
  defp chip_group(%{segmented: true} = assigns) do
    ~H"""
    <fieldset class="gallery-chip-group">
      <legend class="field-label">{@legend}</legend>
      <div id={@id} class="segmented segmented-rect">
        <label class="segmented-option">
          <input type="radio" id={"#{@id}-all"} name={@name} value="" checked={is_nil(@value)} />
          {@all_label || gettext("gallery.filter.all")}
        </label>
        <label :for={{value, label} <- @options} class="segmented-option">
          <input
            type="radio"
            id={"#{@id}-#{value}"}
            name={@name}
            value={value}
            checked={@value == value}
          />
          {label}
        </label>
      </div>
    </fieldset>
    """
  end

  defp chip_group(assigns) do
    ~H"""
    <fieldset id={@id} class="gallery-chip-group">
      <legend class="field-label">{@legend}</legend>
      <div class="gallery-chips">
        <label class="chip">
          <input
            type="radio"
            id={"#{@id}-all"}
            name={@name}
            value=""
            checked={is_nil(@value)}
          />
          {@all_label || gettext("gallery.filter.all")}
        </label>
        <label :for={{value, label} <- @options} class="chip">
          <input
            type="radio"
            id={"#{@id}-#{value}"}
            name={@name}
            value={value}
            checked={@value == value}
          />
          {label}
        </label>
      </div>
    </fieldset>
    """
  end

  attr :id, :string, required: true
  attr :card, :map, required: true
  attr :href, :string, required: true

  @doc """
  One plan card (03 § 20): title, author, description, tags, and a footer with the load and the
  "View plan" link. Only the link is a target; the card itself is not.
  """
  def plan_card(assigns) do
    ~H"""
    <li id={@id} class="gallery-card">
      <h3 data-role="title" data-user-data class="gallery-card-title">{@card.title}</h3>
      <p data-role="author" class="gallery-card-author">
        {card_author(@card)}
        <span :if={Map.get(@card, :own?, false)} data-own class="tag">
          {gettext("gallery.tag.yours")}
        </span>
      </p>
      <p
        :if={String.trim(@card.description || "") != ""}
        data-role="description"
        data-user-data
        class="gallery-card-description"
      >
        {@card.description}
      </p>
      <.plan_tags level={@card.level} topics={@card.topics} />
      <div class="gallery-card-footer">
        <p data-role="totals" class="gallery-card-totals fm-numeral">
          {load(@card.study_days, @card.weekly_minutes)}
        </p>
        <.link
          id={"gallery-plan-link-#{@card.key || @card.id}"}
          navigate={@href}
          class="outline-button"
          aria-label={gettext("gallery.card.view_named", title: @card.title)}
        >
          {gettext("gallery.card.view")}
        </.link>
      </div>
    </li>
    """
  end

  # "by <name>" for a community plan, the team label for a ready-made one.
  defp card_author(%{kind: :community, author_name: name}),
    do: gettext("gallery.author.by", name: name)

  defp card_author(_card), do: gettext("gallery.author.team")

  attr :id, :string, default: nil
  attr :level, :string, required: true
  attr :topics, :list, required: true

  @doc "Level first, then topics, each an outline tag (02 § 8)."
  def plan_tags(assigns) do
    ~H"""
    <ul id={@id} data-role="topics" class="gallery-tags">
      <li data-role="level" class="tag">{Level.label(@level)}</li>
      <li :for={topic <- @topics} class="tag">{Topic.label(topic)}</li>
    </ul>
    """
  end

  @doc "A plan's load: \"5 days · 1h 40 a week\" (04 § 5.3)."
  def load(days, minutes) do
    ngettext("gallery.card.load.one", "gallery.card.load.other", days,
      count: days,
      duration: Duration.format_total(minutes)
    )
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

  attr :url, :string, required: true, doc: "the preferred address, computed by `PlanPages`"
  attr :title, :string, required: true, doc: "the plan title as written"

  @doc """
  The secondary "Share" action of a readable plan (spec 061, contracts/ui-share.md): the device's
  share menu when there is one, else the address in the clipboard, else a field to copy by hand.
  Entirely client-side: nothing is sent to the server or stored (FR-026).
  """
  def share_button(assigns) do
    ~H"""
    <div
      id="plan-share"
      class="gallery-share"
      phx-hook=".SharePlan"
      phx-update="ignore"
      data-url={@url}
      data-title={@title}
      data-copied={gettext("gallery.share.copied")}
    >
      <button type="button" id="plan-share-button" class="secondary-button gallery-share-button">
        <.icon name="hero-share" class="gallery-share-icon" />
        {gettext("gallery.share.label")}
      </button>
      <p id="plan-share-status" class="gallery-share-status" role="status" aria-live="polite"></p>
      <div id="plan-share-fallback" class="gallery-share-fallback" hidden>
        <label for="plan-share-url" class="field-label">{gettext("gallery.share.failed")}</label>
        <input id="plan-share-url" class="text-input" type="text" readonly value={@url} />
      </div>
    </div>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".SharePlan">
      export default {
        mounted() {
          this.timer = null
          this.button = this.el.querySelector("#plan-share-button")
          this.status = this.el.querySelector("#plan-share-status")
          this.fallback = this.el.querySelector("#plan-share-fallback")
          this.onClick = () => this.share()
          this.button.addEventListener("click", this.onClick)
        },
        destroyed() {
          clearTimeout(this.timer)
          this.button.removeEventListener("click", this.onClick)
        },
        async share() {
          const {url, title} = this.el.dataset
          const payload = {title, url}
          this.clearStatus()
          this.fallback.hidden = true

          if (navigator.share && navigator.canShare && navigator.canShare(payload)) {
            try {
              await navigator.share(payload)
              return
            } catch (error) {
              if (error && error.name === "AbortError") return
            }
          }
          await this.copy(url)
        },
        async copy(url) {
          try {
            await navigator.clipboard.writeText(url)
            this.status.textContent = this.el.dataset.copied
            clearTimeout(this.timer)
            this.timer = setTimeout(() => this.clearStatus(), 4000)
          } catch (_error) {
            this.clearStatus()
            this.fallback.hidden = false
            const field = this.fallback.querySelector("#plan-share-url")
            field.focus()
            field.select()
          }
        },
        clearStatus() {
          clearTimeout(this.timer)
          this.status.textContent = ""
        },
      }
    </script>
    """
  end

  attr :plan, :map, required: true
  attr :copy, :map, default: nil, doc: "the just-made copy (`id`, `name`), once there is one"
  attr :warn_again, :boolean, default: false, doc: "the user already has a copy of this plan"

  attr :copy_error, :any,
    default: nil,
    doc:
      "why the last copy was refused or did not complete: a text, or the `%{limit, count}` of the plan limit"

  attr :report, :atom,
    values: [:closed, :open, :sent],
    default: :closed,
    doc: "the report control state of a community plan"

  attr :report_form, :any, default: nil, doc: "the report form while the panel is open"
  attr :report_notice, :atom, default: nil, doc: "`:received` right after a report was sent"
  attr :report_error, :string, default: nil, doc: "why the last report was refused"
  attr :back_href, :string, required: true
  attr :open_href, :any, required: true, doc: "function from a template key to its exercise path"

  attr :share_url, :string,
    default: nil,
    doc: "the preferred address of the plan, for \"Share\" (061); `nil` = no Share button"

  attr :visitor?, :boolean,
    default: false,
    doc: "a reader with no account: no copy, activation or report controls (FR-005)"

  attr :sign_in_href, :string,
    default: nil,
    doc: "where a visitor's \"Copy to my account\" leads: sign-in, then back to this page"

  @doc """
  A whole plan, read-only (03 § 21): the page header with the back link, title, load, description,
  tags and the copy action; the week card; the plan's exercises and what the copy includes.
  """
  def week(assigns) do
    ~H"""
    <article id="gallery-plan" class="gallery-plan" aria-labelledby="gallery-plan-title">
      <.page_header id="gallery-plan-header">
        <:back>
          <.back_link id="gallery-back" navigate={@back_href}>{gettext("gallery.back")}</.back_link>
        </:back>
        <:title>
          <h1 id="gallery-plan-title" data-user-data class="gallery-plan-title">{@plan.title}</h1>
        </:title>
        <:subtitle>
          <p id="gallery-plan-totals" class="gallery-plan-meta fm-numeral">
            {gettext("gallery.plan.meta",
              author: card_author(@plan),
              load: load(@plan.totals.study_days, @plan.totals.week_minutes)
            )}
            <span :if={Map.get(@plan, :own?, false)} id="gallery-plan-own" class="tag">
              {gettext("gallery.tag.yours")}
            </span>
          </p>
          <p
            :if={String.trim(@plan.description) != ""}
            id="gallery-plan-description"
            data-user-data
            class="gallery-plan-description"
            phx-no-format
          >{@plan.description}</p>
          <.plan_tags id="gallery-plan-topics" level={@plan.level} topics={@plan.topics} />
        </:subtitle>
        <:aside>
          <div :if={@visitor?} class="gallery-copy">
            <a id="visitor-copy" class="primary-button gallery-copy-button" href={@sign_in_href}>
              {gettext("gallery.copy.button")}
            </a>
          </div>
          <.copy_control
            :if={!@visitor?}
            plan={@plan}
            copy={@copy}
            warn_again={@warn_again}
            copy_error={@copy_error}
          />
          <.report_control :if={!@visitor? and reportable?(@plan)} report={@report} />
          <a
            :if={@visitor? and reportable?(@plan)}
            id="visitor-report"
            class="outline-button report-button"
            href={@sign_in_href}
          >
            {gettext("report.action")}
          </a>
          <.share_button :if={@share_url} url={@share_url} title={@plan.title} />
        </:aside>
      </.page_header>

      <.report_panel
        :if={reportable?(@plan) and @report == :open and @report_form}
        form={@report_form}
        error={@report_error}
      />
      <.report_received :if={reportable?(@plan) and @report_notice == :received} />

      <.week_card plan={@plan} open_href={@open_href} />

      <div class="gallery-plan-columns">
        <.exercise_list plan={@plan} open_href={@open_href} />

        <aside
          id="gallery-included"
          class="card gallery-included"
          aria-labelledby="gallery-included-heading"
        >
          <h2 id="gallery-included-heading">{gettext("gallery.plan.included_title")}</h2>
          <ul class="gallery-included-list">
            <li>{gettext("gallery.plan.included_week")}</li>
            <li>{gettext("gallery.plan.included_exercises")}</li>
            <li>{gettext("gallery.plan.included_links")}</li>
          </ul>
          <p class="gallery-included-note">{gettext("gallery.plan.included_note")}</p>
        </aside>
      </div>
    </article>
    """
  end

  attr :plan, :map, required: true
  attr :open_href, :any, default: nil, doc: "template key to path; `nil` = no links"

  @doc "The week card of a plan, read-only (03 § 21); also the preview of a publication."
  def week_card(assigns) do
    ~H"""
    <section
      id="gallery-week-card"
      class="card gallery-week-card"
      aria-labelledby="gallery-week-heading"
    >
      <div class="card-header">
        <h2 id="gallery-week-heading">{gettext("gallery.plan.week_title")}</h2>
        <p class="card-description">{gettext("gallery.plan.week_note")}</p>
      </div>
      <div
        class="gallery-week-scroll"
        role="group"
        tabindex="0"
        aria-label={gettext("gallery.week.scroll_label")}
      >
        <ol id="gallery-week" class="plan-week gallery-week">
          <li
            :for={day <- Day.all()}
            id={"gallery-day-#{day}"}
            class="plan-day"
            aria-labelledby={"gallery-day-#{day}-heading"}
          >
            <% blocks = Enum.filter(@plan.blocks, &(&1.day == day)) %>
            <h3 id={"gallery-day-#{day}-heading"} class="plan-day-heading gallery-day-heading">
              <span class="plan-day-name">{Day.label(day)}</span>
              <span id={"gallery-day-#{day}-total"} class="plan-day-total fm-numeral">
                {if blocks == [],
                  do: gettext("gallery.plan.free"),
                  else: Duration.format_total(@plan.totals.days[day])}
              </span>
            </h3>
            <%= if blocks == [] do %>
              <p id={"gallery-day-#{day}-rest"} class="plan-rest-label">
                {gettext("gallery.plan.rest")}
              </p>
            <% else %>
              <ol class="plan-blocks">
                <li
                  :for={block <- blocks}
                  id={"gallery-block-#{day}-#{block.position}"}
                  class="plan-block"
                >
                  <.entry
                    id={"gallery-block-#{day}-#{block.position}-open"}
                    href={@open_href && @open_href.(block.template.key)}
                    class="plan-block-select gallery-block-link"
                  >
                    <span class="plan-block-category">
                      <span
                        class="category-marker"
                        aria-hidden="true"
                        style={"background: var(#{Category.css_token(block.template.category)})"}
                      ></span>
                      <span>{Category.label(block.template.category)}</span>
                    </span>
                    <span data-user-data class="plan-block-name gallery-block-name">
                      {block.template.name}
                    </span>
                    <span class="plan-block-meta fm-numeral">
                      {gettext("gallery.plan.block_meta",
                        duration: Duration.format_block(block.duration_minutes),
                        start: block.start_bpm,
                        target: block.target_bpm
                      )}
                    </span>
                  </.entry>
                </li>
              </ol>
            <% end %>
          </li>
        </ol>
      </div>
    </section>
    """
  end

  attr :plan, :map, required: true
  attr :open_href, :any, default: nil, doc: "template key to path; `nil` = no links"

  @doc "The plan's exercises with their material, read-only (03 § 21)."
  def exercise_list(assigns) do
    ~H"""
    <section
      id="gallery-exercises"
      class="card gallery-exercises"
      aria-labelledby="gallery-exercises-heading"
    >
      <h2 id="gallery-exercises-heading">{gettext("gallery.plan.exercises_title")}</h2>
      <ul class="gallery-exercise-list">
        <li
          :for={exercise <- @plan.exercises}
          id={"gallery-exercise-#{exercise.key}"}
          class="gallery-exercise-row"
        >
          <span
            class="category-marker"
            aria-hidden="true"
            style={"background: var(#{Category.css_token(exercise.category)})"}
          ></span>
          <div class="gallery-exercise-row-main">
            <.entry
              id={"gallery-exercise-#{exercise.key}-open"}
              href={@open_href && @open_href.(exercise.key)}
              data-user-data
              class="gallery-exercise-row-name"
            >
              {exercise.name}
            </.entry>
            <p class="gallery-exercise-row-meta">
              {exercise_meta(exercise)}
            </p>
          </div>
          <p class="gallery-exercise-row-material">
            {ExerciseComponents.material_text(exercise.material)}
          </p>
        </li>
      </ul>
    </section>
    """
  end

  # Only a community plan of another author offers the report control (FR-001).
  defp reportable?(plan),
    do: Map.get(plan, :kind) == :community and not Map.get(plan, :own?, false)

  attr :report, :atom, values: [:closed, :open, :sent], required: true

  defp report_control(%{report: :sent} = assigns) do
    ~H"""
    <span id="gallery-report-sent" class="tag report-sent-tag">{gettext("report.sent")}</span>
    """
  end

  defp report_control(assigns) do
    ~H"""
    <button
      id="gallery-report-button"
      type="button"
      class="outline-button report-button"
      aria-expanded={to_string(@report == :open)}
      aria-controls="report-panel"
      phx-click="open_report"
    >
      {gettext("report.action")}
    </button>
    """
  end

  attr :form, :any, required: true
  attr :error, :string, default: nil

  defp report_panel(assigns) do
    max = Fretmonk.Reports.ReportForm.comment_max()
    comment = assigns.form[:comment].value || ""
    left = max - String.length(to_string(comment))

    assigns =
      assign(assigns,
        reasons: Fretmonk.Reports.Report.reasons(),
        selected: to_string(assigns.form[:reason].value),
        left: left,
        reason_error: List.first(assigns.form[:reason].errors),
        comment_error: List.first(assigns.form[:comment].errors),
        max: max
      )

    ~H"""
    <section id="report-panel" class="card report-panel" aria-labelledby="report-panel-heading">
      <h2 id="report-panel-heading" tabindex="-1" phx-mounted={JS.focus()}>
        {gettext("report.panel.title")}
      </h2>
      <p class="report-panel-intro">{gettext("report.panel.intro")}</p>

      <.form
        for={@form}
        id="report-form"
        phx-change="validate_report"
        phx-submit="send_report"
        class="report-form exercise-form"
      >
        <fieldset
          id="report-reason"
          class="field gallery-chip-group"
          aria-describedby={@reason_error && "report-reason-error"}
        >
          <legend class="field-label">{gettext("report.reason.legend")}</legend>
          <div class="gallery-chips">
            <label :for={reason <- @reasons} class="chip">
              <input
                type="radio"
                id={"report-reason-#{reason}"}
                name={@form[:reason].name}
                value={reason}
                checked={@selected == to_string(reason)}
              />
              {reason_label(reason)}
            </label>
          </div>
          <p :if={@reason_error} id="report-reason-error" role="alert" class="field-error">
            {error_text(@reason_error, @max)}
          </p>
        </fieldset>

        <div class="field">
          <label for="report-comment" class="field-label">{gettext("report.comment.label")}</label>
          <textarea
            id="report-comment"
            name={@form[:comment].name}
            rows="3"
            aria-invalid={@comment_error && "true"}
            aria-describedby={
              if(@comment_error,
                do: "report-comment-error report-comment-remaining",
                else: "report-comment-remaining"
              )
            }
            data-user-data
          >{Phoenix.HTML.Form.normalize_value("textarea", @form[:comment].value)}</textarea>
          <p
            id="report-comment-remaining"
            class={["report-comment-remaining", @left < 0 && "report-comment-over"]}
            aria-live="polite"
          >
            {remaining_text(@left)}
          </p>
          <p :if={@comment_error} id="report-comment-error" class="field-error">
            {error_text(@comment_error, @max)}
          </p>
        </div>

        <p :if={@error} id="report-form-error" role="alert" class="field-error">{@error}</p>

        <div class="report-actions">
          <button
            id="report-cancel"
            type="button"
            class="outline-button"
            phx-click={JS.push("cancel_report") |> JS.focus(to: "#gallery-report-button")}
          >
            {gettext("report.cancel")}
          </button>
          <button
            id="report-send"
            type="submit"
            class="secondary-button"
            phx-disable-with={gettext("report.send")}
          >
            {gettext("report.send")}
          </button>
        </div>
      </.form>
    </section>
    """
  end

  defp report_received(assigns) do
    ~H"""
    <div
      id="report-received"
      class="notice notice-neutral report-received"
      role="status"
      tabindex="-1"
      phx-mounted={JS.focus()}
    >
      <p class="notice-body">
        <span class="notice-title">{gettext("report.received.title")}</span>
        <br />
        {gettext("report.received.body")}
      </p>
    </div>
    """
  end

  defp reason_label(:inappropriate_content), do: gettext("report.reason.inappropriate_content")
  defp reason_label(:copyright), do: gettext("report.reason.copyright")

  defp reason_label(:broken_or_malicious_link),
    do: gettext("report.reason.broken_or_malicious_link")

  defp reason_label(:other), do: gettext("report.reason.other")

  defp error_text({"report.error.reason_required", _}, _max),
    do: gettext("report.error.reason_required")

  defp error_text({"report.error.comment_too_long", _}, max),
    do: gettext("report.error.comment_too_long", max: max)

  defp error_text({message, _}, _max), do: message

  defp remaining_text(left) when left >= 0,
    do: ngettext("report.comment.remaining", "report.comment.remaining.other", left, count: left)

  defp remaining_text(left),
    do: ngettext("report.comment.over", "report.comment.over.other", abs(left), count: abs(left))

  attr :id, :string, required: true
  attr :href, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  # A link to the item, or the same content as plain text when there is nowhere to go.
  defp entry(%{href: nil} = assigns) do
    ~H"""
    <span id={@id} class={@class} {@rest}>{render_slot(@inner_block)}</span>
    """
  end

  defp entry(assigns) do
    ~H"""
    <.link id={@id} navigate={@href} class={@class} {@rest}>{render_slot(@inner_block)}</.link>
    """
  end

  defp instructions_text(text) do
    if String.trim(text || "") == "",
      do: gettext("exercise.template.no_instructions"),
      else: String.trim(text)
  end

  # "Category · first line of the instructions", or the category alone.
  defp exercise_meta(exercise) do
    case first_line(exercise.instructions) do
      "" ->
        Category.label(exercise.category)

      line ->
        gettext("gallery.plan.exercise_meta",
          category: Category.label(exercise.category),
          line: line
        )
    end
  end

  defp first_line(nil), do: ""

  defp first_line(text) do
    text |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.find("", &(&1 != ""))
  end

  attr :plan, :map, required: true
  attr :copy, :map, default: nil
  attr :warn_again, :boolean, default: false
  attr :copy_error, :any, default: nil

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
        <p :if={is_binary(@copy_error)} id="gallery-copy-error" role="alert">{@copy_error}</p>
        <.limit_notice
          :if={is_map(@copy_error)}
          id="plans-limit-notice"
          kind={:plans}
          limit={@copy_error.limit}
          count={@copy_error.count}
        />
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
          {gettext("plan.copy.activate")}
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

  @doc """
  One block's exercise, read-only: no clips, no customize, no editing (§ 4). Composition
  recorded in `06-screens.md`: page header with the back link to the plan, a summary card with
  an inline definition list, and an instructions card.
  """
  def exercise_view(assigns) do
    assigns = assign(assigns, :payloads, Exercises.material_payloads(assigns.view.template))

    ~H"""
    <article id="gallery-exercise" class="gallery-exercise" aria-labelledby="gallery-exercise-name">
      <.page_header id="gallery-exercise-header">
        <:back>
          <.back_link id="gallery-exercise-back" navigate={@back_href}>
            {gettext("gallery.exercise.back")}
          </.back_link>
        </:back>
        <:title>
          <h1 id="gallery-exercise-name" data-user-data>{@view.template.name}</h1>
        </:title>
        <:subtitle>
          <p id="gallery-exercise-plan" data-user-data>
            {gettext("gallery.exercise.in_plan", title: @view.plan.title)}
          </p>
        </:subtitle>
      </.page_header>

      <div class="gallery-exercise-columns">
        <section
          id="gallery-exercise-summary"
          class="card"
          aria-labelledby="gallery-exercise-summary-heading"
        >
          <h2 id="gallery-exercise-summary-heading">{gettext("gallery.exercise.summary")}</h2>
          <dl class="definition-list">
            <div>
              <dt>{gettext("gallery.exercise.category")}</dt>
              <dd id="gallery-exercise-category">
                <.category_badge category={@view.template.category} />
              </dd>
            </div>
            <div>
              <dt>{gettext("gallery.exercise.duration")}</dt>
              <dd id="gallery-exercise-duration" class="fm-numeral">
                {Duration.format_block(@view.template.default_duration_minutes)}
              </dd>
            </div>
            <div>
              <dt>{gettext("gallery.exercise.tempo")}</dt>
              <dd id="gallery-exercise-tempos" class="fm-numeral">
                {gettext("exercise.tempo_range",
                  start: @view.template.default_start_bpm,
                  target: @view.template.default_target_bpm
                )}
              </dd>
            </div>
            <div>
              <dt>{gettext("gallery.exercise.material")}</dt>
              <dd id="gallery-exercise-material">
                {ExerciseComponents.material_text(@view.template.material)}
              </dd>
            </div>
          </dl>
        </section>

        <section
          id="gallery-exercise-instructions-card"
          class="card"
          aria-labelledby="gallery-exercise-instructions-heading"
        >
          <h2 id="gallery-exercise-instructions-heading">
            {gettext("exercise.template.instructions_heading")}
          </h2>
          <div
            id="gallery-exercise-instructions"
            data-user-data
            aria-labelledby="gallery-exercise-instructions-heading"
            phx-no-format
          >{instructions_text(@view.template.instructions)}</div>
        </section>
      </div>

      <ExerciseComponents.material_view
        clips={@view.template.clips}
        audio_items={@view.template.audio_items}
        tablatures={@payloads.tablatures}
        tuning={to_string(@view.template.tuning)}
        chords={@payloads.chords}
        chord_label_mode={@payloads.chord_label_mode}
        fretboard={@payloads.fretboard}
      />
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

  attr :sign_in_href, :string, required: true

  @doc """
  What a visitor sees on the address of a publication its author shares with signed-in users
  only (spec 059, FR-017). It receives no plan data on purpose: nothing about the plan can reach
  the page.
  """
  def sign_in_required(assigns) do
    ~H"""
    <section id="plan-sign-in-required" role="status" class="gallery-panel">
      <h1>{gettext("gallery.sign_in_required.heading")}</h1>
      <p>{gettext("gallery.sign_in_required.body")}</p>
      <a id="plan-sign-in-required-action" href={@sign_in_href} class="primary-button action-link">
        {gettext("gallery.sign_in_required.action")}
      </a>
    </section>
    """
  end

  @doc """
  What a client address that opened too many plan pages sees, as a page and inside the
  LiveView (spec 059, FR-023). It holds nothing of any plan.
  """
  def rate_limited(assigns) do
    ~H"""
    <section id="plan-rate-limited" role="status" class="gallery-panel">
      <h1>{gettext("gallery.rate_limited.heading")}</h1>
      <p>{gettext("gallery.rate_limited.body")}</p>
    </section>
    """
  end
end
