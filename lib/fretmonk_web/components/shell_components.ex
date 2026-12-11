defmodule FretmonkWeb.ShellComponents do
  @moduledoc """
  Components of the app shell: the hood symbol, brand lockup, main navigation,
  avatar and page header (contracts/ui-shell.md §§ 2.1, 2.2, 4).
  """
  use Phoenix.Component
  use Gettext, backend: FretmonkWeb.Gettext

  import FretmonkWeb.CoreComponents, only: [icon: 1]

  use Phoenix.VerifiedRoutes,
    endpoint: FretmonkWeb.Endpoint,
    router: FretmonkWeb.Router,
    statics: FretmonkWeb.static_paths()

  @doc """
  The hood symbol (contracts/brand-symbol.md § 1): the reduced drawing at 24 and
  below, the full drawing with the arch above 24. Decorative: hidden from
  assistive technology.
  """
  attr :size, :integer, default: 24

  def hood_symbol(%{size: size} = assigns) when size <= 24 do
    ~H"""
    <svg
      class="brand-symbol"
      viewBox="0 0 64 64"
      width={@size}
      height={@size}
      aria-hidden="true"
      focusable="false"
      data-drawing="reduced"
    >
      <path
        transform="matrix(1 0 0 -1 0 64)"
        d="M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z"
        fill="none"
        stroke="currentColor"
        stroke-width="5"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
      <circle cx="32" cy="39" r="7" fill="var(--fm-color-accent-default)" />
    </svg>
    """
  end

  def hood_symbol(assigns) do
    ~H"""
    <svg
      class="brand-symbol"
      viewBox="0 0 64 64"
      width={@size}
      height={@size}
      aria-hidden="true"
      focusable="false"
      data-drawing="full"
    >
      <path
        transform="matrix(1 0 0 -1 0 64)"
        d="M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z"
        fill="none"
        stroke="currentColor"
        stroke-width="4"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
      <path
        d="M21 49v-9a11 11 0 0 1 22 0v9"
        fill="none"
        stroke="currentColor"
        stroke-width="4"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
      <circle cx="32" cy="41" r="4" fill="var(--fm-color-accent-default)" />
    </svg>
    """
  end

  @doc """
  The brand lockup: hood symbol and wordmark. `:link` leads to `/plan` (or to `href`);
  `:text` is neither a link nor focusable.
  """
  attr :mode, :atom, default: :link, values: [:link, :text]
  attr :href, :string, default: nil
  attr :id, :string, default: "brand-lockup"
  attr :aria_label, :string, default: nil

  def brand_lockup(%{mode: :link} = assigns) do
    ~H"""
    <a id={@id} class="brand-lockup" href={@href || ~p"/plan"} aria-label={@aria_label}>
      <.hood_symbol />
      <span class="brand-wordmark">{gettext("app.name")}</span>
    </a>
    """
  end

  def brand_lockup(assigns) do
    ~H"""
    <span id="brand-lockup" class="brand-lockup">
      <.hood_symbol />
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
        <li :for={destination <- FretmonkWeb.Navigation.destinations()}>
          <.link
            id={"nav-#{destination.id}"}
            navigate={destination.path}
            class={["nav-item", @current == destination.id && "nav-item-current"]}
            aria-current={if(@current == destination.id, do: "page")}
          >
            {FretmonkWeb.Navigation.label(destination)}
          </.link>
        </li>
      </ul>
    </nav>
    """
  end

  @doc """
  The initials of `name` (data-model.md § 1): the first grapheme of the first and of the last word,
  upcased. One word gives one letter. A blank or missing name gives `nil`.
  """
  @spec initials(String.t() | nil) :: String.t() | nil
  def initials(name) when is_binary(name) do
    case String.split(name) do
      [] ->
        nil

      [only] ->
        only |> String.first() |> String.upcase()

      [first | rest] ->
        String.upcase(String.first(first) <> String.first(List.last(rest)))
    end
  end

  def initials(_name), do: nil

  @doc """
  A round user avatar: the photo when there is one, the user's initials when there is no photo or
  it fails to load (`AvatarFallback` hook), and a person icon only for a blank name
  (data-model.md § 2).
  """
  attr :user, :map, required: true
  attr :size, :integer, default: 36
  attr :id, :string, required: true
  attr :placeholder_id, :string, default: nil

  def avatar(assigns) do
    assigns = assign(assigns, :initials, initials(Map.get(assigns.user, :name)))

    ~H"""
    <span
      id={"#{@id}-frame"}
      class="avatar-frame"
      style={"--avatar-size: #{@size}px"}
      phx-hook="AvatarFallback"
      phx-update="ignore"
      aria-hidden="true"
    >
      <img
        :if={@user.photo_url}
        id={@id}
        class="avatar"
        src={@user.photo_url}
        alt=""
        referrerpolicy="no-referrer"
      />
      <%!-- Drawn from `data-initials` by CSS, so the letters are not text a name check can count. --%>
      <span
        :if={@initials}
        id={"#{@id}-initials"}
        class="avatar avatar-initials"
        data-initials={@initials}
        hidden={!!@user.photo_url}
        aria-hidden="true"
      ></span>
      <span
        :if={!@user.photo_url && !@initials}
        id={@placeholder_id || @id}
        class="avatar avatar-placeholder"
        aria-hidden="true"
      >
        <.icon name="hero-user" class="avatar-icon" />
      </span>
    </span>
    """
  end

  @doc """
  The page header shared by the screens (02 § 7): an optional back link directly above the
  title, the title and an optional subtitle on the left, an optional aside on the right.
  """
  attr :id, :string, required: true
  slot :back, doc: "a `back_link/1`, rendered directly above the title"
  slot :title, required: true
  slot :subtitle
  slot :aside

  def page_header(assigns) do
    ~H"""
    <div id={@id} class="page-header">
      <div class="page-header-main">
        {render_slot(@back)}
        {render_slot(@title)}
        <div :if={@subtitle != []} class="page-header-subtitle">{render_slot(@subtitle)}</div>
      </div>
      <div class="page-header-aside">{render_slot(@aside)}</div>
    </div>
    """
  end

  @doc """
  The back link (02 § 6.4): 13, no underline, an arrow before the text, left-aligned. Put it in
  the `:back` slot of `page_header/1` so it sits directly above the title. Its 44-point target
  extends above and below the text without adding space (04 § 4.2).
  """
  attr :id, :string, required: true
  attr :navigate, :string, default: nil
  attr :href, :string, default: nil
  slot :inner_block, required: true

  def back_link(assigns) do
    ~H"""
    <.link id={@id} navigate={@navigate} href={@href} class="back-link">
      <.icon name="hero-arrow-left" class="back-link-arrow" />
      <span>{render_slot(@inner_block)}</span>
    </.link>
    """
  end
end
