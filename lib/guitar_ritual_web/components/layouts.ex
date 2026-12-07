defmodule GuitarRitualWeb.Layouts do
  @moduledoc """
  Page layouts: the root document (`root.html.heex`) plus `public/1` for the
  public screens and `frame/1` for the internal frame (contracts/ui-screens.md).
  """
  use GuitarRitualWeb, :html

  embed_templates "layouts/*"

  @doc """
  The document language derived from the Gettext locale (`pt_BR` → `pt-BR`).
  """
  def html_lang do
    GuitarRitualWeb.Gettext
    |> Gettext.get_locale()
    |> String.replace("_", "-")
  end

  @doc """
  Layout of the public screens (sign-in, terms, privacy): brand header and `<main>`.
  """
  slot :inner_block, required: true

  def public(assigns) do
    ~H"""
    <header class="site-header">
      <span class="brand">{gettext("app.name")}</span>
    </header>
    <main id="main" tabindex="-1" class="container">
      {render_slot(@inner_block)}
    </main>
    """
  end

  @doc """
  Layout of the sign-in outcome page shown in the popup: no header, no menu,
  no user data.
  """
  slot :inner_block, required: true

  def popup(assigns) do
    ~H"""
    <main id="main" tabindex="-1" class="container">
      {render_slot(@inner_block)}
    </main>
    """
  end

  @doc """
  Layout of the internal frame: brand header, main menu and `<main>`.

  The menu is built from `GuitarRitualWeb.Navigation.destinations/0`; the item
  matching `current_destination` carries `aria-current="page"`.
  """
  attr :current_scope, GuitarRitual.Accounts.Scope, required: true
  attr :current_destination, :atom, default: nil
  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def frame(assigns) do
    ~H"""
    <header class="site-header">
      <span class="brand">{gettext("app.name")}</span>
      <nav aria-label={gettext("menu.label")} class="main-menu">
        <ul>
          <li :for={destination <- GuitarRitualWeb.Navigation.destinations()}>
            <.link
              navigate={destination.path}
              class={["menu-link", @current_destination == destination.id && "menu-link-current"]}
              aria-current={if(@current_destination == destination.id, do: "page")}
            >
              {GuitarRitualWeb.Navigation.label(destination)}
            </.link>
          </li>
        </ul>
      </nav>
      <GuitarRitualWeb.AccountMenu.account_menu current_scope={@current_scope} />
    </header>
    <main id="main" tabindex="-1" class="container">
      <p :if={Phoenix.Flash.get(@flash, :info)} id="flash-info" role="status" class="flash-notice">
        {Phoenix.Flash.get(@flash, :info)}
      </p>
      {render_slot(@inner_block)}
    </main>
    """
  end
end
