defmodule FretmonkWeb.StateComponents do
  @moduledoc """
  Server-rendered system states: list skeleton, load failure and the offline banner
  (contracts/ui-states.md §§ 1, 2, 4).

  The banner's texts are never rendered here: `assets/js/states/connection.ts` fills them
  from the client catalog, so the server carries no offline Gettext ids.
  """
  use Phoenix.Component
  use Gettext, backend: FretmonkWeb.Gettext

  import FretmonkWeb.CoreComponents, only: [icon: 1]

  @bar_widths [62, 48, 74, 55, 68, 42, 58]
  @small_bar_widths [38, 30, 44, 26, 34, 40, 28]

  @doc """
  Placeholder rows shown while a list loads. Shapes are hidden from assistive technology;
  the region that contains it carries `aria-busy` and the loading label.
  """
  attr :rows, :integer, default: 6

  def list_skeleton(assigns) do
    assigns =
      assign(
        assigns,
        :widths,
        for i <- 0..(assigns.rows - 1)//1 do
          {Enum.at(@bar_widths, rem(i, length(@bar_widths))),
           Enum.at(@small_bar_widths, rem(i, length(@small_bar_widths)))}
        end
      )

    ~H"""
    <div class="skeleton" data-skeleton aria-hidden="true">
      <div :for={{wide, small} <- @widths} class="skeleton-row">
        <span class="skeleton-dot"></span>
        <span class="skeleton-bar" style={"--w: #{wide}%"}></span>
        <span class="skeleton-bar skeleton-bar-sm" style={"--w: #{small}%"}></span>
      </div>
    </div>
    """
  end

  @doc """
  The never-empty failure block of a list that could not load, with a "Try again" button.
  Ids are `#<screen>-load-failed` and `#<screen>-load-retry`.
  """
  attr :screen, :string, required: true
  attr :title, :string, required: true
  attr :retry, :any, default: nil, doc: "the `phx-click` value of the retry button"

  attr :navigate, :string,
    default: nil,
    doc: "when set, the retry is a link to this path instead of a `phx-click` button"

  def load_failed(assigns) do
    ~H"""
    <div id={"#{@screen}-load-failed"} class="load-failed">
      <p class="load-failed-title" tabindex="-1">{@title}</p>
      <p class="load-failed-text">{gettext("state.load_failed.text")}</p>
      <.link
        :if={@navigate}
        id={"#{@screen}-load-retry"}
        navigate={@navigate}
        class="secondary-button"
      >
        {gettext("common.retry")}
      </.link>
      <button
        :if={!@navigate}
        type="button"
        id={"#{@screen}-load-retry"}
        class="secondary-button"
        phx-click={@retry}
      >
        {gettext("common.retry")}
      </button>
    </div>
    """
  end

  @doc """
  A short message block of the public pages (contracts/ui-sign-in.md § 3). The kind is
  also carried by the title wording; the icon is decorative. When `hidden` is true the
  element stays in the DOM so the client can reveal it.
  """
  attr :id, :string, required: true
  attr :kind, :atom, values: [:info, :neutral, :error], default: :info
  attr :hidden, :boolean, default: false
  attr :rest, :global
  slot :title
  slot :inner_block, required: true

  def notice(assigns) do
    ~H"""
    <div id={@id} class={["notice", "notice-#{@kind}"]} hidden={@hidden} {@rest}>
      <.icon :if={@kind == :neutral} name="hero-information-circle" class="notice-icon" />
      <.icon :if={@kind == :error} name="hero-exclamation-triangle" class="notice-icon" />
      <p class="notice-body">
        <strong :if={@title != []} class="notice-title">{render_slot(@title)}</strong>
        {render_slot(@inner_block)}
      </p>
    </div>
    """
  end

  @doc """
  The offline banner, rendered right after the top bar. It starts hidden and empty; the
  client shows it and fills the title, the context detail and the waiting-entries tag.
  """
  attr :context, :atom, values: [:practice, :plan, :general], default: :general

  def offline_banner(assigns) do
    ~H"""
    <div
      id="offline-banner"
      class="fm-container offline-banner"
      role="status"
      aria-live="polite"
      data-offline-context={@context}
      phx-update="ignore"
      hidden
    >
      <div class="offline-banner-box">
        <.icon name="hero-signal-slash" class="offline-banner-icon size-5" />
        <p class="offline-banner-text">
          <strong class="offline-banner-title"></strong>
          <span class="offline-banner-detail"></span>
        </p>
        <span id="offline-pending" class="tag offline-pending" hidden></span>
      </div>
    </div>
    """
  end
end
