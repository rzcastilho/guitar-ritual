defmodule FretmonkWeb.ProgressLive do
  @moduledoc """
  The weekly progress screen (contracts/ui-progress-screen.md).

  The dead render shows the header, the "Practice today" link and a loading placeholder, with
  no numbers. The device time zone and date arrive as connect params, so the week is only
  resolved on the connected mount.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ProgressComponents

  alias Fretmonk.Progress

  @impl true
  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        page_title: gettext("page_title.progress"),
        week: nil,
        summary: nil,
        rows?: false,
        load_failed?: false
      )
      |> stream_configure(:rows, dom_id: &"progress-row-#{&1.key}")
      |> stream(:rows, [])

    socket =
      if connected?(socket) do
        params = get_connect_params(socket) || %{}

        week =
          Progress.resolve_week(
            socket.assigns.current_scope,
            params["time_zone"],
            params["today"]
          )

        load(socket, week)
      else
        socket
      end

    {:ok, socket}
  end

  # A database error shows the failed state with a retry link instead of crashing the screen.
  defp load(socket, week) do
    scope = socket.assigns.current_scope
    summary = Progress.week_summary(scope, week)

    rows =
      case summary.mode do
        :sample -> Progress.sample_rows()
        :real -> Progress.exercise_rows(scope)
      end

    socket
    |> assign(week: week, summary: summary, rows?: rows != [])
    |> stream(:rows, rows, reset: true)
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      assign(socket, week: week, load_failed?: true)
  end

  defp stat_note(:real, :minutes), do: gettext("progress.stat.minutes.note")
  defp stat_note(:real, :sessions), do: gettext("progress.stat.sessions.note")
  defp stat_note(:real, :tempos), do: gettext("progress.stat.tempos.note")
  defp stat_note(:sample, :minutes), do: gettext("progress.stat.minutes.note_sample")
  defp stat_note(:sample, :sessions), do: gettext("progress.stat.sessions.note_sample")
  defp stat_note(:sample, :tempos), do: gettext("progress.stat.tempos.note_sample")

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
        <:aside>
          <.link
            id="progress-practice-today"
            navigate={~p"/practice"}
            class="primary-button action-link"
          >
            {gettext("progress.practice_today")}
          </.link>
        </:aside>
      </.page_header>

      <p :if={@load_failed?} id="progress-load-failed" class="progress-load-failed" role="alert">
        {gettext("progress.load_failed")}
        <.link id="progress-retry" navigate={~p"/progress"} class="action-link progress-retry">
          {gettext("progress.load_failed.retry")}
        </.link>
      </p>

      <p :if={is_nil(@week)} id="progress-loading" class="progress-loading" aria-busy="true">
        {gettext("progress.loading")}
      </p>

      <p
        :if={@summary && @summary.mode == :sample}
        id="progress-sample-tag"
        class="progress-sample-tag"
      >
        {gettext("progress.sample_tag")}
      </p>

      <div :if={@summary} id="progress-stats" class="progress-stats">
        <.stat_tile
          id="progress-stat-minutes"
          label={gettext("progress.stat.minutes.label")}
          value={@summary.minutes}
          note={stat_note(@summary.mode, :minutes)}
        />
        <.stat_tile
          id="progress-stat-sessions"
          label={gettext("progress.stat.sessions.label")}
          value={@summary.sessions}
          note={stat_note(@summary.mode, :sessions)}
        />
        <.stat_tile
          id="progress-stat-tempos"
          label={gettext("progress.stat.tempos.label")}
          value={@summary.tempos}
          note={stat_note(@summary.mode, :tempos)}
        />
      </div>

      <div :if={@summary} class="progress-sections">
        <section id="progress-week" class="progress-week" aria-labelledby="progress-week-heading">
          <h2 id="progress-week-heading">{gettext("progress.chart.title")}</h2>
          <p class="progress-section-subtitle">{gettext("progress.chart.subtitle")}</p>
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
