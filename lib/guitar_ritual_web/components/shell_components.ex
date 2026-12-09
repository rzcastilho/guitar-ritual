defmodule GuitarRitualWeb.ShellComponents do
  @moduledoc """
  Components of the app shell: the pick symbol, brand lockup, main navigation,
  avatar and page header (contracts/ui-shell.md §§ 2.1, 2.2, 4).
  """
  use Phoenix.Component
  use Gettext, backend: GuitarRitualWeb.Gettext

  import GuitarRitualWeb.CoreComponents, only: [icon: 1]

  use Phoenix.VerifiedRoutes,
    endpoint: GuitarRitualWeb.Endpoint,
    router: GuitarRitualWeb.Router,
    statics: GuitarRitualWeb.static_paths()

  @doc """
  The reduced pick drawing (data-model.md § 4). Decorative: hidden from
  assistive technology.
  """
  attr :size, :integer, default: 24

  def pick_symbol(assigns) do
    ~H"""
    <svg
      class="pick-symbol"
      viewBox="0 0 64 64"
      width={@size}
      height={@size}
      aria-hidden="true"
      focusable="false"
    >
      <path
        d="M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z"
        fill="none"
        stroke="var(--gr-color-text-primary)"
        stroke-width="5"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
      <circle cx="32" cy="28" r="6" fill="var(--gr-color-accent-default)" />
    </svg>
    """
  end

  @doc """
  The brand lockup: pick symbol and wordmark. `:link` leads to `/plan` (or to `href`);
  `:text` is neither a link nor focusable.
  """
  attr :mode, :atom, default: :link, values: [:link, :text]
  attr :href, :string, default: nil
  attr :id, :string, default: "brand-lockup"

  def brand_lockup(%{mode: :link} = assigns) do
    ~H"""
    <a id={@id} class="brand-lockup" href={@href || ~p"/plan"}>
      <.pick_symbol />
      <span class="brand-wordmark">{gettext("app.name")}</span>
    </a>
    """
  end

  def brand_lockup(assigns) do
    ~H"""
    <span id="brand-lockup" class="brand-lockup">
      <.pick_symbol />
      <span class="brand-wordmark">{gettext("app.name")}</span>
    </span>
    """
  end

  @doc """
  The main navigation; the `current` destination carries `aria-current="page"`.
  """
  attr :current, :atom, default: nil

  def main_nav(assigns) do
    ~H"""
    <nav id="main-nav" aria-label={gettext("menu.label")}>
      <ul class="main-nav-list">
        <li :for={destination <- GuitarRitualWeb.Navigation.destinations()}>
          <.link
            id={"nav-#{destination.id}"}
            navigate={destination.path}
            class={["nav-item", @current == destination.id && "nav-item-current"]}
            aria-current={if(@current == destination.id, do: "page")}
          >
            {GuitarRitualWeb.Navigation.label(destination)}
          </.link>
        </li>
      </ul>
    </nav>
    """
  end

  @doc """
  A round user avatar: the photo when there is one, otherwise a person icon.
  """
  attr :user, :map, required: true
  attr :size, :integer, default: 36
  attr :id, :string, required: true
  attr :placeholder_id, :string, default: nil

  def avatar(assigns) do
    ~H"""
    <img
      :if={@user.photo_url}
      id={@id}
      class="avatar"
      style={"--avatar-size: #{@size}px"}
      src={@user.photo_url}
      alt=""
      referrerpolicy="no-referrer"
    />
    <span
      :if={!@user.photo_url}
      id={@placeholder_id || @id}
      class="avatar avatar-placeholder"
      style={"--avatar-size: #{@size}px"}
      aria-hidden="true"
    >
      <.icon name="hero-user" class="avatar-icon" />
    </span>
    """
  end

  @doc """
  The page header shared by the five screens: title (and optional subtitle) on
  the left, an optional aside on the right.
  """
  attr :id, :string, required: true
  slot :title, required: true
  slot :subtitle
  slot :aside

  def page_header(assigns) do
    ~H"""
    <div id={@id} class="page-header">
      <div class="page-header-main">
        {render_slot(@title)}
        <div :if={@subtitle != []} class="page-header-subtitle">{render_slot(@subtitle)}</div>
      </div>
      <div class="page-header-aside">{render_slot(@aside)}</div>
    </div>
    """
  end
end
