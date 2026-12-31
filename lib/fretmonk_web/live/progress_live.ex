defmodule FretmonkWeb.ProgressLive do
  @moduledoc """
  The weekly progress screen (contracts/ui-progress-screen.md).

  The dead render shows the header, the "Practice today" link and a loading placeholder, with
  no numbers. The device time zone and date arrive as connect params, so the week is only
  resolved on the connected mount.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ProgressComponents
  import FretmonkWeb.StateComponents, only: [load_failed: 1]

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics
  alias Fretmonk.Progress

  @impl true
  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        page_title: gettext("page_title.progress"),
        base_week: nil,
        week: nil,
        summary: nil,
        earliest_monday: nil,
        history_floor: nil,
        history_weeks: nil,
        history_limited?: false,
        requested_monday: nil,
        has_data?: false,
        rows?: false,
        rows_loaded?: false,
        load_failed?: false,
        streak: nil,
        older_history_recorded_on: nil
      )
      |> stream_configure(:rows, dom_id: &"progress-row-#{&1.key}")
      |> stream(:rows, [])

    {:ok, socket}
  end

  # The device zone and date arrive as connect params, so nothing is resolved on the dead render.
  @impl true
  def handle_params(params, _uri, socket) do
    if connected?(socket) do
      {:noreply, socket |> ensure_base() |> select_week(params["week"])}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("previous_week", _params, socket) do
    {:noreply, step_week(socket, -7)}
  end

  def handle_event("next_week", _params, socket) do
    {:noreply, step_week(socket, 7)}
  end

  defp ensure_base(%{assigns: %{base_week: %{}}} = socket), do: socket

  defp ensure_base(socket) do
    scope = socket.assigns.current_scope
    params = get_connect_params(socket) || %{}
    base = Progress.resolve_week(scope, params["time_zone"], params["today"])

    socket = load_streak(socket, scope, base)

    try do
      has_data? = Progress.has_data?(scope)
      earliest = if has_data?, do: Progress.earliest_monday(scope, base), else: base.monday
      floor = Progress.history_floor(scope, base)

      assign(socket,
        base_week: base,
        has_data?: has_data?,
        history_floor: floor,
        history_weeks: Entitlements.limit(scope, :history_weeks),
        earliest_monday: navigable_earliest(earliest, floor),
        requested_monday: base.monday
      )
    rescue
      _error in [DBConnection.ConnectionError, Postgrex.Error] ->
        assign(socket,
          base_week: base,
          has_data?: true,
          earliest_monday: base.monday,
          requested_monday: base.monday
        )
    end
  end

  # The previous-week control reaches one week past the history floor, so the user finds the
  # notice by stepping, and no further (feature 068, R-09).
  defp navigable_earliest(earliest, nil), do: earliest
  defp navigable_earliest(earliest, floor), do: Enum.max([earliest, Date.add(floor, -7)], Date)

  # The streak describes the current week and the whole history, so it is loaded once per mount
  # and never by week navigation. Its failure is its own: the rest of the screen still renders.
  defp load_streak(socket, scope, base) do
    FaultInjection.maybe_fail!({:load, "progress_streak"}, scope.user.id)
    assign(socket, streak: Progress.streak(scope, base))
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      assign(socket, streak: :failed)
  end

  # Users with no data ever see the sample week; `?week=` is ignored and the address is kept.
  defp select_week(%{assigns: %{has_data?: false, base_week: base}} = socket, _param) do
    load(socket, base)
  end

  defp select_week(socket, param) do
    %{base_week: base, earliest_monday: earliest, history_floor: floor} = socket.assigns
    {monday, canonical?, visibility} = Progress.normalize_week(param, base, earliest, floor)

    cond do
      not canonical? ->
        push_patch(socket, to: week_path(base, monday), replace: true)

      visibility == :beyond_limit ->
        socket
        |> assign(requested_monday: monday)
        |> load_beyond_limit(Progress.week_for(base, monday))

      true ->
        socket
        |> assign(requested_monday: monday)
        |> load(Progress.week_for(base, monday))
    end
  end

  defp step_week(%{assigns: %{base_week: nil}} = socket, _days), do: socket
  defp step_week(%{assigns: %{has_data?: false}} = socket, _days), do: socket

  defp step_week(socket, days) do
    %{base_week: base, earliest_monday: earliest, requested_monday: current} = socket.assigns
    target = Date.add(current, days)

    if Date.compare(target, earliest) != :lt and Date.compare(target, base.monday) != :gt do
      socket
      |> assign(requested_monday: target)
      |> push_patch(to: week_path(base, target))
    else
      socket
    end
  end

  defp retry_path(nil, _monday), do: ~p"/progress"
  defp retry_path(base, monday), do: week_path(base, monday)

  defp week_path(base, monday) do
    if monday == base.monday,
      do: ~p"/progress",
      else: ~p"/progress?#{[week: Date.to_iso8601(monday)]}"
  end

  # A database error shows the failed state with a retry link instead of crashing the screen.
  defp load(socket, week) do
    scope = socket.assigns.current_scope
    FaultInjection.maybe_fail!({:load, "progress"}, scope.user.id)
    summary = Progress.week_summary(scope, week)

    socket
    |> assign(week: week, summary: summary, history_limited?: false, load_failed?: false)
    |> load_rows(scope, summary.mode)
    |> record_older_history(week)
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      assign(socket, week: week, summary: nil, history_limited?: false, load_failed?: true)
  end

  # A week older than the history floor is never queried: the week keeps its title and the
  # notice replaces its numbers. The all-time tempo rows stay (feature 068, FR-003).
  defp load_beyond_limit(socket, week) do
    scope = socket.assigns.current_scope

    socket
    |> assign(week: week, summary: nil, history_limited?: true, load_failed?: false)
    |> load_rows(scope, :real)
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      assign(socket, week: week, summary: nil, history_limited?: false, load_failed?: true)
  end

  # Viewing a week on or before the current Monday - 28 days is the `older_history` feature
  # (feature 058). One job per day per LiveView; the write never delays or changes the screen.
  defp record_older_history(socket, week) do
    %{base_week: base, older_history_recorded_on: recorded_on} = socket.assigns

    if Date.compare(week.monday, Date.add(base.monday, -28)) != :gt and recorded_on != base.today do
      :ok =
        Metrics.record_feature_use_later(
          socket.assigns.current_scope.user.id,
          :older_history,
          base.today
        )

      assign(socket, older_history_recorded_on: base.today)
    else
      socket
    end
  end

  # The exercise rows are all-time, so they are streamed once per mount (R-09); week changes
  # reload only the summary.
  defp load_rows(%{assigns: %{rows_loaded?: true}} = socket, _scope, _mode), do: socket

  defp load_rows(socket, scope, mode) do
    rows =
      case mode do
        :sample -> Progress.sample_rows()
        :real -> Progress.exercise_rows(scope)
      end

    socket
    |> assign(rows_loaded?: true, rows?: rows != [])
    |> stream(:rows, rows, reset: true)
  end

  defp stat_note(:real, :minutes, _current?), do: gettext("progress.stat.minutes.note")
  defp stat_note(:real, :sessions, true), do: gettext("progress.stat.sessions.note")
  defp stat_note(:real, :sessions, false), do: gettext("progress.stat.sessions.note_past")
  defp stat_note(:real, :tempos, true), do: gettext("progress.stat.tempos.note")
  defp stat_note(:real, :tempos, false), do: gettext("progress.stat.tempos.note_past")
  defp stat_note(:sample, :minutes, _), do: gettext("progress.stat.minutes.note_sample")
  defp stat_note(:sample, :sessions, _), do: gettext("progress.stat.sessions.note_sample")
  defp stat_note(:sample, :tempos, _), do: gettext("progress.stat.tempos.note_sample")

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.page_header id="progress-page-header">
        <:title>
          <h1 id="progress-heading">{gettext("menu.progress")}</h1>
        </:title>
        <:subtitle>
          <p id="progress-intro">{gettext("progress.intro")}</p>
        </:subtitle>
        <:aside :if={!@load_failed?}>
          <.link
            id="progress-practice-today"
            navigate={~p"/practice"}
            class="primary-button action-link"
          >
            <.icon name="hero-play-solid" />
            {gettext("progress.practice_today")}
          </.link>
        </:aside>
      </.page_header>

      <.load_failed
        :if={@load_failed?}
        screen="progress"
        title={gettext("progress.load_failed")}
        navigate={retry_path(@base_week, @requested_monday)}
      />

      <p :if={is_nil(@week)} id="progress-loading" class="progress-loading" aria-busy="true">
        {gettext("progress.loading")}
      </p>

      <.week_streak :if={@streak} streak={@streak} />

      <p
        :if={@summary && @summary.mode == :sample}
        id="progress-sample-tag"
        class="progress-sample-tag"
      >
        {gettext("progress.sample_tag")}
      </p>

      <.week_nav
        :if={@week && @has_data?}
        week={@week}
        earliest_monday={@earliest_monday}
        requested_monday={@requested_monday}
      />

      <.history_limited
        :if={@history_limited?}
        id="progress-history-limit"
        limit={@history_weeks}
      />

      <p
        :if={@summary && @summary.mode == :real && @summary.empty?}
        id="progress-week-empty"
        class="progress-week-empty"
      >
        {if @summary.current?,
          do: gettext("progress.empty.current"),
          else: gettext("progress.empty.past")}
      </p>

      <div :if={@summary} id="progress-stats" class="progress-stats">
        <.stat_tile
          id="progress-stat-minutes"
          label={
            if @summary.current?,
              do: gettext("progress.stat.minutes.label"),
              else: gettext("progress.stat.minutes.label_past")
          }
          value={@summary.minutes}
          note={stat_note(@summary.mode, :minutes, @summary.current?)}
        />
        <.stat_tile
          id="progress-stat-sessions"
          label={gettext("progress.stat.sessions.label")}
          value={@summary.sessions}
          note={stat_note(@summary.mode, :sessions, @summary.current?)}
        />
        <.stat_tile
          id="progress-stat-tempos"
          label={gettext("progress.stat.tempos.label")}
          value={@summary.tempos}
          note={stat_note(@summary.mode, :tempos, @summary.current?)}
        />
      </div>

      <div :if={@summary || @history_limited?} class="progress-sections">
        <section
          :if={@summary}
          id="progress-week"
          class="progress-week"
          aria-labelledby="progress-week-heading"
        >
          <h2 id="progress-week-heading">{gettext("progress.chart.title")}</h2>
          <p id="progress-chart-subtitle" class="progress-section-subtitle">
            {if @summary.current?,
              do: gettext("progress.chart.subtitle"),
              else: gettext("progress.chart.subtitle_past")}
          </p>
          <.day_chart days={@summary.days} today_weekday={@summary.today_weekday} />
        </section>

        <section
          id="progress-exercises"
          class="progress-exercises"
          aria-labelledby="progress-exercises-heading"
        >
          <h2 id="progress-exercises-heading">{gettext("progress.tempo.title")}</h2>
          <p class="progress-section-subtitle">{gettext("progress.tempo.subtitle")}</p>
          <ul id="progress-rows" class="progress-rows" phx-update="stream">
            <.tempo_row :for={{id, row} <- @streams.rows} id={id} row={row} />
          </ul>
          <p :if={!@rows?} id="progress-no-tempos" class="progress-no-tempos">
            {gettext("progress.no_tempos")}
          </p>
        </section>
      </div>
    </Layouts.frame>
    """
  end
end
