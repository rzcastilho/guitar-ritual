defmodule FretmonkWeb.RemindersLive do
  @moduledoc """
  The Reminders screen (contracts/ui-reminders.md § 1): the switch, the time of day, the zone in
  use and Save. Nothing is saved until Save; the switch buttons only change the form.

  The device zone comes from the LiveSocket connect params only, never from event params.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1, back_link: 1]

  alias Fretmonk.Reminders
  alias Phoenix.LiveView.JS

  # The 96 quarter hours of the day, "00:00" … "23:45" (FR-004).
  @times for hour <- 0..23, minute <- [0, 15, 30, 45], do: Time.new!(hour, minute, 0)

  @impl true
  def mount(_params, _session, socket) do
    params = get_connect_params(socket) || %{}
    settings = Reminders.get_settings(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, gettext("reminders.title"))
     |> assign(:device_zone, Reminders.valid_zone(params["time_zone"]))
     |> assign(:known_device_zone, known_zone(params["time_zone"]))
     |> assign(:status, nil)
     |> assign(:save_error?, false)
     |> assign_settings(settings)}
  end

  @impl true
  def handle_event("validate", %{"reminders" => params}, socket) do
    form =
      socket.assigns.settings
      |> change(socket, params)
      |> Map.put(:action, :validate)
      |> to_form(as: :reminders)

    {:noreply, assign(socket, :form, form)}
  end

  def handle_event("set_enabled", %{"value" => value}, socket) when value in ~w(on off) do
    params = %{
      "enabled" => to_string(value == "on"),
      "time_of_day" => time_value(socket.assigns.form[:time_of_day].value)
    }

    form = socket.assigns.settings |> change(socket, params) |> to_form(as: :reminders)
    {:noreply, assign(socket, form: form, status: nil)}
  end

  def handle_event("save", %{"reminders" => params}, socket) do
    case Reminders.save(socket.assigns.current_scope, params, socket.assigns.device_zone) do
      {:ok, settings} ->
        {:noreply,
         socket
         |> assign(:save_error?, false)
         |> assign(:status, status_text(settings))
         |> assign_settings(settings)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> assign(:save_error?, true)
         |> assign(:form, to_form(Map.put(changeset, :action, :validate), as: :reminders))}
    end
  end

  # Never reads event params: the zone to switch to is the one the connection reported.
  def handle_event("use_device_zone", _params, socket) do
    scope = socket.assigns.current_scope

    with zone when is_binary(zone) <- socket.assigns.known_device_zone,
         {:ok, settings} <- Reminders.use_zone(scope, zone) do
      {:noreply,
       socket
       |> assign(:save_error?, false)
       |> assign(:status, gettext("reminders.status.zone_changed", zone: zone_name(zone)))
       |> assign_settings(settings)}
    else
      _unavailable -> {:noreply, assign(socket, :save_error?, true)}
    end
  end

  defp known_zone(zone) do
    if Reminders.valid_zone(zone) == zone, do: zone
  end

  defp change(settings, socket, params) do
    Reminders.change_settings(settings || socket.assigns.current_scope, params)
  end

  defp assign_settings(socket, settings) do
    form =
      (settings || socket.assigns.current_scope)
      |> Reminders.change_settings()
      |> to_form(as: :reminders)

    socket
    |> assign(:settings, settings)
    |> assign(:form, form)
  end

  defp status_text(%{enabled: true} = settings) do
    gettext("reminders.status.on",
      time: time_value(settings.time_of_day),
      zone: zone_name(settings.time_zone)
    )
  end

  defp status_text(_settings), do: gettext("reminders.status.off")

  defp zone_name(zone), do: String.replace(zone, "_", " ")

  defp time_value(%Time{} = time), do: time |> Time.to_string() |> binary_part(0, 5)

  defp time_value(value) when is_binary(value),
    do: binary_part(value, 0, min(5, byte_size(value)))

  defp time_value(nil), do: "19:00"

  defp state(nil), do: "off-never"
  defp state(%{enabled: true}), do: "on"
  defp state(%{stopped_reason: :rejected}), do: "stopped"
  defp state(_settings), do: "off"

  @impl true
  def render(assigns) do
    enabled? = Ecto.Changeset.get_field(assigns.form.source, :enabled) == true

    assigns =
      assigns
      |> assign(:enabled?, enabled?)
      |> assign(:state, state(assigns.settings))
      |> assign(:times, Enum.map(@times, &time_value/1))
      |> assign(:selected_time, time_value(assigns.form[:time_of_day].value))
      |> assign(:zone, zone_name(zone_in_use(assigns)))
      |> assign(:offer_zone, offer_zone(assigns))

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section
        id="reminders"
        class="reminders"
        data-state={@state}
        data-zone-differs={to_string(not is_nil(@offer_zone))}
      >
        <.page_header id="reminders-header">
          <:back>
            <.back_link id="reminders-back" navigate={~p"/plan"}>
              {gettext("reminders.back")}
            </.back_link>
          </:back>
          <:title>
            <h1 id="reminders-title">{gettext("reminders.title")}</h1>
          </:title>
          <:subtitle>
            <p id="reminders-lead">{gettext("reminders.lead")}</p>
          </:subtitle>
        </.page_header>

        <div :if={@state == "stopped"} id="reminders-stopped" class="notice notice-info">
          <.icon name="hero-information-circle" class="notice-icon" />
          <div class="notice-body">
            <p class="notice-title">{gettext("reminders.stopped.title")}</p>
            <p>{gettext("reminders.stopped.body")}</p>
          </div>
        </div>

        <.form
          for={@form}
          id="reminders-form"
          class="card reminders-card"
          phx-change="validate"
          phx-submit="save"
        >
          <div
            id="reminders-enabled"
            class="theme-preference reminders-enabled"
            role="group"
            aria-labelledby="reminders-enabled-label"
          >
            <p id="reminders-enabled-label" class="theme-label">
              {gettext("reminders.enabled.label")}
            </p>
            <div class="theme-options segmented">
              <button
                :for={option <- ["off", "on"]}
                id={"reminders-enabled-#{option}"}
                type="button"
                class="theme-option segmented-option"
                aria-pressed={to_string(option == "on" == @enabled?)}
                phx-click="set_enabled"
                value={option}
              >
                {if option == "on",
                  do: gettext("reminders.enabled.on"),
                  else: gettext("reminders.enabled.off")}
              </button>
            </div>
            <input type="hidden" name={@form[:enabled].name} value={to_string(@enabled?)} />
          </div>

          <div :if={@enabled?} id="reminders-time-field" class="field reminders-field">
            <label for="reminders-time" class="field-label">
              {gettext("reminders.time.label")}
            </label>
            <select id="reminders-time" name={@form[:time_of_day].name}>
              {Phoenix.HTML.Form.options_for_select(@times, @selected_time)}
            </select>
            <p class="field-error">{Enum.map_join(@form[:time_of_day].errors, " ", &elem(&1, 0))}</p>
          </div>

          <p :if={@enabled?} id="reminders-zone" class="reminders-zone">
            {gettext("reminders.zone.label", zone: @zone)}
          </p>

          <div :if={@offer_zone} id="reminders-zone-offer" class="notice notice-info">
            <.icon name="hero-information-circle" class="notice-icon" />
            <div class="notice-body">
              <p>{gettext("reminders.zone.offer", zone: zone_name(@offer_zone))}</p>
              <button
                id="reminders-use-device-zone"
                type="button"
                class="outline-button"
                phx-click="use_device_zone"
              >
                {gettext("reminders.zone.use", zone: zone_name(@offer_zone))}
              </button>
            </div>
          </div>

          <button id="reminders-save" type="submit" class="primary-button">
            {gettext("reminders.save")}
          </button>

          <p id="reminders-status" class="reminders-status" role="status" aria-live="polite">
            {@status}
          </p>

          <div :if={@save_error?} id="reminders-save-error" class="notice notice-error" role="alert">
            <.icon name="hero-exclamation-triangle" class="notice-icon" />
            <p class="notice-body">{gettext("reminders.error.save")}</p>
          </div>

          <div
            id="reminders-offline"
            class="notice notice-neutral"
            hidden
            phx-disconnected={
              JS.remove_attribute("hidden", to: "#reminders-offline")
              |> JS.set_attribute({"aria-disabled", "true"}, to: "#reminders-save")
            }
            phx-connected={
              JS.set_attribute({"hidden", "hidden"}, to: "#reminders-offline")
              |> JS.remove_attribute("aria-disabled", to: "#reminders-save")
            }
          >
            <.icon name="hero-information-circle" class="notice-icon" />
            <p class="notice-body">{gettext("reminders.offline")}</p>
          </div>
        </.form>
      </section>
    </Layouts.frame>
    """
  end

  # The device zone to offer: only with a saved setting in another zone and a known device zone.
  defp offer_zone(%{settings: %{time_zone: saved}, known_device_zone: device})
       when is_binary(device) and device != saved,
       do: device

  defp offer_zone(_assigns), do: nil

  # The saved zone, or the device's (validated) zone that the first save will store.
  defp zone_in_use(%{settings: %{time_zone: zone}}), do: zone
  defp zone_in_use(%{device_zone: zone}), do: zone
end
