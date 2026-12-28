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
    action = socket.assigns.live_action

    case {Publications.publish_state(scope, id), Publications.change_form(scope, id)} do
      {{:ok, %{status: :published, block_count: count, reach: reach}}, {:ok, changeset}}
      when action == :update and count > 0 ->
        {:ok,
         socket
         |> init(id, changeset, gettext("page_title.publish_update"))
         |> assign(makes_public?: reach == :signed_in)}

      {{:ok, %{status: status, block_count: count}}, {:ok, changeset}}
      when action == :new and status in [nil, :withdrawn_by_author] and count > 0 ->
        {:ok, init(socket, id, changeset, gettext("page_title.publish"))}

      {{:ok, %{status: :withdrawn_by_team, changed?: true, block_count: count}}, {:ok, changeset}}
      when action == :new and count > 0 ->
        {:ok, init(socket, id, changeset, gettext("page_title.publish"))}

      {{:ok, %{status: nil}}, {:ok, _}} when action == :new ->
        {:ok,
         socket
         |> put_flash(:error, gettext("publish.error.no_blocks"))
         |> redirect(to: ~p"/plan/#{id}")}

      {{:ok, _state}, _} ->
        {:ok, redirect(socket, to: ~p"/plan/#{id}")}

      _not_found ->
        {:ok,
         socket
         |> put_flash(:error, gettext("plan.not_found"))
         |> redirect(to: ~p"/plan")}
    end
  end

  defp init(socket, id, changeset, title) do
    socket
    |> assign(page_title: title)
    |> assign(plan: Fretmonk.Plans.get_plan(socket.assigns.current_scope, id), step: :form)
    |> assign(form: to_form(changeset), preview: nil, form_params: %{})
    |> assign(request_id: Ecto.UUID.generate(), error: nil, error_href: nil, changed?: false)
    |> assign(makes_public?: false)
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

    case preview(socket, scope, plan_id, params) do
      {:ok, preview} ->
        {:noreply,
         assign(socket,
           step: :preview,
           preview: preview,
           makes_public?: Map.get(preview, :makes_public?, socket.assigns.makes_public?),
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

    case confirm(socket, scope, plan_id, digest) do
      {:ok, result} ->
        {:noreply,
         socket
         |> put_flash(:publish_status, confirmed_status(result))
         |> put_flash(:publish_public, "1")
         |> redirect(to: ~p"/plan/#{plan_id}")}

      {:not_published, _status} ->
        {:noreply, refuse(socket, :not_published)}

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

  defp preview(%{assigns: %{live_action: :update}}, scope, plan_id, params),
    do: Publications.preview_update(scope, plan_id, params)

  defp preview(_socket, scope, plan_id, params), do: Publications.preview(scope, plan_id, params)

  defp confirm(socket, scope, plan_id, digest) do
    args = %{form: socket.assigns.form_params, digest: digest}

    case socket.assigns.live_action do
      :update -> Publications.update_publication(scope, socket.assigns.request_id, plan_id, args)
      _new -> Publications.publish(scope, socket.assigns.request_id, plan_id, args)
    end
  end

  defp confirmed_status(%{unchanged?: true}), do: gettext("publish.status.updated_unchanged")
  defp confirmed_status(%{unchanged?: false}), do: gettext("publish.status.updated")
  defp confirmed_status(_published), do: gettext("publish.status.published")

  defp clear_error(socket), do: assign(socket, error: nil, error_href: nil, changed?: false)

  defp refuse(socket, :no_blocks),
    do: assign(socket, error: gettext("publish.error.no_blocks"), error_href: nil)

  defp refuse(socket, :not_published),
    do:
      assign(socket,
        error: gettext("publish.error.not_published"),
        error_href: ~p"/plan/#{socket.assigns.plan.id}"
      )

  defp refuse(socket, :withdrawn_by_team),
    do:
      assign(socket,
        error: gettext("publish.error.withdrawn_by_team"),
        error_href: ~p"/plan/#{socket.assigns.plan.id}"
      )

  defp refuse(socket, {:not_published, _status}), do: refuse(socket, :not_published)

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
      <.publish_page plan={@plan} step={@step} action={@live_action}>
        <%= if @step == :form do %>
          <.publish_form form={@form} cancel_href={~p"/plan/#{@plan.id}"} />
        <% else %>
          <.publish_preview
            preview={@preview}
            error={@error}
            error_href={@error_href}
            changed?={@changed?}
            makes_public?={@makes_public?}
            action={@live_action}
          />
        <% end %>
      </.publish_page>
    </Layouts.frame>
    """
  end
end
