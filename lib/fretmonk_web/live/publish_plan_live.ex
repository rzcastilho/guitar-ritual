defmodule FretmonkWeb.PublishPlanLive do
  @moduledoc """
  The publish flow of one plan (contracts/ui.md § 3): a form, then the exact preview, then the
  confirmation. Nothing is written until `confirm`, and a confirmation that no longer matches
  the preview is answered with the refreshed preview instead of being published.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.PublishComponents

  alias Fretmonk.Publications

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    scope = socket.assigns.current_scope

    case {Publications.publish_state(scope, id), Publications.change_form(scope, id)} do
      {{:ok, %{publication_id: nil, block_count: count}}, {:ok, changeset}} when count > 0 ->
        {:ok,
         socket
         |> assign(page_title: gettext("page_title.publish"))
         |> assign(plan: Fretmonk.Plans.get_plan(scope, id), step: :form)
         |> assign(form: to_form(changeset), preview: nil, form_params: %{})
         |> assign(request_id: Ecto.UUID.generate(), error: nil, error_href: nil, changed?: false)}

      {{:ok, %{publication_id: nil}}, {:ok, _}} ->
        {:ok,
         socket
         |> put_flash(:error, gettext("publish.error.no_blocks"))
         |> redirect(to: ~p"/plan/#{id}")}

      {{:ok, %{publication_id: _}}, _} ->
        {:ok, redirect(socket, to: ~p"/plan/#{id}")}

      _not_found ->
        {:ok,
         socket
         |> put_flash(:error, gettext("plan.not_found"))
         |> redirect(to: ~p"/plan")}
    end
  end

  @impl true
  def handle_event("validate", %{"publish_form" => params}, %{assigns: %{step: :form}} = socket) do
    {:ok, changeset} =
      Publications.change_form(socket.assigns.current_scope, socket.assigns.plan.id, params)

    {:noreply,
     assign(socket,
       form: to_form(%{changeset | action: :validate}),
       form_params: params
     )}
  end

  def handle_event("preview", %{"publish_form" => params}, %{assigns: %{step: :form}} = socket) do
    scope = socket.assigns.current_scope
    plan_id = socket.assigns.plan.id

    case Publications.preview(scope, plan_id, params) do
      {:ok, preview} ->
        {:noreply,
         assign(socket,
           step: :preview,
           preview: preview,
           form_params: params,
           error: nil,
           error_href: nil,
           changed?: false
         )}

      {:invalid, changeset} ->
        {:noreply, assign(socket, form: to_form(changeset), form_params: params)}

      {:error, reason} ->
        {:noreply, refuse(socket, reason)}
    end
  end

  def handle_event("back", _params, %{assigns: %{step: :preview}} = socket) do
    {:ok, changeset} =
      Publications.change_form(
        socket.assigns.current_scope,
        socket.assigns.plan.id,
        socket.assigns.form_params
      )

    {:noreply,
     assign(socket,
       step: :form,
       form: to_form(changeset),
       error: nil,
       error_href: nil,
       changed?: false
     )}
  end

  def handle_event("confirm", %{"digest" => digest}, %{assigns: %{step: :preview}} = socket) do
    scope = socket.assigns.current_scope
    plan_id = socket.assigns.plan.id

    case Publications.publish(scope, socket.assigns.request_id, plan_id, %{
           form: socket.assigns.form_params,
           digest: digest
         }) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_flash(:publish_status, gettext("publish.status.published"))
         |> redirect(to: ~p"/plan/#{plan_id}")}

      {:changed, preview} ->
        {:noreply, assign(socket, preview: preview, changed?: true, error: nil, error_href: nil)}

      {:invalid, changeset} ->
        {:noreply, socket |> assign(step: :form, form: to_form(changeset)) |> clear_error()}

      {:already_published, id} ->
        {:noreply, refuse(socket, {:already_published, id})}

      {:rate_limited, wait} ->
        {:noreply, assign(socket, error: rate_limited_message(wait), error_href: nil)}

      {:error, reason} ->
        {:noreply, refuse(socket, reason)}

      :not_found ->
        {:noreply, refuse(socket, :not_found)}

      _gone_or_failed ->
        {:noreply, assign(socket, error: gettext("publish.error.failed"), error_href: nil)}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp clear_error(socket), do: assign(socket, error: nil, error_href: nil, changed?: false)

  defp refuse(socket, :no_blocks),
    do: assign(socket, error: gettext("publish.error.no_blocks"), error_href: nil)

  defp refuse(socket, :not_found),
    do: assign(socket, error: gettext("publish.error.not_found"), error_href: nil)

  defp refuse(socket, {:invalid_media, name}),
    do:
      assign(socket,
        error: gettext("publish.error.invalid_media", name: name),
        error_href: nil
      )

  defp refuse(socket, {:already_published, id}) do
    assign(socket,
      error: gettext("publish.error.already_published"),
      error_href: "/gallery/publications/#{id}"
    )
  end

  defp rate_limited_message({:minutes, n}) do
    ngettext(
      "publish.error.rate_limited_minutes",
      "publish.error.rate_limited_minutes.other",
      n,
      count: n,
      limit: 5
    )
  end

  defp rate_limited_message({:hours, n}) do
    ngettext(
      "publish.error.rate_limited_hours",
      "publish.error.rate_limited_hours.other",
      n,
      count: n,
      limit: 5
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.publish_page plan={@plan} step={@step}>
        <%= if @step == :form do %>
          <.publish_form form={@form} cancel_href={~p"/plan/#{@plan.id}"} />
        <% else %>
          <.publish_preview
            preview={@preview}
            error={@error}
            error_href={@error_href}
            changed?={@changed?}
          />
        <% end %>
      </.publish_page>
    </Layouts.frame>
    """
  end
end
