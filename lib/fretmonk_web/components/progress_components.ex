defmodule FretmonkWeb.ProgressComponents do
  @moduledoc """
  Building blocks of the weekly progress screen (contracts/ui-progress-screen.md § 2): the
  stat tile, the seven-day chart and the per-exercise tempo row. Exercise names are user
  content and are only ever rendered through HEEx escaping.
  """
  use FretmonkWeb, :html

  import FretmonkWeb.LimitComponents, only: [limit_notice: 1]

  alias Fretmonk.Plans.Day
  alias FretmonkWeb.WeekLabel

  attr :week, :map, required: true, doc: "the shown `Progress.week()`"
  attr :earliest_monday, :any, required: true
  attr :requested_monday, :any, required: true

  @doc "The week bar: previous and next buttons around the date-range label (live region)."
  def week_nav(assigns) do
    ~H"""
    <nav id="progress-week-nav" class="progress-week-nav" aria-label={gettext("progress.week.nav")}>
      <button
        id="progress-week-previous"
        type="button"
        class="icon-button-circular-outline"
        phx-click="previous_week"
        aria-label={gettext("progress.week.previous")}
        aria-disabled={if(Date.compare(@requested_monday, @earliest_monday) != :gt, do: "true")}
      >
        <.icon name="hero-chevron-left" />
      </button>
      <p id="progress-week-label" class="progress-week-label" aria-live="polite" aria-atomic="true">
        <span aria-hidden="true">{WeekLabel.visible(@week.monday, @week.today)}</span>
        <span class="progress-sr-only">{WeekLabel.accessible(@week.monday, @week.today)}</span>
      </p>
      <button
        id="progress-week-next"
        type="button"
        class="icon-button-circular-outline"
        phx-click="next_week"
        aria-label={gettext("progress.week.next")}
        aria-disabled={if(@week.current?, do: "true")}
      >
        <.icon name="hero-chevron-right" />
      </button>
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :limit, :integer, required: true, doc: "the weeks of history, from `Fretmonk.Entitlements`"

  @doc """
  The state of a week older than the Free history window (feature 068): the limit notice stands
  in place of the week's numbers (the "absent" stat state), and the week is never queried.
  """
  def history_limited(assigns) do
    ~H"""
    <div id={"#{@id}-week"} class="progress-week-limited">
      <.limit_notice id={@id} kind={:history} limit={@limit} />
    </div>
    """
  end

  attr :streak, :any,
    required: true,
    doc: "the `Progress.streak/2` view model, or `:failed` when it could not be loaded"

  @doc """
  The week streak block (contracts/ui-streak.md § 1). It describes the current week and the
  account's run, never the browsed week. Practiced days are a check, today a ring with its label,
  other days a small dot; no state relies on color alone and none is a "missed" state.
  """
  def week_streak(%{streak: :failed} = assigns) do
    ~H"""
    <section
      id="progress-streak"
      class="week-streak week-streak-card progress-streak"
      data-state="failed"
      aria-labelledby="progress-streak-heading"
    >
      <h2 id="progress-streak-heading" class="week-streak-heading">
        {gettext("progress.streak.heading")}
      </h2>
      <p id="progress-streak-failed" class="week-streak-saved">
        {gettext("progress.streak.failed")}
      </p>
    </section>
    """
  end

  def week_streak(assigns) do
    ~H"""
    <section
      id="progress-streak"
      class="week-streak week-streak-card progress-streak"
      data-state={@streak.state}
      aria-labelledby="progress-streak-heading"
    >
      <h2 id="progress-streak-heading" class="week-streak-heading">
        {gettext("progress.streak.heading")}
      </h2>

      <p :if={@streak.state == :none} id="progress-streak-invite" class="week-streak-saved">
        {gettext("progress.streak.invite")}
      </p>

      <div
        :if={@streak.state in [:running, :pending]}
        id="progress-streak-current"
        class="week-streak-stat week-streak-current"
        tabindex="0"
      >
        <p class="week-streak-label">{gettext("progress.streak.current.label")}</p>
        <p class="week-streak-value">
          {ngettext(
            "progress.streak.current",
            "progress.streak.current.other",
            @streak.current,
            count: @streak.current
          )}
        </p>
        <p :if={@streak.state == :pending} id="progress-streak-keep" class="week-streak-note">
          {gettext("progress.streak.keep")}
        </p>
      </div>

      <p :if={@streak.state == :ended} id="progress-streak-ended" class="week-streak-ended">
        {ngettext(
          "progress.streak.ended",
          "progress.streak.ended.other",
          @streak.last_run,
          count: @streak.last_run
        )}
      </p>

      <div
        :if={@streak.state != :none}
        id="progress-streak-longest"
        class="week-streak-stat week-streak-longest"
        tabindex="0"
      >
        <p class="week-streak-label">{gettext("progress.streak.longest.label")}</p>
        <p class="week-streak-value">
          {ngettext(
            "progress.streak.longest",
            "progress.streak.longest.other",
            @streak.longest,
            count: @streak.longest
          )}
        </p>
      </div>

      <ol
        :if={@streak.state != :none}
        id="progress-streak-days"
        class="week-streak-days"
        aria-label={gettext("progress.streak.days")}
        tabindex="0"
      >
        <li
          :for={day <- @streak.days}
          id={"progress-streak-day-#{day.weekday}"}
          class="week-streak-day"
          data-practiced={to_string(day.practiced?)}
          data-today={to_string(day.today?)}
        >
          <span class="week-streak-mark" aria-hidden="true">{if day.practiced?, do: "✓"}</span>
          <span class="week-streak-day-label" aria-hidden="true">
            {if day.today?,
              do: String.capitalize(gettext("progress.streak.day.today")),
              else: weekday_short(day.weekday)}
          </span>
          <span class="progress-sr-only">{streak_day_text(day)}</span>
        </li>
      </ol>
    </section>
    """
  end

  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :value, :integer, required: true
  attr :note, :string, required: true

  @doc "One weekly total: label, big value and a short note."
  def stat_tile(assigns) do
    ~H"""
    <div id={@id} class="progress-stat">
      <p class="progress-stat-label">{@label}</p>
      <p id={"#{@id}-value"} class="progress-stat-value">{@value}</p>
      <p class="progress-stat-note">{@note}</p>
    </div>
    """
  end

  attr :days, :list, required: true, doc: "the seven day maps of `Progress.week_summary/2`"
  attr :today_weekday, :integer, default: nil, doc: "nil on past weeks"

  @doc """
  The seven-day bar chart. Each day is a keyboard focus stop whose accessible name carries its
  minutes; hovering or focusing it shows the same text. Today is marked in text, not color alone.
  """
  def day_chart(assigns) do
    ~H"""
    <div
      id="progress-chart"
      class="progress-chart"
      role="list"
      aria-label={gettext("progress.chart.title")}
    >
      <div
        :for={day <- @days}
        id={"progress-day-#{day.weekday}"}
        class="progress-day"
        role="listitem"
        tabindex="0"
        aria-label={day_text(day)}
        data-today={day.today? && "true"}
      >
        <span class="progress-day-tooltip" aria-hidden="true">{day_text(day)}</span>
        <span class="progress-chart-baseline" aria-hidden="true">
          <span class="progress-day-value">
            {if day.show_value?, do: day.minutes}
          </span>
          <span
            class="progress-day-bar"
            style={"block-size: calc(var(--progress-chart-height) * #{day.bar_height} / 140)"}
          ></span>
        </span>
        <span class="progress-day-label" aria-hidden="true">{weekday_short(day.weekday)}</span>
      </div>
    </div>
    <p id="progress-chart-alt" class="progress-sr-only">
      {gettext("progress.chart.alt", values: Enum.map_join(@days, ", ", &day_text/1))}
    </p>
    <p id="progress-today-caption" class="progress-today-caption">
      <%= if @today_weekday do %>
        {gettext("progress.chart.today", weekday: weekday_in_sentence(@today_weekday))}
      <% else %>
        {gettext("progress.chart.hint")}
      <% end %>
    </p>
    """
  end

  attr :id, :string, required: true, doc: "the stream DOM id of the row"
  attr :row, :map, required: true, doc: "a row of `Progress.exercise_rows/1`"

  @doc """
  One exercise: headline, accessible progress bar and a note sentence. Deleted exercises keep
  their history but have no target, so they show no bar and carry a text mark.
  """
  def tempo_row(assigns) do
    ~H"""
    <li
      id={@id}
      class="progress-row"
      data-deleted={@row.deleted? && "true"}
      data-regressed={regressed?(@row) && "true"}
    >
      <div class="progress-row-head">
        <p class="progress-row-name">
          {@row.name}
          <span :if={@row.deleted?} id={"#{@id}-deleted"} class="progress-row-deleted">
            {gettext("progress.row.deleted")}
          </span>
        </p>
        <p class="progress-row-headline">
          <span class="progress-row-latest">{latest(@row)}</span>
          <span :if={!@row.deleted?} class="progress-row-target">
            {gettext("progress.row.of_target", target: @row.target)}
          </span>
        </p>
      </div>
      <div
        :if={!@row.deleted?}
        id={"#{@id}-bar"}
        class="progress-row-bar"
        role="progressbar"
        aria-valuemin="0"
        aria-valuemax="100"
        aria-valuenow={@row.fill}
        aria-label={bar_label(@row)}
      >
        <span class="progress-bar-fill" style={"inline-size: #{@row.fill}%"}></span>
      </div>
      <p id={"#{@id}-note"} class="progress-row-note">{note(@row)}</p>
    </li>
    """
  end

  defp regressed?(%{deleted?: true}), do: false
  defp regressed?(row), do: row.last < row.first

  defp latest(%{deleted?: true} = row),
    do: gettext("progress.row.headline_deleted", last: row.last)

  defp latest(row), do: gettext("progress.row.latest", last: row.last)

  defp bar_label(%{reached?: true} = row) do
    gettext("progress.row.bar_label_reached",
      name: row.name,
      last: row.last,
      first: row.first,
      target: row.target
    )
  end

  defp bar_label(row) do
    gettext("progress.row.bar_label_to_go",
      name: row.name,
      last: row.last,
      first: row.first,
      target: row.target,
      remaining: row.remaining
    )
  end

  defp note(%{deleted?: true} = row) do
    ngettext(
      "progress.row.note_deleted.one",
      "progress.row.note_deleted.other",
      row.entries,
      first: row.first,
      count: row.entries
    )
  end

  defp note(%{reached?: true} = row) do
    ngettext(
      "progress.row.note_reached.one",
      "progress.row.note_reached.other",
      row.entries,
      first: row.first,
      count: row.entries
    )
  end

  defp note(row) do
    ngettext(
      "progress.row.note_to_go.one",
      "progress.row.note_to_go.other",
      row.entries,
      first: row.first,
      count: row.entries,
      remaining: row.remaining
    )
  end

  defp day_text(day),
    do: gettext("progress.chart.day", day: Day.label(day.weekday), minutes: day.minutes)

  defp streak_day_text(day) do
    name = Day.label(day.weekday)

    case {day.today?, day.practiced?} do
      {true, true} -> "#{name}, #{gettext("progress.streak.day.today_practiced")}"
      {true, false} -> "#{name}, #{gettext("progress.streak.day.today")}"
      {false, true} -> "#{name}, #{gettext("progress.streak.day.practiced")}"
      {false, false} -> name
    end
  end

  defp weekday_in_sentence(1), do: gettext("progress.weekday.in_sentence.1")
  defp weekday_in_sentence(2), do: gettext("progress.weekday.in_sentence.2")
  defp weekday_in_sentence(3), do: gettext("progress.weekday.in_sentence.3")
  defp weekday_in_sentence(4), do: gettext("progress.weekday.in_sentence.4")
  defp weekday_in_sentence(5), do: gettext("progress.weekday.in_sentence.5")
  defp weekday_in_sentence(6), do: gettext("progress.weekday.in_sentence.6")
  defp weekday_in_sentence(7), do: gettext("progress.weekday.in_sentence.7")

  defp weekday_short(1), do: gettext("progress.weekday.short.1")
  defp weekday_short(2), do: gettext("progress.weekday.short.2")
  defp weekday_short(3), do: gettext("progress.weekday.short.3")
  defp weekday_short(4), do: gettext("progress.weekday.short.4")
  defp weekday_short(5), do: gettext("progress.weekday.short.5")
  defp weekday_short(6), do: gettext("progress.weekday.short.6")
  defp weekday_short(7), do: gettext("progress.weekday.short.7")
end
