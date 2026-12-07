defmodule GuitarRitual.Observability.ErrorReporter do
  @moduledoc """
  Emits one `blocking_error` log entry per unhandled server error of an HTTP
  request or LiveView callback (contracts/observability.md).

  The entry is built from an allow-list: request id, route, action, error kind,
  exception message, stacktrace and filtered params. Headers, cookies, session
  and remote IP are never read.
  """
  require Logger

  @handler_id "guitar-ritual-error-reporter"

  @filtered_keys ~w(password token secret code state email name photo picture cookie authorization)

  @events [
    [:phoenix, :router_dispatch, :exception],
    [:phoenix, :live_view, :mount, :exception],
    [:phoenix, :live_view, :handle_params, :exception],
    [:phoenix, :live_view, :handle_event, :exception],
    [:phoenix, :live_component, :handle_event, :exception]
  ]

  def attach do
    :telemetry.attach_many(@handler_id, @events, &__MODULE__.handle_event/4, nil)
  end

  @doc false
  def handle_event([:phoenix, :router_dispatch, :exception], _measurements, meta, _config) do
    case meta do
      %{reason: %Phoenix.Router.NoRouteError{}} ->
        :ok

      %{conn: conn} ->
        report(
          request_id(conn) || Logger.metadata()[:request_id],
          meta[:route] || conn.request_path,
          action_name(meta[:plug_opts]),
          meta,
          conn.params
        )
    end
  end

  def handle_event([:phoenix, :live_view, stage, :exception], _measurements, meta, _config)
      when stage in [:mount, :handle_params] do
    # The disconnected render runs inside the HTTP request, which is already reported
    if Phoenix.LiveView.connected?(meta.socket) do
      report(
        live_id(meta.socket),
        live_route(meta.socket),
        Atom.to_string(stage),
        meta,
        meta[:params]
      )
    end

    :ok
  end

  def handle_event([:phoenix, kind, :handle_event, :exception], _measurements, meta, _config)
      when kind in [:live_view, :live_component] do
    socket = meta.socket

    report(
      live_id(socket),
      live_route(socket),
      "handle_event:" <> to_string(meta.event),
      meta,
      meta[:params]
    )

    :ok
  end

  defp report(request_id, route, action, meta, params) do
    {kind, reason, stacktrace} = unwrap(meta)

    normalized =
      if kind == :error, do: Exception.normalize(:error, reason, stacktrace), else: reason

    error_kind = "#{kind}:#{kind_module(normalized)}"
    message = exception_message(kind, normalized)
    formatted = Exception.format_stacktrace(stacktrace)

    Logger.error(
      "blocking_error\n" <> formatted,
      request_id: request_id,
      route: to_string(route),
      action: action,
      error_kind: error_kind,
      message: message,
      params: inspect(filter(params), limit: 50, printable_limit: 500),
      # Logger drops nil metadata; the string keeps the field in every entry (no user yet)
      user_id: "nil"
    )
  end

  # Plug wraps errors raised inside the router pipeline
  defp unwrap(%{reason: %Plug.Conn.WrapperError{kind: kind, reason: reason, stack: stack}}),
    do: {kind, reason, stack}

  defp unwrap(meta), do: {meta[:kind] || :error, meta[:reason], meta[:stacktrace] || []}

  defp kind_module(%{__struct__: module}), do: inspect(module)
  defp kind_module(other), do: inspect(other, limit: 3)

  defp exception_message(:error, %{__struct__: _} = exception), do: Exception.message(exception)
  defp exception_message(_kind, other), do: inspect(other, limit: 5, printable_limit: 200)

  defp filter(params) when is_map(params) do
    Phoenix.Logger.filter_values(params, @filtered_keys)
  end

  defp filter(_), do: %{}

  defp request_id(conn) do
    case Plug.Conn.get_resp_header(conn, "x-request-id") do
      [id | _] -> id
      [] -> nil
    end
  end

  defp action_name(action) when is_atom(action) and not is_nil(action), do: Atom.to_string(action)
  defp action_name(_), do: "unknown"

  defp live_id(socket), do: socket.id

  defp live_route(socket) do
    case socket.view do
      nil -> "unknown"
      view -> inspect(view)
    end
  end
end
