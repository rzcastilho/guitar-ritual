defmodule FretmonkWeb.DisplayNameLive do
  @moduledoc """
  The display name step of a new email account (spec 066, contracts/http-routes.md
  `GET /account/name`).

  Until a valid name is saved every other signed-in screen sends the account here. Opening it
  writes nothing. The name is shown as plain text everywhere; the address is never shown.
  """
  use FretmonkWeb, :live_view

  alias Fretmonk.Accounts
  alias FretmonkWeb.ReturnTo

  @default_destination "/plan"

  @impl true
  def mount(params, _session, socket) do
    user = socket.assigns.current_scope.user
    return_to = ReturnTo.sanitize(params["return_to"])

    if Accounts.display_name_pending?(user) do
      {:ok,
       socket
       |> assign(:page_title, gettext("name_step.page_title"))
       |> assign(:return_to, return_to)
       |> assign(:form, to_form(Accounts.change_display_name(user), as: :user))}
    else
      {:ok, push_navigate(socket, to: return_to || @default_destination)}
    end
  end

  @impl true
  def handle_event("validate", %{"user" => params}, socket) do
    form =
      socket.assigns.current_scope.user
      |> Accounts.change_display_name(params)
      |> Map.put(:action, :validate)
      |> to_form(as: :user)

    {:noreply, assign(socket, :form, form)}
  end

  def handle_event("save", %{"user" => params}, socket) do
    case Accounts.save_display_name(socket.assigns.current_scope, params) do
      {:ok, _user} ->
        {:noreply, push_navigate(socket, to: socket.assigns.return_to || @default_destination)}

      {:error, changeset} ->
        {:noreply,
         assign(socket, :form, to_form(Map.put(changeset, :action, :insert), as: :user))}
    end
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :errors, error_messages(assigns.form[:name]))

    ~H"""
    <Layouts.name_step flash={@flash}>
      <section id="display-name" class="email-sign-in-card" aria-labelledby="display-name-title">
        <h1 id="display-name-title">{gettext("name_step.title")}</h1>
        <p id="display-name-hint">{gettext("name_step.hint")}</p>
        <.form
          for={@form}
          id="display-name-form"
          phx-change="validate"
          phx-submit="save"
          autocomplete="off"
        >
          <label for="display-name-input" class="field-label">
            {gettext("name_step.label")}
          </label>
          <input
            id="display-name-input"
            name={@form[:name].name}
            type="text"
            class="text-input"
            value={@form[:name].value}
            autocomplete="nickname"
            maxlength="200"
            phx-debounce="300"
            aria-describedby="display-name-hint display-name-error"
            aria-invalid={@errors != [] && "true"}
            aria-required="true"
            autofocus
          />
          <p id="display-name-error" class="field-error" role="alert">{Enum.join(@errors, " ")}</p>
          <button id="display-name-save" type="submit" class="primary-button">
            {gettext("name_step.save")}
          </button>
        </.form>
      </section>
    </Layouts.name_step>
    """
  end

  defp error_messages(field) do
    Enum.map(field.errors, fn {_message, opts} ->
      case opts[:validation] do
        :required -> gettext("name_step.error.blank")
        :length -> gettext("name_step.error.too_long")
        _other -> gettext("name_step.error.address")
      end
    end)
  end
end
