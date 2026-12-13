defmodule FretmonkWeb.GalleryLive do
  @moduledoc """
  The team's ready-made plans, newest first (contracts/ui-gallery.md § 2).

  The filters live in the address (`q`, `level`, `topic`, `source`), so a reload, a link or the browser's
  back button restores the same list. Cards are streamed 20 at a time; the count is its own
  assign because streams cannot be counted. Gallery content is read-only: the only events are
  the filter form, "clear filters" and "show more".
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.GalleryComponents

  alias Fretmonk.Gallery

  require Logger

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.gallery"))
     |> assign(filters: Gallery.parse_filters(%{}), offset: 0, total: 0, any_plans: false)
     |> assign(load_error: false)
     |> stream(:gallery_plans, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = Gallery.parse_filters(params)
    scope = socket.assigns.current_scope

    try do
      cards = Gallery.list_plans(scope, filters, 0)
      total = Gallery.count_plans(scope, filters)
      any_plans = total > 0 or Gallery.any_plans?(scope)

      {:noreply,
       socket
       |> assign(filters: filters, offset: length(cards), total: total, any_plans: any_plans)
       |> assign(load_error: false)
       |> stream(:gallery_plans, cards, reset: true)}
    rescue
      error ->
        Logger.error("gallery list failed: #{inspect(error.__struct__)}")

        {:noreply,
         socket
         |> assign(filters: filters, offset: 0, total: 0, any_plans: false, load_error: true)
         |> stream(:gallery_plans, [], reset: true)}
    end
  end

  @impl true
  def handle_event("filter", params, socket) when is_map(params) do
    filters = Gallery.parse_filters(params)
    {:noreply, push_patch(socket, to: ~p"/gallery?#{list_query(filters)}", replace: true)}
  end

  def handle_event("clear_filters", _params, socket),
    do: {:noreply, push_patch(socket, to: ~p"/gallery")}

  def handle_event("show_more", _params, socket) do
    %{filters: filters, offset: offset, total: total} = socket.assigns

    if offset < total do
      cards = Gallery.list_plans(socket.assigns.current_scope, filters, offset)

      {:noreply,
       socket
       |> assign(offset: offset + length(cards))
       |> stream(:gallery_plans, cards, at: -1)}
    else
      {:noreply, socket}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp list_query(filters), do: Gallery.filters_to_params(filters)

  defp plan_path(%{kind: :community} = card, filters),
    do: ~p"/gallery/publications/#{card.id}?#{list_query(filters)}"

  defp plan_path(card, filters), do: ~p"/gallery/plans/#{card.key}?#{list_query(filters)}"

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :list_path, ~p"/gallery?#{list_query(assigns.filters)}")

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.page_header id="gallery-header">
        <:title>
          <h1 id="gallery-heading">{gettext("gallery.heading")}</h1>
        </:title>
        <:subtitle>
          <p id="gallery-intro">{gettext("gallery.intro")}</p>
        </:subtitle>
      </.page_header>

      <section id="gallery-team" aria-labelledby="gallery-team-heading" class="gallery-section">
        <h2 id="gallery-team-heading" class="sr-only">{gettext("gallery.team.heading")}</h2>

        <%= cond do %>
          <% @load_error -> %>
            <.load_error retry_href={@list_path} />
          <% not @any_plans -> %>
            <.empty_state />
          <% true -> %>
            <.filters
              q={@filters.q}
              level={@filters.level}
              topic={@filters.topic}
              source={@filters.source}
            />

            <p id="gallery-count" role="status" aria-live="polite" class="gallery-count">
              {ngettext("gallery.count.one", "gallery.count.other", @total, count: @total)}
            </p>

            <div :if={@total == 0} id="gallery-no-results" class="gallery-panel">
              <p>{gettext("gallery.no_results.body")}</p>
              <button
                id="gallery-clear-filters"
                type="button"
                class="secondary-button"
                phx-click="clear_filters"
              >
                {gettext("gallery.clear_filters")}
              </button>
            </div>
        <% end %>

        <ul id="gallery_plans" phx-update="stream" class="gallery-grid">
          <.plan_card
            :for={{id, card} <- @streams.gallery_plans}
            id={id}
            card={card}
            href={plan_path(card, @filters)}
          />
        </ul>

        <button
          :if={@offset < @total}
          id="gallery-show-more"
          type="button"
          class="secondary-button"
          phx-click="show_more"
        >
          {gettext("gallery.show_more")}
        </button>
      </section>
    </Layouts.frame>
    """
  end
end
