defmodule GuitarRitualWeb.Layouts do
  @moduledoc """
  Page layouts: the root document (`root.html.heex`) plus `public/1` for the
  public screens and `frame/1` for the internal frame (contracts/ui-screens.md).
  """
  use GuitarRitualWeb, :html

  import GuitarRitualWeb.StateComponents, only: [offline_banner: 1]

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
  The theme attributes of the `<html>` element (contracts/theme-application.md § 1).

  Without a scope (signed out) there are none; with one, `data-theme-preference`
  carries the stored preference and `data-theme` is set only for an explicit
  `dark` or `light` (absent = follow the system). A valid visit `override` (an
  unsaved choice, data-model.md § 3) replaces the stored preference and adds
  `data-theme-unsaved`.
  """
  def theme_attrs(scope, override \\ nil)

  def theme_attrs(%GuitarRitual.Accounts.Scope{user: user}, override) do
    theme = override || GuitarRitual.Accounts.theme(user)
    unsaved = if override, do: [{"data-theme-unsaved", ""}], else: []

    case theme do
      :system ->
        [{"data-theme-preference", "system"}]

      theme ->
        [{"data-theme", Atom.to_string(theme)}, {"data-theme-preference", Atom.to_string(theme)}]
    end ++ unsaved
  end

  def theme_attrs(_scope, _override), do: []

  @doc """
  Layout of the public screens (sign-in, terms, privacy): top bar with the text
  lockup and `<main>`. With `centered`, the bar, banner and `<main>` sit in
  `div.public-page` and `<main>` is vertically centered.
  """
  attr :current_destination, :atom, default: nil
  attr :centered, :boolean, default: false
  slot :inner_block, required: true

  def public(assigns) do
    ~H"""
    <div :if={@centered} class="public-page">
      <.public_chrome current_destination={@current_destination} centered>
        {render_slot(@inner_block)}
      </.public_chrome>
    </div>
    <.public_chrome :if={!@centered} current_destination={@current_destination}>
      {render_slot(@inner_block)}
    </.public_chrome>
    """
  end

  attr :current_destination, :atom, default: nil
  attr :centered, :boolean, default: false
  slot :inner_block, required: true

  defp public_chrome(assigns) do
    ~H"""
    <header id="top-bar" class="top-bar">
      <div class="gr-container top-bar-inner">
        <.brand_lockup mode={:text} />
      </div>
    </header>
    <.offline_banner context={offline_context(@current_destination)} />
    <main
      id="main"
      tabindex="-1"
      class={["gr-container page-main", @centered && "page-main-centered"]}
    >
      {render_slot(@inner_block)}
    </main>
    """
  end

  @doc """
  Layout of the sign-in outcome page shown in the popup: a brand-only top bar
  (no menu, no user data) and `<main>`.
  """
  slot :inner_block, required: true

  def popup(assigns) do
    ~H"""
    <div class="public-page">
      <header id="top-bar" class="top-bar">
        <div class="gr-container top-bar-inner">
          <.brand_lockup mode={:text} />
        </div>
      </header>
      <main id="main" tabindex="-1" class="gr-container page-main page-main-centered">
        {render_slot(@inner_block)}
      </main>
    </div>
    """
  end

  @doc """
  Layout of the internal frame: top bar (lockup, main navigation, account menu)
  and `<main>`.

  The navigation is built from `GuitarRitualWeb.Navigation.destinations/0`; the
  item matching `current_destination` carries `aria-current="page"`.
  """
  attr :current_scope, GuitarRitual.Accounts.Scope, required: true
  attr :current_destination, :atom, default: nil
  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def frame(assigns) do
    ~H"""
    <header id="top-bar" class="top-bar">
      <div class="gr-container top-bar-inner">
        <.brand_lockup mode={:link} />
        <.main_nav current={@current_destination} />
        <GuitarRitualWeb.AccountMenu.account_menu current_scope={@current_scope} />
      </div>
    </header>
    <.offline_banner context={offline_context(@current_destination)} />
    <main id="main" tabindex="-1" class="gr-container page-main">
      <p :if={Phoenix.Flash.get(@flash, :info)} id="flash-info" role="status" class="flash-notice">
        {Phoenix.Flash.get(@flash, :info)}
      </p>
      {render_slot(@inner_block)}
    </main>
    """
  end

  # The banner text depends on the screen: practice and plan keep working offline in their own way.
  defp offline_context(:practice), do: :practice
  defp offline_context(:plan), do: :plan
  defp offline_context(_destination), do: :general
end
