defmodule FretmonkWeb.GalleryLive do
  @moduledoc """
  The team's ready-made plans, newest first (contracts/ui-gallery.md § 2).

  A visitor with no session reads it too (spec 060): `current_scope` is `nil`, the list is the
  public publications and the team plans in the request language, and the chrome is the visitor's.

  The filters live in the address (`q`, `level`, `topic`, `source`), so a reload, a link or the browser's
  back button restores the same list. Cards are streamed 20 at a time; the count is its own
  assign because streams cannot be counted. Gallery content is read-only: the only events are
  the filter form, "clear filters" and "show more".
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.GalleryComponents

  alias Fretmonk.{Gallery, Languages}
  alias FretmonkWeb.PlanPages

  require Logger

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.gallery"), seo: PlanPages.list_head())
     |> assign(filters: Gallery.parse_filters(%{}), offset: 0, total: 0, any_plans: false)
     |> assign(load_error: false, sign_in_href: sign_in_href(Gallery.parse_filters(%{})))
     |> stream(:gallery_plans, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = Gallery.parse_filters(params)
    scope = socket.assigns.current_scope
    language = content_language(socket)

    try do
      cards = Gallery.list_plans(scope, filters, 0, language)
      total = Gallery.count_plans(scope, filters, language)
      any_plans = total > 0 or Gallery.any_plans?(scope)

      {:noreply,
       socket
       |> assign(filters: filters, offset: length(cards), total: total, any_plans: any_plans)
       |> assign(load_error: false, sign_in_href: sign_in_href(filters))
       |> stream(:gallery_plans, cards, reset: true)}
    rescue
      error ->
        Logger.error("gallery list failed: #{inspect(error.__struct__)}")

        {:noreply,
         socket
         |> assign(filters: filters, offset: 0, total: 0, any_plans: false, load_error: true)
         |> assign(sign_in_href: sign_in_href(filters))
         |> stream(:gallery_plans, [], reset: true)}
    end
  end

  @impl true
  def handle_event("filter", params, socket) when is_map(params) do
    filters = Gallery.parse_filters(params)

    # Only a change of the search text replaces the entry; a level, topic or source change adds
    # one, so Back returns to the previous filters (R-08).
    replace? = narrowing_unchanged?(filters, socket.assigns.filters)

    {:noreply, push_patch(socket, to: ~p"/gallery?#{list_query(filters)}", replace: replace?)}
  end

  def handle_event("clear_filters", _params, socket),
    do: {:noreply, push_patch(socket, to: ~p"/gallery")}

  def handle_event("show_more", _params, socket) do
    %{filters: filters, offset: offset, total: total} = socket.assigns

    if offset < total do
      cards =
        Gallery.list_plans(
          socket.assigns.current_scope,
          filters,
          offset,
          content_language(socket)
        )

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

  defp narrowing_unchanged?(new, old),
    do: {new.level, new.topic, new.source} == {old.level, old.topic, old.source}

  # A visitor reads the team plans in the request language; a signed-in reader's language comes
  # from the account inside `Gallery` and ignores this (R-03).
  defp content_language(%{assigns: %{locale: locale}}) do
    if Languages.supported?(locale),
      do: Languages.content(locale),
      else: Languages.content(Languages.default())
  end

  defp content_language(_socket), do: Languages.content(Languages.default())

  # Where "Sign in" leads: back to this list with the normalized filters (FR-015).
  defp sign_in_href(filters) do
    return_to = "/gallery" <> query_suffix(list_query(filters))
    "/sign-in?" <> URI.encode_query(return_to: return_to)
  end

  defp query_suffix(params) when map_size(params) == 0, do: ""
  defp query_suffix(params), do: "?" <> URI.encode_query(params)

  defp plan_path(%{kind: :community} = card, filters),
    do: ~p"/gallery/publications/#{card.id}?#{list_query(filters)}"

  defp plan_path(card, filters), do: ~p"/gallery/plans/#{card.key}?#{list_query(filters)}"

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :list_path, ~p"/gallery?#{list_query(assigns.filters)}")

    ~H"""
    <%= if @current_scope do %>
      <Layouts.frame
        current_scope={@current_scope}
        current_destination={@current_destination}
        flash={@flash}
      >
        <.list_body
          filters={@filters}
          load_error={@load_error}
          any_plans={@any_plans}
          total={@total}
          offset={@offset}
          list_path={@list_path}
          streams={@streams}
        />
      </Layouts.frame>
    <% else %>
      <Layouts.visitor
        sign_in_href={@sign_in_href}
        current_destination={@current_destination}
        start_free_primary
      >
        <.list_body
          filters={@filters}
          load_error={@load_error}
          any_plans={@any_plans}
          total={@total}
          offset={@offset}
          list_path={@list_path}
          streams={@streams}
        />
      </Layouts.visitor>
    <% end %>
    """
  end

  attr :filters, :map, required: true
  attr :load_error, :boolean, required: true
  attr :any_plans, :boolean, required: true
  attr :total, :integer, required: true
  attr :offset, :integer, required: true
  attr :list_path, :string, required: true
  attr :streams, :map, required: true

  defp list_body(assigns) do
    ~H"""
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
    """
  end
end
