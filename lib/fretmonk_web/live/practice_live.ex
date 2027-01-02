defmodule FretmonkWeb.PracticeLive do
  @moduledoc """
  The day's practice session (contracts/ui-practice-screen.md, practice-protocol.md § 1).

  The server renders the shell and the no-plan state; the day itself is drawn by the
  `PracticeEngine` hook, which asks for it once with `load` (the date is computed in the
  browser, R-03). Neither payload is ever logged.
  """
  use FretmonkWeb, :live_view

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Plans
  alias Fretmonk.Practice
  alias Fretmonk.Progress
  alias FretmonkWeb.LimitComponents
  alias FretmonkWeb.PracticeMessages

  # A session in progress keeps the tools it started with when a trial ends under it (spec 072,
  # R-13): it reads the entitlements once, at mount, does not follow `tier_changed`, and any
  # tier-dependent server check made from it goes through `session_entitlements/1`, which holds
  # the mount-time entry for `Entitlements.session_bound_ms/0` and reads the tier again after.
  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    socket = assign(socket, mounted_at: Fretmonk.Clock.utc_now())
    entitlements = session_entitlements(socket)

    {:ok,
     assign(socket,
       status: Plans.practice_status(scope),
       kept_takes_limit: Entitlements.limit(entitlements, :kept_takes_per_exercise),
       locked_tools: LimitComponents.locked_tools_attr(entitlements),
       order_link?: Plans.active_count(scope) >= 2
     )}
  end

  defp session_entitlements(socket) do
    Entitlements.for_session(socket.assigns.current_scope, socket.assigns.mounted_at)
  end

  @impl true
  def handle_event("load", %{"date" => date, "weekday" => weekday}, socket) do
    {:reply, load_reply(socket.assigns.current_scope, date, weekday), socket}
  end

  def handle_event("load", _params, socket),
    do: {:reply, %{status: "invalid", message: PracticeMessages.invalid_date()}, socket}

  # The week streak after a completed session (062, contracts/practice-streak-protocol.md § 2).
  def handle_event("streak", %{"date" => date}, socket) do
    {:reply, streak_reply(socket.assigns.current_scope, date), socket}
  end

  def handle_event("streak", _params, socket), do: {:reply, %{status: "invalid"}, socket}

  # Rest-day choice: the blocks of another weekday, opened for the same device date.
  def handle_event("load_day", %{"date" => date, "weekday" => weekday}, socket) do
    {:reply, load_day_reply(socket.assigns.current_scope, date, weekday), socket}
  end

  def handle_event("load_day", _params, socket),
    do: {:reply, %{status: "invalid", message: PracticeMessages.invalid_date()}, socket}

  # A database failure is not the user's fault: the hook shows the notice and retries.
  defp load_reply(scope, date, weekday) do
    FaultInjection.maybe_delay!({:load, "practice"}, scope.user.id)
    FaultInjection.maybe_fail!({:load, "practice"}, scope.user.id)

    with {:ok, date} <- parse_date(date),
         true <- is_integer(weekday) do
      case Practice.open(scope, date, weekday) do
        {:ok, opening} -> opening_reply(scope, opening, date)
        :no_plan -> %{status: "no_plan"}
        {:invalid, _field} -> %{status: "invalid", message: PracticeMessages.invalid_date()}
      end
    else
      _ -> %{status: "invalid", message: PracticeMessages.invalid_date()}
    end
  rescue
    DBConnection.ConnectionError ->
      %{status: "retry", message: PracticeMessages.load_failed()}

    Postgrex.Error ->
      %{status: "retry", message: PracticeMessages.load_failed()}
  end

  defp load_day_reply(scope, date, weekday) do
    with {:ok, date} <- parse_date(date),
         true <- is_integer(weekday) do
      case Practice.open_day(scope, date, weekday) do
        {:ok, view} -> Map.put(view, :status, "ok")
        {:empty, _weekday} -> %{status: "empty", message: PracticeMessages.empty_day()}
        :no_plan -> %{status: "no_plan"}
        {:invalid, _field} -> %{status: "invalid", message: PracticeMessages.invalid_date()}
      end
    else
      _ -> %{status: "invalid", message: PracticeMessages.invalid_date()}
    end
  rescue
    DBConnection.ConnectionError ->
      %{status: "retry", message: PracticeMessages.load_failed()}

    Postgrex.Error ->
      %{status: "retry", message: PracticeMessages.load_failed()}
  end

  defp parse_date(date) when is_binary(date) do
    case Date.from_iso8601(date) do
      {:ok, date} -> {:ok, date}
      _ -> :error
    end
  end

  defp parse_date(_), do: :error

  # The streak never stops the day from opening: a failure sends `nil` and the hook keeps
  # the snapshot it already has (FR-021).
  defp opening_reply(scope, opening, date) do
    opening
    |> Map.put(:status, "ok")
    |> Map.put(:streak, streak_or_nil(scope, date))
  end

  defp streak_or_nil(scope, date) do
    Progress.streak_snapshot(scope, date)
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> nil
  end

  defp streak_reply(scope, date) do
    with {:ok, date} <- parse_date(date),
         true <- Practice.date_in_window?(date) do
      %{status: "ok", streak: Progress.streak_snapshot(scope, date)}
    else
      _ -> %{status: "invalid"}
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> %{status: "retry"}
  end

  # The Playwright timing specs read the click and paint times the engine records when this
  # attribute is present; it exists only in builds with the test-only routes (R-16).
  if Application.compile_env(:fretmonk, :test_routes, false) do
    defp metronome_probe, do: ""
  else
    defp metronome_probe, do: nil
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame current_scope={@current_scope} current_destination={@current_destination}>
      <.page_header id="practice-page-header">
        <:title>
          <h1 id="practice-heading">{PracticeMessages.heading()}</h1>
        </:title>
        <:subtitle>
          <div :if={@status == :active} id="practice-meta-slot" phx-update="ignore"></div>
        </:subtitle>
        <:aside>
          <.link
            :if={@order_link?}
            id="practice-plan-order-link"
            navigate={~p"/plans"}
            class="text-link practice-plan-order-link"
          >
            {gettext("practice.plan_order_link")}
          </.link>
        </:aside>
      </.page_header>
      <div :if={@status == :no_plans} id="practice-no-plan" class="card empty-state">
        <p>{PracticeMessages.no_plan()}</p>
        <.link navigate={~p"/plan"} id="practice-no-plan-link" class="primary-button">
          {PracticeMessages.no_plan_link()}
        </.link>
      </div>
      <div :if={@status == :no_active} id="practice-no-active-plan" class="card empty-state">
        <p>{PracticeMessages.no_active_plan()}</p>
        <.link navigate="/plans" id="practice-choose-plan" class="primary-button">
          {PracticeMessages.choose_plan()}
        </.link>
      </div>
      <p
        id="practice-status"
        role="status"
        aria-live="polite"
        phx-update="ignore"
        class="practice-visually-hidden"
      >
      </p>
      <p id="practice-alert" role="alert" phx-update="ignore" class="practice-alert"></p>
      <div
        :if={@status == :active}
        id="practice-engine"
        phx-hook="PracticeEngine"
        phx-update="ignore"
        data-sound="idle"
        data-view="loading"
        data-metronome-probe={metronome_probe()}
        data-max-kept-takes={is_integer(@kept_takes_limit) && @kept_takes_limit}
        data-locked-tools={@locked_tools}
        data-animate-session-end={to_string(@current_scope.user.animate_session_end)}
      >
      </div>
    </Layouts.frame>
    """
  end
end
