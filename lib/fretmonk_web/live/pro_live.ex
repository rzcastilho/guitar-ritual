defmodule FretmonkWeb.ProLive do
  @moduledoc """
  The plans page (spec 070, contracts/http-routes.md § 1): the Free/Pro comparison, the monthly and
  yearly offers, the "paying from Brazil" and method choices, and the honest summary before
  paying.

  Every number and tool of the comparison is read from `Fretmonk.Entitlements.comparison/0` and
  every price from `Fretmonk.Entitlements.price/2`; this module holds none. The choices live in the
  URL (`plan`, `brazil`, `method`) and are validated against fixed values; the age box and the
  optional Pix reminder box are never in the URL. The address exists only while sales are open
  (`FretmonkWeb.Plugs.RequireSalesOpen`, and `on_mount/4` for live navigation).
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1]

  alias Fretmonk.{Billing, Entitlements, Languages}
  alias Fretmonk.Billing.{Purchase, Sales}
  alias FretmonkWeb.{Format, PublicPages}

  on_mount {__MODULE__, :sales_open}

  @limit_keys [
    :exercises,
    :plans,
    :active_plans,
    :clips_per_exercise,
    :audio_links_per_exercise,
    :tablatures_per_exercise,
    :kept_takes_per_exercise,
    :history_weeks
  ]

  @doc false
  # Live navigation skips the router pipeline, so the sales check runs here too: a full page load
  # of the same address answers the 404 of an unknown page.
  def on_mount(:sales_open, _params, _session, socket) do
    if Sales.open?(),
      do: {:cont, socket},
      else: {:halt, redirect(socket, to: ~p"/account/pro")}
  end

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Billing.subscribe(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, gettext("pro_page.page_title"))
     |> assign(:age_confirmed?, false)
     |> assign(:age_error?, false)
     |> assign(:starting?, false)
     |> assign(:not_started?, false)
     |> assign(:return_purchase_id, nil)
     |> assign(:return_view, :offers)
     |> assign(:pix, nil)
     |> assign(:current, nil)
     |> assign(:pix_expired?, false)
     |> assign(:pix_expired_id, nil)
     |> assign(:pix_reminder_opt_in?, false)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    brazil? = brazil_choice(params["brazil"], socket.assigns.locale)
    plan = plan_choice(params["plan"])
    method = method_choice(params["method"], brazil?)

    {:noreply,
     socket
     |> assign(:choice, %{plan: plan, brazil?: brazil?, method: method})
     |> assign_return(params)
     |> assign_view()}
  end

  # Back from the company's page: the purchase is the account's own (else this is the plans page)
  # and a buyer who left without paying sees the offers as before (US2-6).
  @impl true
  def handle_info({:purchase_updated, id}, socket),
    do: {:noreply, socket |> refresh_pix(id) |> refresh_return()}

  # Paid in another tab or elsewhere: this page stops offering a second purchase (US5-3).
  def handle_info({:tier_changed, _tier}, socket),
    do: {:noreply, socket |> refresh_return() |> assign_view()}

  # The subscription itself changed (a renewal, a failure, an ending): the current view re-reads.
  def handle_info({:subscription_changed, _id}, socket),
    do: {:noreply, assign_view(socket)}

  # The Pix code on screen changed state: paid (the confirmation shows without a reload), expired
  # (a new code can be asked for) or voided by a newer one.
  defp refresh_pix(%{assigns: %{pix: %{id: id}}} = socket, id) do
    case Billing.get_purchase(socket.assigns.current_scope, id) do
      %{state: :awaiting_payment} = purchase ->
        assign(socket, :pix, purchase)

      %{state: :paid} ->
        socket
        |> assign(:pix, nil)
        |> assign(:return_purchase_id, id)
        |> assign(:return_view, Billing.return_view(socket.assigns.current_scope, id))

      %{state: :expired} ->
        socket |> assign(:pix, nil) |> assign(:pix_expired?, true) |> assign(:pix_expired_id, id)

      _other ->
        assign(socket, :pix, nil)
    end
  end

  # A payment of the code that expired on this page is still honoured (FR-012): the confirmation
  # replaces the expiry notice.
  defp refresh_pix(%{assigns: %{pix: nil, pix_expired_id: id}} = socket, id) when is_binary(id) do
    case Billing.get_purchase(socket.assigns.current_scope, id) do
      %{state: :paid} ->
        socket
        |> assign(:pix_expired?, false)
        |> assign(:pix_expired_id, nil)
        |> assign(:return_purchase_id, id)
        |> assign(:return_view, Billing.return_view(socket.assigns.current_scope, id))

      _other ->
        socket
    end
  end

  defp refresh_pix(socket, _id), do: socket

  defp assign_return(%{assigns: %{live_action: :return}} = socket, params) do
    id = if params["canceled"] == "1", do: nil, else: params["purchase"]

    socket
    |> assign(:return_purchase_id, id)
    |> assign(:return_view, Billing.return_view(socket.assigns.current_scope, id))
  end

  defp assign_return(socket, _params) do
    socket |> assign(:return_purchase_id, nil) |> assign(:return_view, :offers)
  end

  defp refresh_return(%{assigns: %{return_purchase_id: nil}} = socket), do: socket

  defp refresh_return(socket) do
    assign(
      socket,
      :return_view,
      Billing.return_view(socket.assigns.current_scope, socket.assigns.return_purchase_id)
    )
  end

  @impl true
  def handle_event("choose", params, socket) do
    current = socket.assigns.choice
    brazil? = brazil_choice(params["brazil"], socket.assigns.locale, current.brazil?)
    plan = plan_choice(params["plan"] || Atom.to_string(current.plan))
    method = method_choice(params["method"] || Atom.to_string(current.method), brazil?)
    age? = params["age_confirmed"] == "true"

    socket =
      socket
      |> assign(:age_confirmed?, age?)
      |> assign(:age_error?, socket.assigns.age_error? and not age?)
      |> assign(:pix_reminder_opt_in?, method == :pix and params["pix_reminder_opt_in"] == "true")

    query = %{"plan" => plan, "brazil" => if(brazil?, do: "1", else: "0"), "method" => method}
    {:noreply, push_patch(socket, to: ~p"/account/pro?#{query}")}
  end

  # A second "continue" while the first is in flight is ignored (R-09).
  def handle_event("continue", _params, %{assigns: %{starting?: true}} = socket),
    do: {:noreply, socket}

  def handle_event("continue", params, socket) do
    %{choice: choice, currency: currency, current_scope: scope} = socket.assigns
    age? = params["age_confirmed"] == "true"

    attrs = %{
      plan: choice.plan,
      currency: currency,
      method: choice.method,
      age_confirmed: age?,
      pix_reminder_opt_in: choice.method == :pix and params["pix_reminder_opt_in"] == "true"
    }

    socket = socket |> assign(:starting?, true) |> assign(:not_started?, false)

    case Billing.start_purchase(scope, attrs) do
      {:ok, %{redirect_url: url}} ->
        {:noreply, redirect(socket, external: url)}

      {:ok, %Purchase{} = purchase} ->
        {:noreply, socket |> assign(:starting?, false) |> show_pix(purchase)}

      {:error, reason} ->
        {:noreply, socket |> assign(:starting?, false) |> purchase_refused(reason)}
    end
  end

  # A new code replaces the last one, so the old one is never shown again.
  def handle_event("new_pix_code", _params, %{assigns: %{starting?: true}} = socket),
    do: {:noreply, socket}

  def handle_event("new_pix_code", _params, socket) do
    socket = assign(socket, :starting?, true)

    case Billing.new_pix_code(socket.assigns.current_scope) do
      {:ok, %Purchase{} = purchase} ->
        {:noreply, socket |> assign(:starting?, false) |> show_pix(purchase)}

      {:error, reason} ->
        {:noreply, socket |> assign(:starting?, false) |> purchase_refused(reason)}
    end
  end

  defp show_pix(socket, purchase),
    do: socket |> assign(:pix, purchase) |> assign(:pix_expired?, false)

  defp purchase_refused(socket, :age_not_confirmed), do: assign(socket, :age_error?, true)

  defp purchase_refused(socket, :already_pro),
    do: socket |> put_flash(:info, gettext("pro_page.notice.already_pro")) |> assign_view()

  defp purchase_refused(socket, :sales_closed),
    do: put_flash(socket, :error, gettext("pro_page.notice.sales_closed"))

  # The company could not be reached: the notice says nothing was charged and stays until the
  # next try; the offers and the buyer's choice are untouched (FR-021, US7).
  defp purchase_refused(socket, _reason), do: assign(socket, :not_started?, true)

  defp assign_view(socket) do
    %{choice: choice, current_scope: scope} = socket.assigns

    {offers, pix, current} =
      case Billing.plan_view(scope) do
        {:offers, offers} -> {offers, nil, nil}
        {:pix_pending, purchase} -> {%{tail_of: nil}, purchase, nil}
        {:current, current} -> {%{tail_of: nil}, nil, current}
      end

    currency = if choice.brazil?, do: :brl, else: :usd

    summary =
      case Billing.summary(%{plan: choice.plan, currency: currency, method: choice.method}, scope) do
        {:ok, summary} -> summary
        {:error, _reason} -> nil
      end

    socket
    |> assign(:currency, currency)
    |> assign(:offers, offers)
    |> assign(:pix, pix)
    |> assign(:current, current)
    |> assign(:pix_expired?, socket.assigns.pix_expired? and is_nil(pix) and is_nil(current))
    |> assign(:summary, summary)
    |> assign(
      :pix_reminder_opt_in?,
      socket.assigns.pix_reminder_opt_in? and choice.method == :pix
    )
  end

  # Brazil is never guessed from the network: the URL says, else the interface language does.
  defp brazil_choice(value, locale, fallback \\ nil)
  defp brazil_choice("1", _locale, _fallback), do: true
  defp brazil_choice("0", _locale, _fallback), do: false
  defp brazil_choice(_value, _locale, fallback) when is_boolean(fallback), do: fallback
  defp brazil_choice(_value, locale, nil), do: locale == "pt-BR"

  defp plan_choice("yearly"), do: :yearly
  defp plan_choice(_value), do: :monthly

  defp method_choice("pix", true), do: :pix
  defp method_choice(_value, _brazil?), do: :card

  @impl true
  def render(assigns) do
    # A pseudo locale (tests) names no language; dates and links then follow the default one.
    date_locale =
      if Languages.supported?(assigns.locale), do: assigns.locale, else: Languages.default()

    assigns =
      assigns
      |> assign(:comparison, Entitlements.comparison())
      |> assign(:limit_keys, @limit_keys)
      |> assign(:date_locale, date_locale)
      |> assign(:terms_path, PublicPages.path(:terms, date_locale))
      |> assign(:privacy_path, PublicPages.path(:privacy, date_locale))

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section id="pro" class="pro">
        <.page_header id="pro-header">
          <:title>
            <h1 id="pro-title">{gettext("pro_page.title")}</h1>
          </:title>
          <:subtitle>
            <p id="pro-lead">{gettext("pro_page.lead")}</p>
          </:subtitle>
        </.page_header>

        <.return_panel view={@return_view} locale={@date_locale} />

        <.current_panel
          :if={@current && current_shown?(@return_view)}
          current={@current}
          locale={@date_locale}
        />

        <.pix_panel :if={@pix} purchase={@pix} locale={@date_locale} starting?={@starting?} />

        <section :if={@pix_expired?} id="pix-expired" class="card pro-return" role="status">
          <h2 class="pro-summary-title">{gettext("pro_page.pix.expired.title")}</h2>
          <p>{gettext("pro_page.pix.expired.body")}</p>
          <button
            id="pix-new-code"
            type="button"
            class="primary-button"
            phx-click="new_pix_code"
            phx-disable-with={gettext("pro_page.continue.sending")}
            disabled={@starting?}
          >
            {gettext("pro_page.pix.new_code")}
          </button>
        </section>

        <div :if={offers?(@return_view, @pix, @current)} id="pro-comparison" class="pro-comparison">
          <section id="pro-free-column" class="card pro-column" aria-labelledby="pro-free-title">
            <h2 id="pro-free-title" class="pro-column-title">{gettext("pro_page.free.title")}</h2>
            <ul class="pro-list">
              <li :for={key <- @limit_keys} id={"pro-free-limit-#{key}"}>
                <span>{limit_label(key)}</span>
                <strong>{limit_value(@comparison.free.limits[key])}</strong>
              </li>
            </ul>
          </section>
          <section
            id="pro-pro-column"
            class="card pro-column pro-column-pro"
            aria-labelledby="pro-pro-title"
          >
            <h2 id="pro-pro-title" class="pro-column-title">{gettext("pro_page.pro.title")}</h2>
            <ul class="pro-list">
              <li :for={key <- @limit_keys} id={"pro-pro-limit-#{key}"}>
                <span>{limit_label(key)}</span>
                <strong>{limit_value(@comparison.pro.limits[key])}</strong>
              </li>
            </ul>
            <p class="pro-tools-title">{gettext("pro_page.pro.tools")}</p>
            <ul id="pro-tools" class="pro-list pro-tools">
              <li :for={tool <- @comparison.pro_tools} id={"pro-tool-#{tool}"}>
                {tool_label(tool)}
              </li>
            </ul>
          </section>
        </div>

        <p :if={offers?(@return_view, @pix, @current)} id="pro-free-forever" class="pro-free-forever">
          {gettext("pro_page.free_forever")}
        </p>

        <.form
          :if={offers?(@return_view, @pix, @current)}
          for={%{}}
          id="pro-form"
          class="card pro-form"
          phx-change="choose"
          phx-submit="continue"
        >
          <fieldset id="plan-choice" class="pro-fieldset">
            <legend class="pro-legend">{gettext("pro_page.plan.legend")}</legend>
            <div class="pro-offers">
              <label
                :for={plan <- [:monthly, :yearly]}
                id={"plan-#{plan}"}
                class="chip pro-offer"
              >
                <input
                  type="radio"
                  name="plan"
                  value={plan}
                  checked={@choice.plan == plan}
                />
                <span class="pro-offer-name">{plan_name(plan)}</span>
                <span class="pro-offer-price">{offer_price(@currency, plan)}</span>
              </label>
            </div>
          </fieldset>

          <div id="brazil-choice" class="pro-fieldset">
            <input type="hidden" name="brazil" value="0" />
            <label class="chip" id="brazil-label">
              <input type="checkbox" name="brazil" value="1" checked={@choice.brazil?} />
              {gettext("pro_page.brazil.label")}
            </label>
          </div>

          <fieldset :if={@choice.brazil?} id="method-choice" class="pro-fieldset">
            <legend class="pro-legend">{gettext("pro_page.method.legend")}</legend>
            <div class="pro-offers">
              <label :for={method <- [:card, :pix]} id={"method-#{method}"} class="chip">
                <input type="radio" name="method" value={method} checked={@choice.method == method} />
                {method_name(method)}
              </label>
            </div>
          </fieldset>

          <.summary_card
            :if={@summary}
            summary={@summary}
            locale={@date_locale}
            tail_of={@offers.tail_of}
          />
          <p :if={is_nil(@summary)} id="pro-summary-unavailable" class="field-error" role="alert">
            {gettext("pro_page.summary.unavailable")}
          </p>

          <label :if={@choice.method == :pix} id="pix-reminder-label" class="pro-check">
            <input
              type="checkbox"
              id="pix-reminder-opt-in"
              name="pix_reminder_opt_in"
              value="true"
              checked={@pix_reminder_opt_in?}
            />
            <span>{gettext("pro_page.pix_reminder.label")}</span>
          </label>

          <label id="age-confirmed-label" class="pro-check">
            <input
              type="checkbox"
              id="age-confirmed"
              name="age_confirmed"
              value="true"
              checked={@age_confirmed?}
              aria-describedby="age-required-hint"
            />
            <span>
              {gettext("pro_page.age.label", age: Entitlements.minimum_purchase_age())}
            </span>
          </label>
          <p
            id="age-required-hint"
            class={["pro-hint", @age_error? && "field-error"]}
            role={if(@age_error?, do: "alert", else: "status")}
          >
            <%= if not @age_confirmed? do %>
              {gettext("pro_page.age.required", age: Entitlements.minimum_purchase_age())}
            <% end %>
          </p>

          <p id="pro-terms" class="pro-terms">
            {gettext("pro_page.terms.notice")}
            <a id="pro-terms-link" href={@terms_path} class="text-link">
              {gettext("pro_page.terms.link")}
            </a>
            {gettext("pro_page.terms.and")}
            <a id="pro-privacy-link" href={@privacy_path} class="text-link">
              {gettext("pro_page.privacy.link")}
            </a>.
          </p>

          <p :if={@not_started?} id="payment-not-started" class="notice notice-neutral" role="alert">
            <.icon name="hero-information-circle" class="notice-icon" />
            <span class="notice-body">{gettext("pro_page.notice.not_started")}</span>
          </p>

          <div
            id="pro-offline"
            class="notice notice-neutral"
            role="status"
            hidden
            phx-disconnected={
              JS.remove_attribute("hidden", to: "#pro-offline")
              |> JS.set_attribute({"aria-disabled", "true"}, to: "#continue-to-payment")
            }
            phx-connected={
              JS.set_attribute({"hidden", "hidden"}, to: "#pro-offline")
              |> JS.remove_attribute("aria-disabled", to: "#continue-to-payment")
            }
          >
            <.icon name="hero-information-circle" class="notice-icon" />
            <p class="notice-body">{gettext("pro_page.offline")}</p>
          </div>

          <button
            id="continue-to-payment"
            type="submit"
            class="primary-button"
            phx-disable-with={gettext("pro_page.continue.sending")}
            disabled={not @age_confirmed? or is_nil(@summary) or @starting?}
          >
            {gettext("pro_page.continue")}
          </button>
        </.form>
      </section>
    </Layouts.frame>
    """
  end

  # Only the offers and a refusal (which is followed by the offers) show the purchase controls.
  # An account with a current plan never sees them (FR-018).
  defp offers?(_view, _pix, %{}), do: false
  defp offers?(_view, %Purchase{}, nil), do: false
  defp offers?(:offers, nil, nil), do: true
  defp offers?({:refused, _purchase}, nil, nil), do: true
  defp offers?(_view, nil, nil), do: false

  # Right after a payment the confirmation is the panel, not the plan it created.
  defp current_shown?({:paid, _details}), do: false
  defp current_shown?({:confirming, _purchase}), do: false
  defp current_shown?(_view), do: true

  attr :current, :map, required: true
  attr :locale, :string, required: true

  defp current_panel(assigns) do
    ~H"""
    <section
      id="current-plan"
      class="card pro-return"
      aria-labelledby="current-plan-title"
      data-plan={@current.plan}
      data-amount={@current.amount}
      data-currency={@current.currency}
      data-renews={to_string(@current.renews?)}
    >
      <h2 id="current-plan-title" class="pro-summary-title">{gettext("pro_page.current.title")}</h2>
      <dl class="pro-summary-list">
        <div :if={@current.plan}>
          <dt>{gettext("pro_page.summary.period")}</dt>
          <dd id="current-plan-period">{period_name(@current.plan)}</dd>
        </div>
        <div :if={@current.amount}>
          <dt>{gettext("pro_page.summary.price")}</dt>
          <dd id="current-plan-price">{Format.money(@current.amount, @current.currency)}</dd>
        </div>
        <div :if={@current.method}>
          <dt>{gettext("pro_page.summary.method")}</dt>
          <dd id="current-plan-method">{method_name(@current.method)}</dd>
        </div>
      </dl>
      <p :if={@current.renews?} id="current-plan-next-charge" class="pro-summary-note">
        {gettext("pro_page.summary.next_charge",
          date: Format.day(@current.next_charge_at, @locale)
        )}
      </p>
      <p :if={not @current.renews?} id="current-plan-ends" class="pro-summary-note">
        {gettext("pro_page.current.ends", date: Format.day(@current.ends_at, @locale))}
      </p>
      <.link id="current-plan-manage" navigate={~p"/account/subscription"} class="outline-button">
        {gettext("pro_page.current.manage")}
      </.link>
    </section>
    """
  end

  attr :view, :any, required: true
  attr :locale, :string, required: true

  defp return_panel(%{view: {:confirming, _purchase}} = assigns) do
    ~H"""
    <section id="payment-confirming" class="card pro-return" role="status" aria-live="polite">
      <h2 class="pro-summary-title">{gettext("pro_page.confirming.title")}</h2>
      <p>{gettext("pro_page.confirming.body")}</p>
    </section>
    """
  end

  defp return_panel(%{view: {:paid, details}} = assigns) do
    assigns = assign(assigns, :details, details)

    ~H"""
    <section
      id="payment-confirmation"
      class="card pro-return"
      role="status"
      aria-live="polite"
      data-plan={@details.plan}
      data-amount={@details.amount}
      data-currency={@details.currency}
    >
      <h2 class="pro-summary-title">{gettext("pro_page.confirmation.title")}</h2>
      <dl class="pro-summary-list">
        <div>
          <dt>{gettext("pro_page.summary.period")}</dt>
          <dd id="payment-confirmation-plan">{period_name(@details.plan)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.summary.price")}</dt>
          <dd id="payment-confirmation-price">{Format.money(@details.amount, @details.currency)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.summary.currency")}</dt>
          <dd id="payment-confirmation-currency">{currency_name(@details.currency)}</dd>
        </div>
      </dl>
      <p :if={@details.next_charge_at} id="payment-confirmation-next" class="pro-summary-note">
        {gettext("pro_page.summary.next_charge",
          date: Format.day(@details.next_charge_at, @locale)
        )}
      </p>
      <p :if={@details.ends_at} id="payment-confirmation-ends" class="pro-summary-note">
        {gettext("pro_page.summary.no_renewal", date: Format.day(@details.ends_at, @locale))}
      </p>
    </section>
    """
  end

  defp return_panel(%{view: {:refused, _purchase}} = assigns) do
    ~H"""
    <p id="payment-refused" class="field-error" role="alert">
      {gettext("pro_page.refused")}
    </p>
    """
  end

  defp return_panel(assigns), do: ~H""

  attr :purchase, :any, required: true
  attr :locale, :string, required: true
  attr :starting?, :boolean, default: false

  # The running Pix code (contracts/http-routes.md § 1 `:pix_pending`). The countdown is drawn by
  # the hook from `data-expires-at`, formatted by the client Timer formatter; the server renders no
  # remaining time (Principle VIII rule 3). Nothing here is logged or kept beyond the purchase.
  defp pix_panel(assigns) do
    assigns =
      assign(
        assigns,
        :ends_at,
        Fretmonk.Billing.Period.add(
          assigns.purchase.starts_at || assigns.purchase.inserted_at,
          assigns.purchase.plan
        )
      )

    ~H"""
    <section
      id="pix-pending"
      class="card pro-return pix-pending"
      phx-hook=".PixCode"
      data-purchase-id={@purchase.id}
      data-expires-at={DateTime.to_iso8601(@purchase.expires_at)}
      data-copied-text={gettext("pro_page.pix.copied")}
      data-copy-text={gettext("pro_page.pix.copy")}
      data-expired-text={gettext("pro_page.pix.expired.title")}
      aria-labelledby="pix-title"
    >
      <h2 id="pix-title" class="pro-summary-title">{gettext("pro_page.pix.title")}</h2>
      <p id="pix-instructions">{gettext("pro_page.pix.instructions")}</p>
      <div class="pix-grid">
        <img
          id="pix-qr"
          class="pix-qr"
          src={@purchase.pix_qr_url}
          alt={gettext("pro_page.pix.qr_alt")}
          width="200"
          height="200"
          referrerpolicy="no-referrer"
        />
        <div class="pix-code-block">
          <label for="pix-code" class="pro-legend">{gettext("pro_page.pix.code_label")}</label>
          <textarea id="pix-code" class="pix-code" readonly rows="4" spellcheck="false">{@purchase.pix_code}</textarea>
          <button id="pix-copy" type="button" class="outline-button" data-pix-copy>
            {gettext("pro_page.pix.copy")}
          </button>
          <p
            id="pix-copy-status"
            class="pro-hint"
            role="status"
            aria-live="polite"
            phx-update="ignore"
          >
          </p>
        </div>
      </div>
      <dl class="pro-summary-list">
        <div>
          <dt>{gettext("pro_page.summary.price")}</dt>
          <dd id="pix-amount">{Format.money(@purchase.amount, @purchase.currency)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.summary.period")}</dt>
          <dd id="pix-period">{period_name(@purchase.plan)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.pix.remaining")}</dt>
          <dd id="pix-remaining" data-pix-remaining phx-update="ignore"></dd>
        </div>
      </dl>
      <p id="pix-ends" class="pro-summary-note">
        {gettext("pro_page.summary.no_renewal", date: Format.day(@ends_at, @locale))}
      </p>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".PixCode">
        import {formatClock} from "@/js/practice/timer"

        export default {
          mounted() {
            this.expiresAt = Date.parse(this.el.dataset.expiresAt)
            this.copyButton = this.el.querySelector("[data-pix-copy]")
            this.status = this.el.querySelector("#pix-copy-status")
            this.remaining = this.el.querySelector("[data-pix-remaining]")
            this.onCopy = () => this.copy()
            this.copyButton.addEventListener("click", this.onCopy)
            this.tick()
            this.timer = setInterval(() => this.tick(), 1000)
          },
          updated() {
            this.expiresAt = Date.parse(this.el.dataset.expiresAt)
            this.tick()
          },
          destroyed() {
            clearInterval(this.timer)
          },
          tick() {
            if (this.remaining) this.remaining.textContent = formatClock(this.expiresAt - Date.now())
          },
          async copy() {
            const code = this.el.querySelector("#pix-code")
            try {
              await navigator.clipboard.writeText(code.value)
            } catch (_error) {
              code.focus()
              code.select()
              document.execCommand("copy")
            }
            this.status.textContent = this.el.dataset.copiedText
          },
        }
      </script>
    </section>
    """
  end

  attr :summary, :map, required: true
  attr :locale, :string, required: true
  attr :tail_of, :any, default: nil

  defp summary_card(assigns) do
    ~H"""
    <section
      id="pro-summary"
      class="pro-summary"
      role="status"
      aria-live="polite"
      data-amount={@summary.amount}
      data-currency={@summary.currency}
      data-plan={@summary.plan}
      data-method={@summary.method}
      data-renews={to_string(@summary.renews?)}
      data-starts-on={Date.to_iso8601(@summary.starts_at)}
      data-next-charge-on={@summary.next_charge_at && Date.to_iso8601(@summary.next_charge_at)}
      data-ends-on={@summary.ends_at && Date.to_iso8601(@summary.ends_at)}
    >
      <h2 class="pro-summary-title">{gettext("pro_page.summary.title")}</h2>
      <dl class="pro-summary-list">
        <div>
          <dt>{gettext("pro_page.summary.price")}</dt>
          <dd id="pro-summary-price">{Format.money(@summary.amount, @summary.currency)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.summary.currency")}</dt>
          <dd id="pro-summary-currency">{currency_name(@summary.currency)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.summary.period")}</dt>
          <dd id="pro-summary-period">{period_name(@summary.plan)}</dd>
        </div>
        <div>
          <dt>{gettext("pro_page.summary.method")}</dt>
          <dd id="pro-summary-method">{method_name(@summary.method)}</dd>
        </div>
      </dl>
      <p :if={@tail_of} id="pro-summary-starts" class="pro-summary-note">
        {gettext("pro_page.summary.starts", date: Format.day(@summary.starts_at, @locale))}
      </p>
      <p :if={@summary.renews?} id="pro-summary-next-charge" class="pro-summary-note">
        {gettext("pro_page.summary.next_charge",
          date: Format.day(@summary.next_charge_at, @locale)
        )}
      </p>
      <p :if={not @summary.renews?} id="pro-summary-ends" class="pro-summary-note">
        {gettext("pro_page.summary.no_renewal",
          date: Format.day(@summary.ends_at, @locale)
        )}
      </p>
    </section>
    """
  end

  defp offer_price(currency, plan) do
    case Entitlements.price(currency, plan) do
      {:ok, cents} -> Format.money(cents, currency)
      :unset -> ""
    end
  end

  defp limit_value(:unlimited), do: gettext("pro_page.value.unlimited")
  defp limit_value(0), do: gettext("pro_page.value.none")
  defp limit_value(number) when is_integer(number), do: Format.decimal(number, 0)

  defp limit_label(:exercises), do: gettext("pro_page.limit.exercises")
  defp limit_label(:plans), do: gettext("pro_page.limit.plans")
  defp limit_label(:active_plans), do: gettext("pro_page.limit.active_plans")
  defp limit_label(:clips_per_exercise), do: gettext("pro_page.limit.clips_per_exercise")

  defp limit_label(:audio_links_per_exercise),
    do: gettext("pro_page.limit.audio_links_per_exercise")

  defp limit_label(:tablatures_per_exercise),
    do: gettext("pro_page.limit.tablatures_per_exercise")

  defp limit_label(:kept_takes_per_exercise),
    do: gettext("pro_page.limit.kept_takes_per_exercise")

  defp limit_label(:history_weeks), do: gettext("pro_page.limit.history_weeks")

  defp tool_label("add_backing_audio"), do: gettext("pro_page.tool.add_backing_audio")
  defp tool_label("audio_speed"), do: gettext("pro_page.tool.audio_speed")
  defp tool_label("clip_speed"), do: gettext("pro_page.tool.clip_speed")
  defp tool_label("edit_caged"), do: gettext("pro_page.tool.edit_caged")
  defp tool_label("edit_drawings"), do: gettext("pro_page.tool.edit_drawings")
  defp tool_label("edit_fretboard_regions"), do: gettext("pro_page.tool.edit_fretboard_regions")
  defp tool_label("note_reader"), do: gettext("pro_page.tool.note_reader")
  defp tool_label("speed_trainer"), do: gettext("pro_page.tool.speed_trainer")

  defp plan_name(:monthly), do: gettext("pro_page.plan.monthly")
  defp plan_name(:yearly), do: gettext("pro_page.plan.yearly")

  defp period_name(:monthly), do: gettext("pro_page.period.monthly")
  defp period_name(:yearly), do: gettext("pro_page.period.yearly")

  defp method_name(:card), do: gettext("pro_page.method.card")
  defp method_name(:pix), do: gettext("pro_page.method.pix")

  defp currency_name(:usd), do: gettext("pro_page.currency.usd")
  defp currency_name(:brl), do: gettext("pro_page.currency.brl")
end
