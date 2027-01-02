defmodule FretmonkWeb.Layouts do
  @moduledoc """
  Page layouts: the root document (`root.html.heex`) plus `public/1` for the
  public screens and `frame/1` for the internal frame (contracts/ui-screens.md).
  """
  use FretmonkWeb, :html

  import FretmonkWeb.StateComponents, only: [offline_banner: 1]

  alias FretmonkWeb.PublicPages

  embed_templates "layouts/*"

  @doc """
  The document language: the code of the active Gettext locale (`pt_BR` → `pt-BR`, `en` →
  `en-US`). An address that forces a language (`/pt-BR*`) has already set that locale in
  `FretmonkWeb.Plugs.PageLanguage`, so the attribute always names the language of the text.
  """
  def html_lang do
    locale = Gettext.get_locale(FretmonkWeb.Gettext)

    with nil <- pseudo_lang(locale),
         %{code: code} <- Enum.find(Fretmonk.Languages.all(), &(&1.gettext == locale)) do
      code
    else
      nil -> Fretmonk.Languages.source().code
      pseudo -> pseudo
    end
  end

  @doc """
  The suffix of the document title: " · Fretmonk", except on the landing page (`bare_title`),
  whose catalog title already starts with the product name.
  """
  def title_suffix(%{bare_title: true}), do: nil
  def title_suffix(_assigns), do: " · " <> gettext("app.name")

  @doc """
  Description, canonical, alternate-language links and the Open Graph / Twitter preview tags
  of a public page (contracts/head-tags.md). `seo` is the map of
  `FretmonkWeb.PublicPages.head/3` or `FretmonkWeb.PlanPages`.

  Three relaxations serve the plan pages (spec 061): an empty `alternates` renders no
  `hreflang` link, a `nil` `locale` renders no `og:locale` (and a `nil` `locale_alternate` no
  alternate), and `preview_description`, when present, feeds `og:description` and
  `twitter:description` while `description` stays the search-result text.
  """
  attr :seo, :map, required: true

  def seo_head(assigns) do
    assigns =
      assign(
        assigns,
        :preview_description,
        Map.get(assigns.seo, :preview_description) || assigns.seo.description
      )

    ~H"""
    <meta name="description" content={@seo.description} />
    <link rel="canonical" href={@seo.canonical} />
    <link
      :for={{hreflang, href} <- @seo.alternates}
      rel="alternate"
      hreflang={hreflang}
      href={href}
    />
    <meta property="og:type" content="website" />
    <meta property="og:site_name" content={@seo.site_name} />
    <meta property="og:title" content={@seo.title} />
    <meta property="og:description" content={@preview_description} />
    <meta property="og:url" content={@seo.canonical} />
    <meta property="og:image" content={@seo.image} />
    <meta property="og:image:width" content="1200" />
    <meta property="og:image:height" content="630" />
    <meta property="og:image:alt" content={@seo.image_alt} />
    <meta :if={@seo.locale} property="og:locale" content={@seo.locale} />
    <meta
      :if={@seo.locale && @seo.locale_alternate}
      property="og:locale:alternate"
      content={@seo.locale_alternate}
    />
    <meta name="twitter:card" content="summary_large_image" />
    <meta name="twitter:title" content={@seo.title} />
    <meta name="twitter:description" content={@preview_description} />
    <meta name="twitter:image" content={@seo.image} />
    """
  end

  # Test builds only: the `qps-ploc` pseudo-language announces itself so the client registers
  # its own pseudo catalog.
  if Application.compile_env(:fretmonk, :test_routes, false) do
    defp pseudo_lang("qps-ploc"), do: "qps-ploc"
    defp pseudo_lang(_locale), do: nil
  else
    defp pseudo_lang(_locale), do: nil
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

  def theme_attrs(%Fretmonk.Accounts.Scope{user: user}, override) do
    theme = override || Fretmonk.Accounts.theme(user)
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
  The `theme-color` tags of the root layout (specs/064-installable-app/data-model.md § 2): one tag
  for an explicit `dark` or `light` preference, two media-scoped tags for `system` and for
  visitors. The colors are the `color.bg.page` token values; the first tag also carries both
  values in `data-theme-color-dark/-light` for `theme.ts`.
  """
  attr :scope, :any, default: nil
  attr :override, :any, default: nil

  def theme_color_tags(assigns) do
    colors = FretmonkWeb.AppManifest.theme_colors()

    preference =
      case assigns.scope do
        %Fretmonk.Accounts.Scope{user: user} -> assigns.override || Fretmonk.Accounts.theme(user)
        _ -> :system
      end

    assigns = assign(assigns, colors: colors, preference: preference)

    ~H"""
    <%= case @preference do %>
      <% :dark -> %>
        <meta
          name="theme-color"
          content={@colors.dark}
          data-theme-color-dark={@colors.dark}
          data-theme-color-light={@colors.light}
        />
      <% :light -> %>
        <meta
          name="theme-color"
          content={@colors.light}
          data-theme-color-dark={@colors.dark}
          data-theme-color-light={@colors.light}
        />
      <% _system -> %>
        <meta
          name="theme-color"
          media="(prefers-color-scheme: dark)"
          content={@colors.dark}
          data-theme-color-dark={@colors.dark}
          data-theme-color-light={@colors.light}
        />
        <meta name="theme-color" media="(prefers-color-scheme: light)" content={@colors.light} />
    <% end %>
    """
  end

  @doc """
  Layout of the public screens (sign-in, terms, privacy): top bar with the text
  lockup and `<main>`. With `centered`, the bar, banner and `<main>` sit in
  `div.public-page` and `<main>` is vertically centered. With `home_link`, the lockup
  links to `/`. The bar and `<main>` always use the standard `.fm-container`, so the brand
  and the content share the same left edge as every other screen (019 R-01, R-10).
  """
  attr :current_destination, :atom, default: nil
  attr :centered, :boolean, default: false
  attr :home_link, :boolean, default: false
  slot :inner_block, required: true

  def public(assigns) do
    ~H"""
    <div :if={@centered} class="public-page">
      <.public_chrome current_destination={@current_destination} home_link={@home_link} centered>
        {render_slot(@inner_block)}
      </.public_chrome>
    </div>
    <.public_chrome :if={!@centered} current_destination={@current_destination} home_link={@home_link}>
      {render_slot(@inner_block)}
    </.public_chrome>
    """
  end

  attr :current_destination, :atom, default: nil
  attr :centered, :boolean, default: false
  attr :home_link, :boolean, default: false
  slot :actions, doc: "controls at the end of the top bar"
  slot :inner_block, required: true

  defp public_chrome(assigns) do
    ~H"""
    <header id="top-bar" class="top-bar">
      <div class="fm-container top-bar-inner">
        <.brand_lockup
          :if={@home_link}
          mode={:link}
          href={~p"/"}
          aria_label={gettext("brand.home_link")}
        />
        <.brand_lockup :if={!@home_link} mode={:text} />
        <div :if={@actions != []} class="top-bar-actions">{render_slot(@actions)}</div>
      </div>
    </header>
    <.offline_banner context={offline_context(@current_destination)} />
    <main
      id="main"
      tabindex="-1"
      class={["fm-container page-main", @centered && "page-main-centered"]}
    >
      {render_slot(@inner_block)}
    </main>
    """
  end

  @doc """
  Layout of the pages a visitor with no account may read (spec 059): `public_chrome` with the
  lockup linking to `/`, the outline `#visitor-sign-in` link and `#visitor-start-free` (both to
  `sign_in_href`, which brings the visitor back to the page after signing in). `start_free_primary`
  makes "Start free" the page's accent fill; pages that already have one (the plan pages'
  `#visitor-copy`) keep it outline (spec 060 R-06).
  """
  attr :sign_in_href, :string, required: true
  attr :current_destination, :atom, default: nil
  attr :start_free_primary, :boolean, default: false
  slot :inner_block, required: true

  def visitor(assigns) do
    ~H"""
    <.public_chrome current_destination={@current_destination} home_link>
      <:actions>
        <a id="visitor-sign-in" class="outline-button" href={@sign_in_href}>
          {gettext("visitor.sign_in")}
        </a>
        <a
          id="visitor-start-free"
          class={if @start_free_primary, do: "primary-button", else: "outline-button"}
          href={@sign_in_href}
        >
          {gettext("landing.start_free")}
        </a>
      </:actions>
      {render_slot(@inner_block)}
    </.public_chrome>
    """
  end

  @doc """
  Layout of the public landing page (017): sticky top bar with the lockup, the page
  navigation and the sign-in buttons, `<main>` and the footer. The matching `landing`
  class goes on `<body>` through the `:body_class` assign.
  """
  attr :page_language, :string,
    default: nil,
    doc: "`\"pt-BR\"` on the Portuguese addresses: links stay on that language's addresses"

  slot :inner_block, required: true

  def landing(assigns) do
    assigns = assign(assigns, :rendered_language, html_lang())

    ~H"""
    <header id="landing-top-bar" class="landing-top-bar">
      <div class="landing-container landing-top-bar-inner">
        <.brand_lockup mode={:link} href={PublicPages.path(:landing, @page_language)} />
        <nav id="landing-nav" aria-label={gettext("landing.nav.label")}>
          <a href="#features">{gettext("landing.nav.features")}</a>
          <a href="#how">{gettext("landing.nav.how")}</a>
          <a href="#plans">{gettext("landing.nav.plans")}</a>
          <a href="#faq">{gettext("landing.nav.faq")}</a>
        </nav>
        <div class="landing-top-bar-actions">
          <a id="landing-sign-in" class="outline-button" href={~p"/sign-in"}>
            {gettext("landing.sign_in")}
          </a>
          <a id="landing-start-free" class="primary-button" href={~p"/sign-in"} hidden>
            {gettext("landing.start_free")}
          </a>
        </div>
      </div>
    </header>
    <main id="main" tabindex="-1">
      {render_slot(@inner_block)}
    </main>
    <footer id="landing-footer" class="landing-footer" aria-label={gettext("landing.footer.label")}>
      <div class="landing-container landing-footer-inner">
        <.brand_lockup
          mode={:link}
          href={PublicPages.path(:landing, @page_language)}
          id="landing-footer-lockup"
        />
        <div class="landing-footer-links">
          <a href={PublicPages.path(:terms, @page_language)}>{gettext("login.terms")}</a>
          <a href={PublicPages.path(:privacy, @page_language)}>{gettext("login.privacy")}</a>
          <a
            id="landing-language-en"
            href={PublicPages.path(:landing, "en-US")}
            lang="en-US"
            hreflang="en"
            aria-current={@rendered_language == "en-US" && "page"}
          >
            {gettext("language_link.en")}
          </a>
          <a
            id="landing-language-pt-br"
            href={PublicPages.path(:landing, "pt-BR")}
            lang="pt-BR"
            hreflang="pt-BR"
            aria-current={@rendered_language == "pt-BR" && "page"}
          >
            {gettext("language_link.pt_br")}
          </a>
        </div>
      </div>
    </footer>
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
        <div class="fm-container top-bar-inner">
          <.brand_lockup mode={:text} />
        </div>
      </header>
      <main id="main" tabindex="-1" class="fm-container page-main page-main-centered">
        {render_slot(@inner_block)}
      </main>
    </div>
    """
  end

  @doc """
  Layout of the display name step (spec 066): the brand lockup and the sign-out button, nothing
  else. An account that has not chosen its name yet reaches no other screen.
  """
  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def name_step(assigns) do
    ~H"""
    <header id="top-bar" class="top-bar">
      <div class="fm-container top-bar-inner">
        <.brand_lockup mode={:text} />
        <.form for={%{}} id="sign-out-form" action={~p"/sign-out"} method="delete">
          <button id="sign-out" type="submit" class="outline-button">
            {gettext("account.sign_out")}
          </button>
        </.form>
      </div>
    </header>
    <main id="main" tabindex="-1" class="fm-container page-main page-main-centered">
      <p
        :if={Phoenix.Flash.get(@flash, :error)}
        id="flash-error"
        role="alert"
        class="flash-notice flash-error"
      >
        {Phoenix.Flash.get(@flash, :error)}
      </p>
      {render_slot(@inner_block)}
    </main>
    """
  end

  @doc """
  Layout of the internal frame: top bar (lockup, main navigation, account menu)
  and `<main>`.

  The navigation is built from `FretmonkWeb.Navigation.destinations/0`; the
  item matching `current_destination` carries `aria-current="page"`.
  """
  attr :current_scope, Fretmonk.Accounts.Scope, required: true
  attr :current_destination, :atom, default: nil
  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def frame(assigns) do
    # Above the page, never in the practice area: a session is not touched by the trial (FR-037).
    assigns =
      assign(
        assigns,
        :announcement,
        assigns.current_destination != :practice &&
          Fretmonk.Billing.Trials.announcement(assigns.current_scope)
      )

    ~H"""
    <header id="top-bar" class="top-bar">
      <div class="fm-container top-bar-inner">
        <.brand_lockup mode={:link} />
        <.main_nav current={@current_destination} />
        <FretmonkWeb.AccountMenu.account_menu current_scope={@current_scope} />
      </div>
    </header>
    <.offline_banner context={offline_context(@current_destination)} />
    <main id="main" tabindex="-1" class="fm-container page-main">
      <.welcome_intro :if={is_nil(@current_scope.user.welcomed_at)} />
      <FretmonkWeb.TrialComponents.trial_announcement
        :if={@announcement}
        announcement={@announcement}
        locale={@current_scope.user.locale}
      />
      <p :if={Phoenix.Flash.get(@flash, :info)} id="flash-info" role="status" class="flash-notice">
        {Phoenix.Flash.get(@flash, :info)}
      </p>
      <p
        :if={Phoenix.Flash.get(@flash, :error)}
        id="flash-error"
        role="alert"
        class="flash-notice flash-error"
      >
        {Phoenix.Flash.get(@flash, :error)}
      </p>
      {render_slot(@inner_block)}
    </main>
    """
  end

  # First-sign-in welcome (026, 05-brand.md § 3): the logo animation over the page content, once
  # per account. The `WelcomeIntro` hook owns it after mount; the page underneath is already
  # rendered, and focus moves to its main heading when the welcome ends or is skipped.
  defp welcome_intro(assigns) do
    ~H"""
    <div
      id="welcome-intro"
      class="welcome-intro"
      phx-hook="WelcomeIntro"
      phx-update="ignore"
      data-continue-label={gettext("welcome.continue")}
    >
      <div id="welcome-intro-stage" class="welcome-intro-stage"></div>
      <button id="welcome-intro-skip" type="button" class="outline-button">
        {gettext("welcome.skip")}
      </button>
    </div>
    """
  end

  # The banner text depends on the screen: practice and plan keep working offline in their own way.
  defp offline_context(:practice), do: :practice
  defp offline_context(:plan), do: :plan
  defp offline_context(_destination), do: :general
end
